"""Privacy: hidden identities must not reach a receiver, other players or the organizer through ANY client path."""
import json
import uuid

import psycopg
import pytest

from harness import AppError

READABLE = ["profiles", "groups", "group_settings", "group_members", "group_invitations", "join_requests", "audit_logs",
            "rounds", "round_members", "assignments", "secret_identities", "tasks", "task_submissions", "task_evidence",
            "conversations", "conversation_members", "messages", "guesses", "identity_reveals", "points_ledger",
            "user_achievements", "notifications", "reports", "device_tokens"]


def everything_visible_to(be, uid, game):
    """Dump every row and RPC payload this user can obtain, as one string."""
    out = {}
    for t in READABLE:
        out[t] = be.as_user(uid, f"select * from public.{t}")
    g = game["group"]
    out["view"] = be.view(uid, g)
    for r in be.sql("select id from public.rounds where group_id = %s", (g,)):
        out[f"view_{r['id']}"] = be.view(uid, g, r["id"])
    out["convs"] = be.rpc(uid, "get_conversations", g)
    out["board"] = be.rpc(uid, "get_leaderboard", g)
    if uid == game["org"]["id"]:
        out["admin"] = be.rpc(uid, "admin_overview", g)
        out["reports"] = be.rpc(uid, "list_reports", g)
    return json.dumps(out, default=str)


@pytest.fixture()
def live_game(be):
    game = be.make_game(5, rounds=3, hours=24, settings={"guess_attempts": 1})
    be.start(game)
    g = game["group"]
    truth = be.pairs(g)
    # activity in round 1: tasks, submissions, chat both ways, guesses
    for p in [x for x in truth if x["round_no"] == 1]:
        tid = be.rpc(p["giver_id"], "create_task", g, "Draw a snowman", "Draw it and send a photo", "Drawing", "text", None, False)
        be.rpc(p["receiver_id"], "respond_task", tid, True, None)
        conv = be.view(p["giver_id"], g)["as_chris"]["conversation_id"]
        be.rpc(p["giver_id"], "send_message", conv, "Hello from your Chris", str(uuid.uuid4()))
        be.rpc(p["receiver_id"], "send_message", conv, "Hi mystery person", str(uuid.uuid4()))
        be.rpc(p["receiver_id"], "submit_guess", p["round_id"], p["giver_id"])  # a correct guess
    return be, game, truth


def test_receiver_never_sees_their_chris(live_game):
    be, game, truth = live_game
    names = {u["id"]: u["name"] for u in game["users"]}
    for p in [x for x in truth if x["round_no"] == 1]:
        dump = everything_visible_to(be, p["receiver_id"], game)
        giver_in_r1 = p["giver_id"]
        # the giver id may legitimately appear as a group member / leaderboard row, so check the LINK, not the id:
        rows = be.as_user(p["receiver_id"], "select * from public.assignments where receiver_id = %s", (p["receiver_id"],))
        assert rows == [], "receiver cannot read the assignment that names their Chris"
        si = be.as_user(p["receiver_id"], "select * from public.secret_identities where alias = %s", (p["alias"],))
        assert si == [], "receiver cannot map the alias to a person"
        v = be.view(p["receiver_id"], game["group"])["as_child"]
        assert v["chris_alias"] == p["alias"] and v["chris"] is None and v["revealed"] is False
        v_wo_own_guess = {k: val for k, val in v.items() if k != "guess"}  # their own guess may name the person they picked
        assert str(giver_in_r1) not in json.dumps(v_wo_own_guess), "the child view contains no giver id"
        assert names[giver_in_r1] not in json.dumps(v)
        assert v["guess"]["is_correct"] is None, "guess correctness is hidden until the reveal"
        # messages from the Chris carry no sender id
        msgs = be.as_user(p["receiver_id"], "select sender_role, sender_id from public.messages where sender_role = 'chris'")
        assert msgs and all(m["sender_id"] is None for m in msgs)
        # their own guess row: correctness still null
        assert all(g["is_correct"] is None for g in be.as_user(p["receiver_id"], "select is_correct from public.guesses"))
        # notifications to the child never carry the Chris's name
        for nt in be.as_user(p["receiver_id"], "select title, body, route from public.notifications"):
            assert names[giver_in_r1] not in json.dumps(nt)
        # nowhere in everything the receiver can see is the alias stored next to the giver
        assert f'"user_id": "{giver_in_r1}", "alias"' not in dump


def test_third_players_and_organizer_see_no_pairings(live_game):
    be, game, truth = live_game
    org = game["org"]["id"]
    for viewer in [u["id"] for u in game["users"]]:
        visible = be.as_user(viewer, "select giver_id, receiver_id from public.assignments")
        assert all(r["giver_id"] == viewer for r in visible), "only your own giver-side pairings are visible"
        aliases = be.as_user(viewer, "select user_id from public.secret_identities")
        assert all(r["user_id"] == viewer for r in aliases)
        cms = be.as_user(viewer, "select user_id from public.conversation_members")
        assert all(r["user_id"] == viewer for r in cms)
        tasks = be.as_user(viewer, "select t.id, t.receiver_id from public.tasks t")
        mine_as_giver = {p["assignment_id"] for p in truth if p["giver_id"] == viewer}
        for t in be.as_user(viewer, "select assignment_id, receiver_id from public.tasks"):
            assert t["receiver_id"] == viewer or t["assignment_id"] in mine_as_giver
    admin = json.dumps(be.rpc(org, "admin_overview", game["group"]), default=str)
    for p in truth:
        assert p["alias"] not in admin and str(p["assignment_id"]) not in admin


def test_pair_chat_is_private_to_the_pair(live_game):
    be, game, truth = live_game
    p = [x for x in truth if x["round_no"] == 1][0]
    conv = be.view(p["giver_id"], game["group"])["as_chris"]["conversation_id"]
    outsiders = [u["id"] for u in game["users"] if u["id"] not in (p["giver_id"], p["receiver_id"])]
    for o in outsiders:
        assert be.as_user(o, "select * from public.messages where conversation_id = %s", (conv,)) == []
        with pytest.raises(AppError) as e:
            be.rpc(o, "send_message", conv, "let me in", None)
        assert e.value.code == "not_found"


def test_task_reveal_and_grand_reveal_unlock_identity(be):
    game = be.make_game(4, rounds=2, hours=24, settings={"reveal_policy": "task_optional"})
    g = game["group"]
    be.start(game)
    p = [x for x in be.pairs(g) if x["round_no"] == 1][0]
    be.rpc(p["receiver_id"], "submit_guess", p["round_id"], p["giver_id"])
    tid = be.rpc(p["giver_id"], "create_task", g, "Find me", "Wave at me in the canteen", "Fun", "text", None, True)
    be.rpc(p["receiver_id"], "respond_task", tid, True, None)
    be.rpc(p["receiver_id"], "submit_task", tid, "Waved!", [])
    be.rpc(p["giver_id"], "review_task", tid, True, None)
    v = be.view(p["receiver_id"], g)["as_child"]
    assert v["revealed"] is True and v["chris"]["id"] == str(p["giver_id"]) and v["guess"]["is_correct"] is True
    assert len(be.as_user(p["receiver_id"], "select * from public.assignments where receiver_id = %s", (p["receiver_id"],))) == 1
    with pytest.raises(AppError) as e:
        be.rpc(p["receiver_id"], "submit_guess", p["round_id"], p["giver_id"])
    assert e.value.code == "already_revealed"
    ledger = be.as_user(p["receiver_id"], "select reason, points from public.points_ledger order by reason")
    assert [(x["reason"], x["points"]) for x in ledger] == [("correct_guess", 5), ("task_approved", 10)]
    # other receivers are still hidden
    q = [x for x in be.pairs(g) if x["round_no"] == 1 and x["receiver_id"] != p["receiver_id"]][0]
    assert be.as_user(q["receiver_id"], "select * from public.assignments where receiver_id = %s", (q["receiver_id"],)) == []


def test_reveal_policy_grand_only_blocks_reveal_tasks(be):
    game = be.make_game(3, rounds=1, hours=24, settings={"reveal_policy": "grand_only"})
    be.start(game)
    p = be.pairs(game["group"])[0]
    with pytest.raises(AppError) as e:
        be.rpc(p["giver_id"], "create_task", game["group"], "Find me", "Wave", "Fun", "text", None, True)
    assert e.value.code == "reveal_not_allowed"


def test_final_history_visibility(be):
    for vis, expect_all in (("involved", False), ("group", True)):
        game = be.make_game(5, rounds=2, hours=24, settings={"final_history_visibility": vis})
        g = game["group"]
        be.start(game)
        be.advance(hours=48); be.tick(g)
        viewer = game["users"][2]["id"]
        rv = be.rpc(viewer, "get_reveal", g)
        assert len(rv["pairings"]) == (10 if expect_all else 4)
        rows = be.as_user(viewer, "select * from public.assignments")
        assert len(rows) == (10 if expect_all else 4)


def test_evidence_storage_policies(be):
    game = be.make_game(3, rounds=1, hours=24, settings={})
    g = game["group"]
    be.start(game)
    p = be.pairs(g)[0]
    third = [u["id"] for u in game["users"] if u["id"] not in (p["giver_id"], p["receiver_id"])][0]
    tid = be.rpc(p["giver_id"], "create_task", g, "Snow photo", "Photo of something white", "Photography", "photo", None, False)
    path = f"{g}/{tid}/evidence1.jpg"
    ins = "insert into storage.objects (bucket_id, name) values ('evidence', %s)"
    with pytest.raises(psycopg.errors.InsufficientPrivilege):
        be.as_user(p["receiver_id"], ins, (path,))  # not accepted yet
    be.rpc(p["receiver_id"], "respond_task", tid, True, None)
    with pytest.raises(psycopg.errors.InsufficientPrivilege):
        be.as_user(third, ins, (f"{g}/{tid}/sneaky.jpg",))
    with pytest.raises(psycopg.errors.InsufficientPrivilege):
        be.as_user(p["giver_id"], ins, (f"{g}/{tid}/giver.jpg",))
    be.as_user(p["receiver_id"], ins, (path,))
    sel = "select name from storage.objects where bucket_id = 'evidence'"
    assert [r["name"] for r in be.as_user(p["giver_id"], sel)] == [path]
    assert [r["name"] for r in be.as_user(p["receiver_id"], sel)] == [path]
    assert be.as_user(third, sel) == []
    with pytest.raises(AppError) as e:
        be.rpc(p["receiver_id"], "submit_task", tid, None, [{"kind": "photo", "path": f"{g}/{uuid.uuid4()}/x.jpg", "bytes": 10}])
    assert e.value.code == "invalid_evidence_path"
    with pytest.raises(AppError) as e:
        be.rpc(p["receiver_id"], "submit_task", tid, None, [])
    assert e.value.code == "evidence_required"
    be.rpc(p["receiver_id"], "submit_task", tid, None, [{"kind": "photo", "path": path, "mime": "image/jpeg", "bytes": 2048}])
    assert len(be.as_user(p["giver_id"], "select * from public.task_evidence")) == 1
    assert be.as_user(third, "select * from public.task_evidence") == []


def test_moderation_never_reveals_author(be):
    game = be.make_game(4, rounds=1, hours=24)
    g = game["group"]
    be.start(game)
    org = game["org"]["id"]
    p = [x for x in be.pairs(g) if x["receiver_id"] != org and x["giver_id"] != org][0]
    conv = be.view(p["giver_id"], g)["as_chris"]["conversation_id"]
    mid = be.rpc(p["giver_id"], "send_message", conv, "something unkind", None)["id"]
    rid = be.rpc(p["receiver_id"], "report_content", "message", mid, "harassment", "not nice")
    reports = be.rpc(org, "list_reports", g)
    assert len(reports) == 1 and reports[0]["content"] == "something unkind"
    assert str(p["giver_id"]) not in json.dumps(reports)
    be.rpc(org, "moderate_report", rid, "hide_content")
    body = be.as_user(p["receiver_id"], "select body, hidden_at from public.messages where id = %s", (mid,))[0]
    assert body["body"] == "Message hidden by organizer" and body["hidden_at"] is not None
    warn = be.as_user(p["giver_id"], "select title from public.notifications where kind = 'moderation'")
    assert len(warn) == 1, "the author is warned by the server"
    org_notes = json.dumps(be.as_user(org, "select * from public.notifications"), default=str)
    assert game["users"][[u["id"] for u in game["users"]].index(p["giver_id"])]["name"] not in org_notes
