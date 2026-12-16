"""Privilege boundaries, scheduler recovery after downtime, concurrency and failure isolation."""
import threading
import uuid

import psycopg
import pytest

from harness import Backend, DSN

INTERNAL = ["engine_tick()", "grand_reveal(gen_random_uuid())", "allocate_game(gen_random_uuid(), now(), 1, 1)",
            "do_start_game(gen_random_uuid(), true)", "evaluate_guesses(gen_random_uuid())", "close_round(gen_random_uuid())",
            "notify(gen_random_uuid(), null, 'reminder', 'x', 'y')", "claim_push_batch(10)", "award_achievements(gen_random_uuid())",
            "reveal_assignment(gen_random_uuid(), 'grand')", "app_now()", "is_group_member(gen_random_uuid(), gen_random_uuid())"]


def test_rls_enabled_and_forced_on_every_table(be):
    rows = be.sql("""select c.relname, c.relrowsecurity, c.relforcerowsecurity from pg_class c join pg_namespace n on n.oid = c.relnamespace
                      where n.nspname = 'public' and c.relkind = 'r'""")
    assert rows and all(r["relrowsecurity"] and r["relforcerowsecurity"] for r in rows), [r["relname"] for r in rows if not r["relrowsecurity"]]


def test_anon_has_no_access(be):
    with pytest.raises(psycopg.errors.InsufficientPrivilege):
        be.as_user(None, "select * from public.profiles", role="anon")
    with pytest.raises(psycopg.errors.InsufficientPrivilege):
        be.as_user(None, "select public.join_group('SNOW-1234')", role="anon")


@pytest.mark.parametrize("call", INTERNAL)
def test_internal_functions_not_executable_by_clients(be, call):
    u = be.make_users(1)[0]["id"]
    with pytest.raises(psycopg.errors.InsufficientPrivilege):
        be.as_user(u, f"select public.{call}")


@pytest.mark.parametrize("stmt", [
    "insert into public.groups (name, organizer_id, starts_at, ends_at, reveal_at) values ('x', auth.uid(), now(), now()+interval '1d', now()+interval '2d')",
    "update public.tasks set status = 'approved'",
    "delete from public.messages",
    "insert into public.guesses (group_id, round_id, guesser_id, guessed_user_id, attempt_no) values (gen_random_uuid(), gen_random_uuid(), auth.uid(), gen_random_uuid(), 1)",
    "update public.engine_config set allow_time_override = true",
    "select * from public.message_authors",
    "select * from public.scheduled_jobs",
])
def test_direct_writes_and_private_tables_denied(be, stmt):
    u = be.make_users(1)[0]["id"]
    with pytest.raises(psycopg.errors.InsufficientPrivilege):
        be.as_user(u, stmt)


def test_time_override_is_off_by_default_in_migrations():
    sql = open(__file__.replace("tests/sim/test_security_recovery.py", "migrations/20261216000100_foundation.sql")).read()
    assert "allow_time_override boolean not null default false" in sql


def test_scheduler_catches_up_after_downtime(be):
    game = be.make_game(4, rounds=3, hours=24)
    g = game["group"]
    be.now = game["starts"] + __import__("datetime").timedelta(hours=100)  # server was down for the whole game
    be.tick(g)
    assert be.sql("select status from public.groups where id = %s", (g,))[0]["status"] == "revealed"
    assert be.sql("select count(*) c from public.rounds where group_id = %s and status = 'closed'", (g,))[0]["c"] == 3
    started = be.sql("select count(*) c from public.notifications where group_id = %s and kind = 'round_started'", (g,))[0]["c"]
    assert started == 4 * 3


def test_concurrent_ticks_and_reveals_do_not_duplicate(be):
    game = be.make_game(6, rounds=2, hours=24)
    g = game["group"]
    be.start(game)
    for p in [x for x in be.pairs(g) if x["round_no"] == 1]:
        be.rpc(p["receiver_id"], "submit_guess", p["round_id"], p["giver_id"])
    be.advance(hours=48)
    errors = []

    def worker(kind):
        try:
            with psycopg.connect(DSN, autocommit=True) as c:
                c.execute("select set_config('app.now', %s, false)", (be.now.isoformat(),))
                if kind == "tick":
                    c.execute("select public.engine_tick()")
                else:
                    c.execute("select public.engine_tick_group(%s)", (g,))
        except Exception as e:  # serialization of the same group must not surface as an error
            errors.append(repr(e))

    threads = [threading.Thread(target=worker, args=("tick" if i % 2 else "group",)) for i in range(8)]
    [t.start() for t in threads]
    [t.join() for t in threads]
    be.tick(g)
    assert be.sql("select status from public.groups where id = %s", (g,))[0]["status"] == "revealed"
    assert be.sql("select count(*) c from public.points_ledger where group_id = %s and reason = 'correct_guess'", (g,))[0]["c"] == 6
    assert be.sql("select count(*) c from public.identity_reveals where group_id = %s", (g,))[0]["c"] == 12
    assert be.sql("select count(*) c from public.notifications where group_id = %s and kind = 'grand_reveal'", (g,))[0]["c"] == 6
    assert be.sql("select count(*) c from public.notifications where group_id = %s and kind = 'round_started'", (g,))[0]["c"] == 12
    assert not [e for e in errors if "deadlock" in e], errors


def test_failing_group_does_not_block_others(be):
    bad = be.make_game(3, rounds=1, hours=24)
    good = be.make_game(3, rounds=1, hours=24)
    be.sql(f"""create or replace function public.test_break() returns trigger language plpgsql as $$
               begin if new.group_id = '{bad['group']}' then raise exception 'simulated failure'; end if; return new; end $$;
               create trigger test_break before insert on public.rounds for each row execute function public.test_break();""")
    try:
        be.now = good["starts"]
        result = be.tick()
        assert result["failed"] >= 1
        assert be.sql("select status from public.groups where id = %s", (good["group"],))[0]["status"] == "active"
        assert be.sql("select status from public.groups where id = %s", (bad["group"],))[0]["status"] == "scheduled"
        log = be.sql("select details from public.scheduled_jobs where group_id = %s and status = 'failed'", (bad["group"],))
        assert log and "simulated failure" in log[0]["details"]["error"]
    finally:
        be.sql("drop trigger test_break on public.rounds; drop function public.test_break();")
    be.tick(bad["group"])
    assert be.sql("select status from public.groups where id = %s", (bad["group"],))[0]["status"] == "active"


def test_push_queue_claim_is_exclusive(be):
    game = be.make_game(3, rounds=1, hours=24)
    be.start(game)
    for u in game["users"]:
        be.rpc(u["id"], "register_device", "tok-" + uuid.uuid4().hex * 2, "android", "1.0.0")
    with psycopg.connect(DSN, autocommit=False) as a, psycopg.connect(DSN, autocommit=False) as b:
        a.execute("set local role service_role"); b.execute("set local role service_role")
        ra = a.execute("select notification_id from public.claim_push_batch(1000)").fetchall()
        rb = b.execute("select notification_id from public.claim_push_batch(1000)").fetchall()
        a.commit(); b.commit()
    ids_a, ids_b = {r[0] for r in ra}, {r[0] for r in rb}
    assert ids_a and not (ids_a & ids_b)
    payloads = be.sql("select title, body from public.notifications where group_id = %s", (game["group"],))
    aliases = {p["alias"] for p in be.pairs(game["group"])}
    assert not any(a in (p["title"] + p["body"]) for p in payloads for a in aliases), "no secret names in push payloads"
