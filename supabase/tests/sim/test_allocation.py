"""Allocation correctness for 3, 4, 5, 11, 30 and 50 players."""
import time
from collections import Counter

import pytest


@pytest.mark.parametrize("n", [3, 4, 5, 11, 30, 50])
def test_allocation_is_a_derangement_without_repeats(be, n):
    rounds = n - 1  # the maximum the rules allow
    game = be.make_game(n, rounds=rounds, hours=1)
    t0 = time.perf_counter()
    be.start(game)
    elapsed = time.perf_counter() - t0
    g = game["group"]
    rows = be.pairs(g)
    members = {u["id"] for u in game["users"]}
    assert len(rows) == n * rounds
    by_round = {}
    for r in rows:
        by_round.setdefault(r["round_no"], []).append(r)
    assert sorted(by_round) == list(range(1, rounds + 1))
    for rn, rs in by_round.items():
        givers = Counter(r["giver_id"] for r in rs)
        receivers = Counter(r["receiver_id"] for r in rs)
        assert set(givers) == members and set(receivers) == members, f"round {rn}: everyone gives and receives"
        assert max(givers.values()) == 1 and max(receivers.values()) == 1
        assert all(r["giver_id"] != r["receiver_id"] for r in rs), "nobody draws themselves"
    pairs = [(r["giver_id"], r["receiver_id"]) for r in rows]
    assert len(set(pairs)) == len(pairs), "no ordered pair repeats across the game"
    aliases = [r["alias"] for r in rows]
    assert len(set(aliases)) == len(aliases), "every secret name is unique within the game"
    # over N-1 rounds every player gives to every other player exactly once
    for m in members:
        assert {rcv for gv, rcv in pairs if gv == m} == members - {m}
    print(f"\nPERF start+allocate n={n} rounds={rounds}: {elapsed*1000:.0f} ms")


def test_round_count_is_clamped_to_players_minus_one(be):
    game = be.make_game(4, rounds=7, hours=1)
    be.start(game)
    n_rounds = be.sql("select count(*) c from public.rounds where group_id = %s", (game["group"],))[0]["c"]
    assert n_rounds == 3
    audit = be.sql("select details from public.audit_logs where group_id = %s and action = 'game_started'", (game["group"],))[0]["details"]
    assert audit["rounds"] == 3 and audit["requested_rounds"] == 7


def test_allocations_differ_between_games(be):
    a = be.make_game(6, rounds=5, hours=1)
    b = be.make_game(6, rounds=5, hours=1)
    be.start(a)
    be.start(b)
    def shape(game):
        idx = {u["id"]: i for i, u in enumerate(game["users"])}
        return tuple((r["round_no"], idx[r["giver_id"]], idx[r["receiver_id"]]) for r in sorted(be.pairs(game["group"]), key=lambda r: (r["round_no"], idx[r["giver_id"]])))
    assert shape(a) != shape(b), "two games with the same roster must not get the same allocation"
