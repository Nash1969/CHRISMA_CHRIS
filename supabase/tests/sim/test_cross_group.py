"""Authorization of every client-callable SECURITY DEFINER RPC (Supabase advisor 0029 review).

For each of the 35 player RPCs this file proves, by real calls as the `authenticated` role:
  * an outsider (member of a different group) cannot read or change anything in the target group,
  * an ordinary member cannot use organizer RPCs,
  * a member who is not a party to a task cannot act on it, and the giver/receiver cannot take each other's actions,
  * self-scoped RPCs only ever touch the caller's own rows,
  * anon cannot execute any of them.
All people are fictional.
"""
import uuid

import psycopg
import pytest

from harness import AppError

DENIED = {"not_member", "not_found", "not_organizer", "invalid_guess", "invalid_evidence_path", "no_child_this_round",
          "no_chris_this_round", "invalid_code"}


def denied(fn):
    try:
        fn()
    except AppError as e:
        assert e.code in DENIED, f"unexpected error code {e.code}"
        return e.code
    raise AssertionError("call was allowed")


@pytest.fixture()
def two_games(be):
    a = be.make_game(5, rounds=3, hours=24, settings={"guess_attempts": 2})
    b = be.make_game(4, rounds=3, hours=24)
    code = be.rpc(a["org"]["id"], "create_invitation", a["group"], None, None)   # invitations close when the game starts
    inv = be.sql("select id from public.group_invitations where group_id = %s and code = %s", (a["group"], code))[0]["id"]
    be.start(a)
    g = a["group"]
    pairs = [p for p in be.pairs(g) if p["round_no"] == 1]
    p = pairs[0]
    tid = be.rpc(p["giver_id"], "create_task", g, "Draw a snowman", "Draw it and send a photo", "Drawing", "text", None, False)
    conv = be.view(p["giver_id"], g)["as_chris"]["conversation_id"]
    mid = be.rpc(p["giver_id"], "send_message", conv, "Hello from your Chris", str(uuid.uuid4()))["id"]
    rid = be.rpc(p["receiver_id"], "report_content", "message", mid, "other", "test")
    third = next(u["id"] for u in a["users"] if u["id"] not in (p["giver_id"], p["receiver_id"]) and u["id"] != a["org"]["id"])
    member = next(u["id"] for u in a["users"] if u["id"] != a["org"]["id"])
    return {"a": a, "b": b, "g": g, "p": p, "task": tid, "conv": conv, "msg": mid, "report": rid, "inv": inv, "code": code,
            "third": third, "member": member, "outsider": b["org"]["id"], "round": p["round_id"]}


def test_outsider_cannot_touch_another_group(be, two_games):
    t = two_games
    o, g = t["outsider"], t["g"]
    victim = t["p"]["receiver_id"]
    inv_before = be.sql("select revoked_at from public.group_invitations where id = %s", (t["inv"],))[0]["revoked_at"]
    calls = {
        "get_round_view": lambda: be.rpc(o, "get_round_view", g, None),
        "get_leaderboard": lambda: be.rpc(o, "get_leaderboard", g),
        "get_conversations": lambda: be.rpc(o, "get_conversations", g),
        "get_reveal": lambda: be.rpc(o, "get_reveal", g),
        "admin_overview": lambda: be.rpc(o, "admin_overview", g),
        "list_reports": lambda: be.rpc(o, "list_reports", g),
        "create_task": lambda: be.rpc(o, "create_task", g, "x", "y z", "Drawing", "text", None, False),
        "respond_task": lambda: be.rpc(o, "respond_task", t["task"], True, None),
        "submit_task": lambda: be.rpc(o, "submit_task", t["task"], "done", []),
        "review_task": lambda: be.rpc(o, "review_task", t["task"], True, None),
        "cancel_task": lambda: be.rpc(o, "cancel_task", t["task"]),
        "submit_guess": lambda: be.rpc(o, "submit_guess", t["round"], victim),
        "send_message": lambda: be.rpc(o, "send_message", t["conv"], "hi", str(uuid.uuid4())),
        "report_content": lambda: be.rpc(o, "report_content", "message", t["msg"], "other", "x"),
        "leave_group": lambda: be.rpc(o, "leave_group", g),
        "pause_game": lambda: be.rpc(o, "pause_game", g),
        "resume_game": lambda: be.rpc(o, "resume_game", g),
        "end_game_early": lambda: be.rpc(o, "end_game_early", g),
        "start_game": lambda: be.rpc(o, "start_game", g),
        "publish_group": lambda: be.rpc(o, "publish_group", g),
        "update_group": lambda: be.rpc(o, "update_group", g, "Hacked", None, None, None, None),
        "create_invitation": lambda: be.rpc(o, "create_invitation", g, None, None),
        "revoke_invitation": lambda: be.rpc(o, "revoke_invitation", t["inv"]),
        "remove_member": lambda: be.rpc(o, "remove_member", g, victim),
        "moderate_report": lambda: be.rpc(o, "moderate_report", t["report"], "dismiss"),
    }
    results = {name: denied(fn) for name, fn in calls.items()}
    assert len(results) == 25
    # nothing changed in group A
    assert be.sql("select name, status from public.groups where id = %s", (g,))[0]["status"] == "active"
    assert be.sql("select status from public.reports where id = %s", (t["report"],))[0]["status"] == "open"
    assert be.sql("select revoked_at from public.group_invitations where id = %s", (t["inv"],))[0]["revoked_at"] == inv_before
    assert be.sql("select count(*) c from public.group_members where group_id = %s and status = 'active'", (g,))[0]["c"] == 5


def test_decide_join_request_is_organizer_of_that_group_only(be, two_games):
    t = two_games
    users = be.make_users(2)
    starts = be.now + __import__("datetime").timedelta(hours=2)
    res = be.rpc(users[0]["id"], "create_group", "Approval group", None, "Asia/Kolkata", starts.isoformat(),
                 (starts + __import__("datetime").timedelta(hours=72)).isoformat(), {"round_count": 3, "round_hours": 24}, True)
    be.rpc(users[1]["id"], "join_group", res["invite_code"])
    req = be.rpc(users[0]["id"], "admin_overview", res["group_id"])["join_requests"][0]["id"]
    # the organizer of ANOTHER group (A) is not the organizer of this one
    assert denied(lambda: be.rpc(t["a"]["org"]["id"], "decide_join_request", req, True)) == "not_organizer"
    assert denied(lambda: be.rpc(users[1]["id"], "decide_join_request", req, True)) == "not_organizer"


def test_members_cannot_use_organizer_rpcs(be, two_games):
    t = two_games
    m, g = t["member"], t["g"]
    for name, fn in {
        "admin_overview": lambda: be.rpc(m, "admin_overview", g),
        "list_reports": lambda: be.rpc(m, "list_reports", g),
        "pause_game": lambda: be.rpc(m, "pause_game", g),
        "end_game_early": lambda: be.rpc(m, "end_game_early", g),
        "update_group": lambda: be.rpc(m, "update_group", g, "x", None, None, None, None),
        "create_invitation": lambda: be.rpc(m, "create_invitation", g, None, None),
        "revoke_invitation": lambda: be.rpc(m, "revoke_invitation", t["inv"]),
        "remove_member": lambda: be.rpc(m, "remove_member", g, t["third"]),
        "moderate_report": lambda: be.rpc(m, "moderate_report", t["report"], "warn_author"),
    }.items():
        assert denied(fn) == "not_organizer", name


def test_task_actions_belong_to_the_right_party(be, two_games):
    t = two_games
    giver, receiver, third = t["p"]["giver_id"], t["p"]["receiver_id"], t["third"]
    # a third member of the same group
    for fn in (lambda: be.rpc(third, "respond_task", t["task"], True, None),
               lambda: be.rpc(third, "submit_task", t["task"], "done", []),
               lambda: be.rpc(third, "review_task", t["task"], True, None),
               lambda: be.rpc(third, "cancel_task", t["task"])):
        assert denied(fn) == "not_found"
    # giver cannot answer their own task; receiver cannot review or withdraw it
    assert denied(lambda: be.rpc(giver, "respond_task", t["task"], True, None)) == "not_found"
    be.rpc(receiver, "respond_task", t["task"], True, None)
    assert denied(lambda: be.rpc(giver, "submit_task", t["task"], "done", [])) == "not_found"
    # evidence must live under this group/task path
    other_task_path = f"{t['b']['group']}/{uuid.uuid4()}/x.jpg"
    assert denied(lambda: be.rpc(receiver, "submit_task", t["task"], "done",
                                 [{"path": other_task_path, "kind": "photo", "bytes": 10}])) == "invalid_evidence_path"
    be.rpc(receiver, "submit_task", t["task"], "done", [])
    assert denied(lambda: be.rpc(receiver, "review_task", t["task"], True, None)) == "not_found"
    assert be.sql("select status from public.tasks where id = %s", (t["task"],))[0]["status"] == "submitted"


def test_guess_targets_must_be_in_the_round(be, two_games):
    t = two_games
    receiver = t["p"]["receiver_id"]
    assert denied(lambda: be.rpc(receiver, "submit_guess", t["round"], t["outsider"])) == "invalid_guess"
    assert denied(lambda: be.rpc(receiver, "submit_guess", t["round"], receiver)) == "invalid_guess"


def test_self_scoped_rpcs_only_touch_own_rows(be, two_games):
    t = two_games
    o, receiver = t["outsider"], t["p"]["receiver_id"]
    before = be.sql("select last_read_at, muted from public.conversation_members where conversation_id = %s order by user_id", (t["conv"],))
    be.rpc(o, "mark_conversation_read", t["conv"])
    be.rpc(o, "set_conversation_muted", t["conv"], True)
    assert be.sql("select last_read_at, muted from public.conversation_members where conversation_id = %s order by user_id", (t["conv"],)) == before
    others = [r["id"] for r in be.sql("select id from public.notifications where user_id = %s and read_at is null", (receiver,))]
    assert others, "fixture should have unread notifications for the receiver"
    assert be.as_user(o, "select public.mark_notifications_read(%s::uuid[]) r", ([str(x) for x in others],))[0]["r"] == 0
    assert be.sql("select count(*) c from public.notifications where id = any(%s) and read_at is null", (others,))[0]["c"] == len(others)
    tok = "tok-" + uuid.uuid4().hex * 2
    be.rpc(receiver, "register_device", tok, "android", "1.0.0")
    be.rpc(o, "unregister_device", tok)
    assert be.sql("select count(*) c from public.device_tokens where token = %s", (tok,))[0]["c"] == 1


def test_invitation_preview_needs_a_valid_code_only(be, two_games):
    t = two_games
    pv = be.rpc(t["a"]["org"]["id"], "preview_invitation", t["b"]["code"])   # game B has not started, its code is open
    assert set(pv) == {"group_id", "name", "description", "status", "starts_at", "reveal_at", "organizer", "member_count",
                       "requires_approval", "round_count", "round_hours"}, "preview exposes only public invitation facts"
    assert denied(lambda: be.rpc(t["outsider"], "preview_invitation", "SNOW-0000")) == "invalid_code"
    assert denied(lambda: be.rpc(t["outsider"], "preview_invitation", t["code"])) == "invalid_code"   # revoked when A started


CLIENT_RPCS = ["admin_overview(uuid)", "anonymise_my_account()", "cancel_task(uuid)",
               "create_group(text,text,text,timestamptz,timestamptz,jsonb,boolean)", "create_invitation(uuid,timestamptz,integer)",
               "create_task(uuid,text,text,text,text,text,boolean)", "decide_join_request(uuid,boolean)", "end_game_early(uuid)",
               "get_conversations(uuid)", "get_leaderboard(uuid)", "get_reveal(uuid)", "get_round_view(uuid,uuid)", "join_group(text)",
               "leave_group(uuid)", "list_reports(uuid)", "mark_conversation_read(uuid)", "mark_notifications_read(uuid[])",
               "moderate_report(uuid,text)", "pause_game(uuid)", "preview_invitation(text)", "publish_group(uuid)",
               "register_device(text,text,text)", "remove_member(uuid,uuid)", "report_content(text,uuid,text,text)",
               "respond_task(uuid,boolean,text)", "resume_game(uuid)", "review_task(uuid,boolean,text)", "revoke_invitation(uuid)",
               "send_message(uuid,text,uuid)", "set_conversation_muted(uuid,boolean)", "start_game(uuid)", "submit_guess(uuid,uuid)",
               "submit_task(uuid,text,jsonb)", "unregister_device(text)",
               "update_group(uuid,text,text,timestamptz,timestamptz,jsonb)"]


def test_exactly_these_35_rpcs_are_client_callable_and_hardened(be):
    rows = be.sql("""select p.oid::regprocedure::text sig, p.prosecdef, p.proconfig,
                            has_function_privilege('anon', p.oid, 'execute') anon
                       from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                      where n.nspname = 'public' and has_function_privilege('authenticated', p.oid, 'execute')
                        and p.prokind = 'f' and p.oid not in (select objid from pg_depend where deptype = 'e')""")
    sigs = sorted(r["sig"].replace("public.", "").replace("timestamp with time zone", "timestamptz").replace(", ", ",") for r in rows)
    assert len(CLIENT_RPCS) == 35
    assert sigs == sorted(CLIENT_RPCS), set(sigs) ^ set(CLIENT_RPCS)
    for r in rows:
        assert r["prosecdef"] and not r["anon"] and "search_path=\"\"" in (r["proconfig"] or []), r["sig"]


def test_anon_cannot_execute_any_rpc(be):
    for sig in CLIENT_RPCS:
        name, args = sig.split("(")[0], sig[sig.index("(") + 1:-1]
        nulls = ",".join("null" for a in args.split(",") if a)
        with pytest.raises(psycopg.errors.InsufficientPrivilege):
            be.as_user(None, f"select public.{name}({nulls})", role="anon")
