"""Game rules and lifecycle: joining, start conditions, pause/resume, early end, tasks, guesses, messaging."""
import uuid
from datetime import timedelta

import pytest

from harness import AppError


def code_of(fn):
    with pytest.raises(AppError) as e:
        fn()
    return e.value.code


def test_minimum_players_blocks_start_and_notifies_once(be):
    game = be.make_game(2, rounds=1, hours=24)
    g = game["group"]
    be.now = game["starts"]
    be.tick(g); be.advance(minutes=5); be.tick(g)
    assert be.sql("select status from public.groups where id = %s", (g,))[0]["status"] == "scheduled"
    notes = be.as_user(game["org"]["id"], "select kind from public.notifications where kind = 'reminder'")
    assert len(notes) == 1
    assert code_of(lambda: be.rpc(game["org"]["id"], "start_game", g)) == "not_enough_players"
    late = be.make_users(1)[0]
    be.rpc(late["id"], "join_group", game["code"])
    be.tick(g)
    assert be.sql("select status from public.groups where id = %s", (g,))[0]["status"] == "active"


def test_join_flow_with_approval_and_no_late_join(be):
    users = be.make_users(5)
    org = users[0]["id"]
    starts = be.now + timedelta(hours=2)
    res = be.rpc(org, "create_group", "Approval group", None, "Asia/Kolkata", starts.isoformat(),
                 (starts + timedelta(hours=72)).isoformat(), {"round_count": 3, "round_hours": 24}, True)
    g, code = res["group_id"], res["invite_code"]
    preview = be.rpc(users[1]["id"], "preview_invitation", code)
    assert preview["requires_approval"] is True and preview["member_count"] == 1
    assert be.rpc(users[1]["id"], "join_group", code)["status"] == "pending"
    assert be.rpc(users[2]["id"], "join_group", code)["status"] == "pending"
    reqs = be.rpc(org, "admin_overview", g)["join_requests"]
    assert code_of(lambda: be.rpc(users[1]["id"], "decide_join_request", reqs[0]["id"], True)) == "not_organizer"
    for r in reqs:
        be.rpc(org, "decide_join_request", r["id"], True)
    assert code_of(lambda: be.rpc(org, "decide_join_request", reqs[0]["id"], True)) == "already_decided"
    be.rpc(users[3]["id"], "join_group", code)
    be.rpc(org, "start_game", g)
    assert code_of(lambda: be.rpc(users[4]["id"], "join_group", code)) == "invalid_code"  # invitations revoked at start
    # the pending request of users[3] was declined at start
    assert be.as_user(users[3]["id"], "select status from public.join_requests")[0]["status"] == "declined"
    assert code_of(lambda: be.rpc(users[4]["id"], "preview_invitation", "SNOW-0000")) == "invalid_code"


def test_settings_locked_after_start_and_validation(be):
    users = be.make_users(1)
    org = users[0]["id"]
    s = be.now + timedelta(hours=1)
    assert code_of(lambda: be.rpc(org, "create_group", "Bad", None, None, (be.now - timedelta(hours=1)).isoformat(),
                                  s.isoformat(), {}, True)) == "start_in_past"
    assert code_of(lambda: be.rpc(org, "create_group", "Bad", None, None, s.isoformat(), (s + timedelta(hours=10)).isoformat(),
                                  {"round_count": 3, "round_hours": 24}, True)) == "reveal_before_end"
    assert code_of(lambda: be.rpc(org, "create_group", "Bad", None, None, s.isoformat(), (s + timedelta(days=30)).isoformat(),
                                  {"points_task": 9999}, True)) == "invalid_settings"
    game = be.make_game(3, rounds=1, hours=24)
    be.start(game)
    assert code_of(lambda: be.rpc(game["org"]["id"], "update_group", game["group"], "New name", None, None, None, None)) == "settings_locked"


def test_pause_freezes_clock_and_shifts_deadlines(be):
    game = be.make_game(4, rounds=3, hours=24, reveal_gap_hours=2)
    g = game["group"]
    be.start(game)
    before = be.sql("select round_no, starts_at, ends_at from public.rounds where group_id = %s order by round_no", (g,))
    gb = be.sql("select ends_at, reveal_at from public.groups where id = %s", (g,))[0]
    be.advance(hours=5)
    be.rpc(game["org"]["id"], "pause_game", g)
    p = [x for x in be.pairs(g) if x["round_no"] == 1][0]
    assert code_of(lambda: be.rpc(p["giver_id"], "create_task", g, "Hi", "Do it", "Fun", "text", None, False)) == "game_paused"
    assert code_of(lambda: be.rpc(p["receiver_id"], "submit_guess", p["round_id"], p["giver_id"])) == "game_paused"
    be.advance(hours=30)
    be.tick(g)
    assert be.sql("select status from public.rounds where group_id = %s and round_no = 1", (g,))[0]["status"] == "paused"
    be.rpc(game["org"]["id"], "resume_game", g)
    after = be.sql("select round_no, starts_at, ends_at, status from public.rounds where group_id = %s order by round_no", (g,))
    shift = timedelta(hours=30)
    assert after[0]["starts_at"] == before[0]["starts_at"] and after[0]["ends_at"] == before[0]["ends_at"] + shift
    for a, b in zip(after[1:], before[1:]):
        assert a["starts_at"] == b["starts_at"] + shift and a["ends_at"] == b["ends_at"] + shift
    ga = be.sql("select ends_at, reveal_at from public.groups where id = %s", (g,))[0]
    assert ga["ends_at"] == gb["ends_at"] + shift and ga["reveal_at"] == gb["reveal_at"] + shift
    assert after[0]["status"] == "active"
    be.tick(g)
    assert be.sql("select status from public.rounds where group_id = %s and round_no = 1", (g,))[0]["status"] == "active"


def test_early_end_triggers_immediate_reveal(be):
    game = be.make_game(5, rounds=4, hours=24)
    g = game["group"]
    be.start(game)
    be.advance(hours=30); be.tick(g)  # round 2 active
    assert code_of(lambda: be.rpc(game["users"][1]["id"], "end_game_early", g)) == "not_organizer"
    be.rpc(game["org"]["id"], "end_game_early", g)
    assert be.sql("select status from public.groups where id = %s", (g,))[0]["status"] == "revealed"
    rounds = be.sql("select round_no, status from public.rounds where group_id = %s order by round_no", (g,))
    assert all(r["status"] == "closed" for r in rounds)
    void = be.sql("select r.round_no, count(*) filter (where a.status='void') v from public.assignments a join public.rounds r on r.id=a.round_id "
                  "where a.group_id=%s group by r.round_no order by 1", (g,))
    assert [x["v"] for x in void] == [0, 0, 5, 5], "unplayed rounds are voided and never revealed"
    rv = be.rpc(game["users"][1]["id"], "get_reveal", g)
    assert {x["round_no"] for x in rv["pairings"]} == {1, 2}


def test_task_rules(be):
    game = be.make_game(4, rounds=2, hours=24, settings={"task_limit": 2})
    g = game["group"]
    be.start(game)
    p = [x for x in be.pairs(g) if x["round_no"] == 1][0]
    other = [x for x in be.pairs(g) if x["round_no"] == 1 and x["receiver_id"] != p["receiver_id"]][0]
    t1 = be.rpc(p["giver_id"], "create_task", g, "One", "First task", "Fun", "text", None, False)
    assert code_of(lambda: be.rpc(p["giver_id"], "create_task", g, "Bad", "Bad category", "Weapons", "text", None, False)) == "invalid_category"
    assert code_of(lambda: be.rpc(other["receiver_id"], "respond_task", t1, True, None)) == "not_found"
    be.rpc(p["giver_id"], "cancel_task", t1)
    t2 = be.rpc(p["giver_id"], "create_task", g, "Two", "Second task", "Fun", "text", None, False)
    t3 = be.rpc(p["giver_id"], "create_task", g, "Three", "Third task", "Fun", "text", None, False)
    assert code_of(lambda: be.rpc(p["giver_id"], "create_task", g, "Four", "Over limit", "Fun", "text", None, False)) == "task_limit_reached"
    be.rpc(p["receiver_id"], "respond_task", t2, True, None)
    assert code_of(lambda: be.rpc(p["giver_id"], "cancel_task", t2)) == "cancel_after_acceptance"
    be.rpc(p["receiver_id"], "respond_task", t3, False, "Not comfortable")
    assert code_of(lambda: be.rpc(p["receiver_id"], "submit_task", t2, "x", [])) == "evidence_required"
    be.rpc(p["receiver_id"], "submit_task", t2, "Did it", [])
    assert code_of(lambda: be.rpc(p["receiver_id"], "review_task", t2, True, None)) == "not_found"  # only the giver reviews
    be.rpc(p["giver_id"], "review_task", t2, False, "More detail please")
    be.rpc(p["receiver_id"], "submit_task", t2, "Did it again with detail", [])
    be.rpc(p["giver_id"], "review_task", t2, True, None)
    assert code_of(lambda: be.rpc(p["giver_id"], "review_task", t2, True, None)) == "invalid_state"
    pts = be.as_user(p["receiver_id"], "select sum(points)::int s from public.points_ledger")[0]["s"]
    assert pts == 10
    # client cannot write points directly
    with pytest.raises(Exception):
        be.as_user(p["receiver_id"], "insert into public.points_ledger (group_id,user_id,points,reason,source_type,source_id) values (%s,%s,999,'adjustment','admin',%s)",
                   (g, p["receiver_id"], uuid.uuid4()))


def test_review_after_deadline(be):
    game = be.make_game(3, rounds=2, hours=24)
    g = game["group"]
    be.start(game)
    p = [x for x in be.pairs(g) if x["round_no"] == 1][0]
    t = be.rpc(p["giver_id"], "create_task", g, "Late", "Late review", "Fun", "text", None, False)
    t_open = be.rpc(p["giver_id"], "create_task", g, "Open", "Never done", "Fun", "text", None, False)
    be.rpc(p["receiver_id"], "respond_task", t, True, None)
    be.rpc(p["receiver_id"], "submit_task", t, "Done", [])
    be.advance(hours=24); be.tick(g)
    statuses = dict((r["id"], r["status"]) for r in be.sql("select id, status from public.tasks where group_id = %s", (g,)))
    assert statuses[t] == "submitted" and statuses[t_open] == "expired"
    be.rpc(p["giver_id"], "review_task", t, True, None)
    assert be.sql("select status from public.tasks where id = %s", (t,))[0]["status"] == "approved"


def test_guess_attempts_and_latest_guess_scores(be):
    game = be.make_game(5, rounds=1, hours=24, settings={"guess_attempts": 2})
    g = game["group"]
    be.start(game)
    p = be.pairs(g)[0]
    wrong = [u["id"] for u in game["users"] if u["id"] not in (p["giver_id"], p["receiver_id"])][0]
    assert code_of(lambda: be.rpc(p["receiver_id"], "submit_guess", p["round_id"], p["receiver_id"])) == "invalid_guess"
    r1 = be.rpc(p["receiver_id"], "submit_guess", p["round_id"], p["giver_id"])
    assert r1 == {"attempt_no": 1, "attempts_left": 1}, "no correctness in the response"
    be.rpc(p["receiver_id"], "submit_guess", p["round_id"], wrong)
    assert code_of(lambda: be.rpc(p["receiver_id"], "submit_guess", p["round_id"], p["giver_id"])) == "no_guesses_left"
    be.advance(hours=24); be.tick(g)
    mine = be.as_user(p["receiver_id"], "select attempt_no, is_correct from public.guesses order by attempt_no")
    assert [(m["attempt_no"], m["is_correct"]) for m in mine] == [(1, True), (2, False)]
    assert be.as_user(p["receiver_id"], "select count(*) c from public.points_ledger where reason='correct_guess'")[0]["c"] == 0


def test_messaging_idempotency_rate_limit_and_closure(be):
    game = be.make_game(3, rounds=1, hours=24)
    g = game["group"]
    be.start(game)
    p = be.pairs(g)[0]
    conv = be.view(p["giver_id"], g)["as_chris"]["conversation_id"]
    cid = str(uuid.uuid4())
    a = be.rpc(p["giver_id"], "send_message", conv, "hello", cid)
    b = be.rpc(p["giver_id"], "send_message", conv, "hello", cid)
    assert a["id"] == b["id"] and b["duplicate"] is True
    assert code_of(lambda: be.rpc(p["giver_id"], "send_message", conv, "   ", None)) == "empty_message"
    assert code_of(lambda: be.rpc(p["giver_id"], "send_message", conv, "x" * 1001, None)) == "message_too_long"
    for i in range(19):
        be.rpc(p["giver_id"], "send_message", conv, f"m{i}", None)
    assert code_of(lambda: be.rpc(p["giver_id"], "send_message", conv, "one too many", None)) == "rate_limited"
    be.advance(minutes=6)  # past the 1-minute rate window and into a new 5-minute notification bucket
    be.rpc(p["giver_id"], "send_message", conv, "after cooldown", None)
    # message notifications are batched per 5 minutes per conversation
    n = be.as_user(p["receiver_id"], "select count(*) c from public.notifications where kind = 'message'")[0]["c"]
    assert n == 2
    convs = be.rpc(p["receiver_id"], "get_conversations", g)
    pair = [c for c in convs if c["kind"] == "pair" and c["role"] == "child"][0]
    assert pair["title"] == p["alias"] and pair["unread"] == 21
    be.rpc(p["receiver_id"], "mark_conversation_read", conv)
    assert [c for c in be.rpc(p["receiver_id"], "get_conversations", g) if c["id"] == conv][0]["unread"] == 0
    be.advance(hours=24); be.tick(g)
    assert code_of(lambda: be.rpc(p["giver_id"], "send_message", conv, "after reveal", None)) == "chat_closed"


def test_removal_mid_game_voids_future_pairings(be):
    game = be.make_game(5, rounds=3, hours=24)
    g = game["group"]
    be.start(game)
    victim = game["users"][3]["id"]
    be.rpc(game["org"]["id"], "remove_member", g, victim)
    rows = be.sql("select a.status from public.assignments a where a.group_id = %s and (a.giver_id = %s or a.receiver_id = %s)", (g, victim, victim))
    assert rows and all(r["status"] == "void" for r in rows)
    assert be.rpc(victim, "get_leaderboard", g) is not None  # a former member can still read the board
    assert all(r["user_id"] != str(victim) for r in be.rpc(game["org"]["id"], "get_leaderboard", g))
    be.advance(hours=72); be.tick(g)
    assert be.sql("select status from public.groups where id = %s", (g,))[0]["status"] == "revealed"


def test_notification_preferences_skip_push(be):
    game = be.make_game(3, rounds=1, hours=24)
    u = game["users"][1]["id"]
    be.as_user(u, "update public.profiles set notification_prefs = '{\"round\":false,\"task\":true,\"message\":true,\"reveal\":true,\"reminder\":true}' where id = %s", (u,))
    be.start(game)
    n = be.as_user(u, "select push_status from public.notifications where kind = 'round_started'")
    assert [x["push_status"] for x in n] == ["skipped"], "inbox keeps it, push is skipped"
    with pytest.raises(Exception):
        be.as_user(u, "update public.profiles set deleted_at = now() where id = %s", (u,))
