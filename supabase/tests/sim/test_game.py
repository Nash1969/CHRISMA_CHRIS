"""End-to-end multiplayer simulations: 3, 5, 11, 30 and 50 players through every round to the Grand Reveal."""
import random
import time

import pytest

from harness import AppError


def play_game(be, n, rounds, seed, approve_rate=0.7, guess_rate=0.8):
    rng = random.Random(seed)
    game = be.make_game(n, rounds=rounds, hours=24, settings={"points_task": 10, "points_guess": 5, "guess_attempts": 2,
                                                               "achievements_enabled": True})
    g = game["group"]
    ids = [u["id"] for u in game["users"]]
    be.start(game)
    expected = {u: 0 for u in ids}
    truth = be.pairs(g)
    latest_guess = {}
    timings = []
    for rn in range(1, rounds + 1):
        rd = be.sql("select id, status from public.rounds where group_id = %s and round_no = %s", (g, rn))[0]
        assert rd["status"] == "active", f"round {rn} should be active"
        round_pairs = [p for p in truth if p["round_no"] == rn]
        for p in round_pairs:
            t0 = time.perf_counter()
            tid = be.rpc(p["giver_id"], "create_task", g, f"Task r{rn}", "Sing one line of a carol", "Music", "text", None, False)
            be.rpc(p["receiver_id"], "respond_task", tid, True, None)
            be.rpc(p["receiver_id"], "submit_task", tid, "Done, sang it in the corridor", [])
            ok = rng.random() < approve_rate
            be.rpc(p["giver_id"], "review_task", tid, ok, "Nice!" if ok else "Try again")
            if ok:
                expected[p["receiver_id"]] += 10
            timings.append(time.perf_counter() - t0)
            if rng.random() < guess_rate:
                others = [x for x in ids if x != p["receiver_id"]]
                first = rng.choice(others)
                be.rpc(p["receiver_id"], "submit_guess", p["round_id"], first)
                final = p["giver_id"] if rng.random() < 0.5 else rng.choice(others)
                be.rpc(p["receiver_id"], "submit_guess", p["round_id"], final)
                latest_guess[p["assignment_id"]] = final
        be.advance(hours=24)
        be.tick(g)
    for p in truth:
        if latest_guess.get(p["assignment_id"]) == p["giver_id"]:
            expected[p["receiver_id"]] += 5
    status = be.sql("select status from public.groups where id = %s", (g,))[0]["status"]
    return game, expected, status, timings


@pytest.mark.parametrize("n,rounds", [(3, 2), (5, 4), (11, 6), (30, 3), (50, 2)])
def test_full_game_scores_match_ground_truth(be, n, rounds):
    game, expected, status, timings = play_game(be, n, rounds, seed=n)
    g = game["group"]
    assert status == "revealed", "reveal_at == ends_at, so the last tick must finish the Grand Reveal"
    board = be.rpc(game["org"]["id"], "get_leaderboard", g)
    got = {row["user_id"]: row["points"] for row in board}
    assert got == {str(k): v for k, v in expected.items()}
    # competition ranking: 1,2,2,4 ...
    pts = sorted(expected.values(), reverse=True)
    for row in board:
        assert row["rank"] == 1 + sum(1 for p in pts if p > row["points"])
    # Grand Reveal is idempotent
    assert be.sql("select public.grand_reveal(%s) r", (g,))[0]["r"] is False
    be.tick(g); be.tick(g)
    assert be.sql("select count(*) c from public.points_ledger where group_id = %s", (g,))[0]["c"] == \
        be.sql("select count(distinct (source_type, source_id, user_id)) c from public.points_ledger where group_id = %s", (g,))[0]["c"]
    n_notif = be.sql("select count(*) c from public.notifications where group_id = %s and kind = 'grand_reveal'", (g,))[0]["c"]
    assert n_notif == n
    # every guess was evaluated at the reveal
    assert be.sql("select count(*) c from public.guesses where group_id = %s and is_correct is null", (g,))[0]["c"] == 0
    if timings:
        timings.sort()
        print(f"\nPERF n={n} task cycle (create/accept/submit/review) median {timings[len(timings)//2]*1000:.1f} ms, "
              f"p95 {timings[int(len(timings)*0.95)-1]*1000:.1f} ms over {len(timings)} cycles")


def test_reveal_waits_for_reveal_time(be):
    game = be.make_game(4, rounds=2, hours=24, reveal_gap_hours=6)
    g = game["group"]
    be.start(game)
    be.advance(hours=48); be.tick(g)
    assert be.sql("select status from public.groups where id = %s", (g,))[0]["status"] == "ended"
    with pytest.raises(AppError) as e:
        be.rpc(game["users"][1]["id"], "get_reveal", g)
    assert e.value.code == "not_revealed"
    be.advance(hours=6); be.tick(g)
    assert be.sql("select status from public.groups where id = %s", (g,))[0]["status"] == "revealed"
    rv = be.rpc(game["users"][1]["id"], "get_reveal", g)
    assert len(rv["pairings"]) == 4  # involved: 2 rounds x (as chris + as child)


def test_achievements_awarded_at_reveal(be):
    game, expected, status, _ = play_game(be, 5, 4, seed=11, approve_rate=1.0, guess_rate=1.0)
    g = game["group"]
    ach = be.sql("select user_id, achievement_id from public.user_achievements where group_id = %s", (g,))
    kinds = {a["achievement_id"] for a in ach}
    assert "champion" in kinds and "unstoppable" in kinds  # everyone approved in 4 consecutive rounds
    champs = {a["user_id"] for a in ach if a["achievement_id"] == "champion"}
    top = max(expected.values())
    assert champs == {u for u, p in expected.items() if p == top}, "tied champions share the title"
