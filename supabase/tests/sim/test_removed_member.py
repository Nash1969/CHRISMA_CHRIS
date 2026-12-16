"""Removed participants (owner decision D-11): read-only access to their own history, nothing current or future.

Scenario: 5 fictional players, 3 rounds. Round 1 is played and closed, round 2 is running with tasks and chat, then the
organizer removes one player ("victim"). Everything is checked through RLS as the `authenticated` role and through RPCs.
"""
import uuid

import pytest

from harness import AppError


def rows(be, uid, sql, params=None):
    return be.as_user(uid, sql, params) or []


@pytest.fixture()
def removed(be):
    game = be.make_game(5, rounds=3, hours=24, settings={"guess_attempts": 2})
    g, org = game["group"], game["org"]["id"]
    be.start(game)
    truth = be.pairs(g)
    victim = next(u["id"] for u in game["users"] if u["id"] != org)

    def play_round(rn):
        out = {}
        for p in [x for x in truth if x["round_no"] == rn]:
            tid = be.rpc(p["giver_id"], "create_task", g, f"Task r{rn}", "Hum a carol", "Music", "text", None, False)
            be.rpc(p["receiver_id"], "respond_task", tid, True, None)
            be.rpc(p["receiver_id"], "submit_task", tid, "Done it", [])
            conv = be.view(p["giver_id"], g)["as_chris"]["conversation_id"]
            be.rpc(p["giver_id"], "send_message", conv, f"Hello r{rn}", str(uuid.uuid4()))
            out[p["assignment_id"]] = {"task": tid, "conv": conv, **p}
        return out

    r1 = play_round(1)
    for d in r1.values():
        be.rpc(d["giver_id"], "review_task", d["task"], True, "Nice")
    be.advance(hours=24)
    be.tick(g)
    r2 = play_round(2)
    be.rpc(org, "remove_member", g, victim)
    rounds = {r["round_no"]: r["id"] for r in be.sql("select id, round_no from public.rounds where group_id = %s", (g,))}
    return {"be": be, "g": g, "org": org, "victim": victim, "r1": r1, "r2": r2, "rounds": rounds, "game": game}


def mine(d, victim):
    return [x for x in d.values() if victim in (x["giver_id"], x["receiver_id"])]


def test_keeps_own_history_from_closed_rounds(removed):
    be, v, g = removed["be"], removed["victim"], removed["g"]
    r1 = mine(removed["r1"], v)
    assert r1, "victim played round 1"
    # own round-1 tasks, submissions, chat
    for x in r1:
        assert rows(be, v, "select id from public.tasks where id = %s", (x["task"],)), "own closed-round task stays visible"
        assert rows(be, v, "select id from public.task_submissions where task_id = %s", (x["task"],))
        assert rows(be, v, "select id from public.messages where conversation_id = %s", (x["conv"],)), "own archived chat stays readable"
    # own points and the historical leaderboard
    assert rows(be, v, "select points from public.points_ledger where group_id = %s", (g,)), "earned points remain"
    assert be.rpc(v, "get_leaderboard", g)
    # player list of rounds that had started before removal
    assert rows(be, v, "select user_id from public.round_members where round_id = %s", (removed["rounds"][1],))
    # own round-1 pairing as giver (history)
    gave = [x for x in r1 if x["giver_id"] == v]
    for x in gave:
        assert rows(be, v, "select id from public.assignments where id = %s", (x["assignment_id"],))


def test_loses_everything_current_and_future(removed):
    be, v, g = removed["be"], removed["victim"], removed["g"]
    for x in mine(removed["r2"], v):
        assert not rows(be, v, "select id from public.assignments where id = %s", (x["assignment_id"],)), "current pairing hidden"
        assert not rows(be, v, "select alias from public.secret_identities where assignment_id = %s", (x["assignment_id"],))
        assert not rows(be, v, "select id from public.tasks where id = %s", (x["task"],)), "current-round task hidden"
        assert not rows(be, v, "select id from public.task_submissions where task_id = %s", (x["task"],))
        assert not rows(be, v, "select id from public.conversations where id = %s", (x["conv"],)), "current pair chat hidden"
        assert not rows(be, v, "select id from public.messages where conversation_id = %s", (x["conv"],))
    group_chat = be.sql("select id from public.conversations where group_id = %s and kind = 'group'", (g,))
    for c in group_chat:
        assert not rows(be, v, "select id from public.messages where conversation_id = %s", (c["id"],)), "group chat hidden"
    assert not rows(be, v, "select user_id from public.round_members where round_id = %s", (removed["rounds"][3],)), \
        "future round's players hidden"
    # the round view only opens closed rounds for a former member, and never shows the voided current pairing
    hist = be.view(v, g)   # defaults to their latest closed round (round 1)
    assert hist["round"]["round_no"] == 1
    with pytest.raises(AppError) as e:
        be.view(v, g, removed["rounds"][2])
    assert e.value.code == "round_not_available"
    # every current/future write RPC is refused
    with pytest.raises(AppError):
        be.rpc(v, "create_task", g, "x", "y z", "Music", "text", None, False)
    with pytest.raises(AppError):
        be.rpc(v, "submit_guess", removed["rounds"][2], removed["org"])
    with pytest.raises(AppError):
        be.rpc(v, "admin_overview", g)
    for x in mine(removed["r1"], v):
        with pytest.raises(AppError):
            be.rpc(v, "send_message", x["conv"], "still here?", str(uuid.uuid4()))


def test_partner_cannot_message_into_a_voided_chat(removed):
    be, v = removed["be"], removed["victim"]
    for x in mine(removed["r2"], v):
        partner = x["receiver_id"] if x["giver_id"] == v else x["giver_id"]
        with pytest.raises(AppError) as e:
            be.rpc(partner, "send_message", x["conv"], "anyone?", str(uuid.uuid4()))
        assert e.value.code == "chat_closed"


def test_active_members_are_unaffected(removed):
    be, v, g = removed["be"], removed["victim"], removed["g"]
    others = [u["id"] for u in removed["game"]["users"] if u["id"] != v]
    for u in others:
        view = be.view(u, g)
        assert view is not None
        assert rows(be, u, "select user_id from public.round_members where round_id = %s", (removed["rounds"][3],))
    # an unaffected pair in round 2 still sees its task and chat
    for x in removed["r2"].values():
        if v in (x["giver_id"], x["receiver_id"]):
            continue
        assert rows(be, x["receiver_id"], "select id from public.tasks where id = %s", (x["task"],))
        assert rows(be, x["giver_id"], "select id from public.messages where conversation_id = %s", (x["conv"],))


def test_reveal_after_removal_respects_the_original_policy(removed):
    be, v, g = removed["be"], removed["victim"], removed["g"]
    be.advance(hours=48)
    be.tick(g)
    assert be.sql("select status from public.groups where id = %s", (g,))[0]["status"] == "revealed"
    rev = be.rpc(v, "get_reveal", g)
    rounds_shown = {(p["round_no"], p["chris"]["id"], p["child"]["id"]) for p in rev["pairings"]}
    # no voided pairing (round 2 involving the victim, round 3) is ever exposed
    void = be.sql("select a.giver_id, a.receiver_id, r.round_no from public.assignments a join public.rounds r on r.id = a.round_id "
                  "where a.group_id = %s and a.status = 'void'", (g,))
    for a in void:
        assert (a["round_no"], str(a["giver_id"]), str(a["receiver_id"])) not in rounds_shown
    # the victim's own round-1 Chris is revealed to them at the Grand Reveal, as for everyone else
    got_r1 = [x for x in mine(removed["r1"], v) if x["receiver_id"] == v]
    for x in got_r1:
        assert (1, str(x["giver_id"]), str(v)) in rounds_shown
    # direct table reads follow the same policy (no extra rows for a removed player)
    via_rls = rows(be, v, "select a.id from public.assignments a where a.group_id = %s", (g,))
    assert all(r["id"] not in {a["giver_id"] for a in void} for r in via_rls)
