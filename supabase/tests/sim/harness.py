"""Test harness for the CHRISMA CHRIS backend on a local PostgreSQL 16 (see supabase/tests/local/apply.sh).

Every player call runs in its own transaction as the `authenticated` role with a JWT `sub` claim, exactly how
PostgREST runs Supabase RPCs, so Row Level Security and privileges are really enforced. Time is controlled through
public.app_now() (engine_config.allow_time_override is switched on for the test database only).
All people in these tests are fictional.
"""
from __future__ import annotations

import json
import os
import uuid
from datetime import datetime, timedelta, timezone

import psycopg
from psycopg.rows import dict_row

DSN = os.environ.get("CHRISMA_TEST_DSN", "host=/tmp port=54329 user=postgres dbname=chrisma_test")

FIRST = ["Aarav", "Diya", "Ishaan", "Ananya", "Vihaan", "Saanvi", "Kabir", "Myra", "Reyansh", "Aadhya", "Arjun", "Kiara",
         "Vivaan", "Anika", "Advik", "Navya", "Rudra", "Ira", "Shaurya", "Tara", "Dhruv", "Meher", "Ayaan", "Riya", "Krish"]
LAST = ["Raman", "Iyer", "Nair", "Pillai", "Menon", "Rao", "Kumar", "Shetty", "Das", "Bose"]


class AppError(Exception):
    def __init__(self, code: str, detail: str | None = None):
        super().__init__(code)
        self.code = code
        self.detail = detail


class Backend:
    def __init__(self, dsn: str = DSN):
        self.admin = psycopg.connect(dsn, autocommit=True, row_factory=dict_row)
        self.dsn = dsn
        self.now = datetime(2026, 12, 1, 9, 0, tzinfo=timezone.utc)
        self.admin.execute("update public.engine_config set allow_time_override = true")
        self._user_conn = psycopg.connect(dsn, autocommit=False, row_factory=dict_row)

    # ── time ──
    def advance(self, **kw) -> datetime:
        self.now += timedelta(**kw)
        return self.now

    # ── raw access ──
    def sql(self, q: str, params=None):
        """Superuser query with the test clock applied."""
        with self.admin.transaction():
            self.admin.execute("select set_config('app.now', %s, true)", (self.now.isoformat(),))
            cur = self.admin.execute(q, params)
            return cur.fetchall() if cur.description else None

    def as_user(self, uid, q: str, params=None, role: str = "authenticated"):
        """Run one statement as a signed-in user (or anon when uid is None)."""
        conn = self._user_conn
        try:
            with conn.cursor() as cur:
                cur.execute(f"set local role {role}")
                claims = {"role": role} if uid is None else {"sub": str(uid), "role": role}
                cur.execute("select set_config('request.jwt.claims', %s, true), set_config('app.now', %s, true)",
                            (json.dumps(claims), self.now.isoformat()))
                cur.execute(q, params)
                rows = cur.fetchall() if cur.description else None
            conn.commit()
            return rows
        except psycopg.errors.RaiseException as e:
            conn.rollback()
            raise AppError(e.diag.message_primary, e.diag.message_detail) from None
        except Exception:
            conn.rollback()
            raise

    def rpc(self, uid, fn: str, *args):
        ph = ", ".join(["%s"] * len(args))
        rows = self.as_user(uid, f"select public.{fn}({ph}) as r", [json.dumps(a) if isinstance(a, (dict, list)) else a for a in args])
        return rows[0]["r"] if rows else None

    def tick(self, group=None):
        """Run the scheduler. With a group, only that group (keeps tests independent of each other's clocks)."""
        if group is not None:
            return self.sql("select public.engine_tick_group(%s) as r", (group,))[0]["r"]
        return self.sql("select public.engine_tick() as r")[0]["r"]

    # ── fixtures ──
    def make_users(self, n: int, tag: str = "") -> list[dict]:
        users = []
        for i in range(n):
            uid = uuid.uuid4()
            name = f"{FIRST[i % len(FIRST)]} {LAST[(i // len(FIRST)) % len(LAST)]}{'' if i < len(FIRST) * len(LAST) else i}"
            self.sql("insert into auth.users (id, email, raw_user_meta_data) values (%s, %s, %s)",
                     (uid, f"{uid.hex[:12]}@test.invalid", json.dumps({"display_name": name})))
            users.append({"id": uid, "name": name})
        return users

    def make_game(self, n: int, rounds: int = 5, hours: int = 24, settings: dict | None = None,
                  start_in_hours: float = 1, reveal_gap_hours: float = 0) -> dict:
        users = self.make_users(n)
        org = users[0]
        st = {"round_count": rounds, "round_hours": hours, "requires_approval": False}
        st.update(settings or {})
        starts = self.now + timedelta(hours=start_in_hours)
        reveal = starts + timedelta(hours=rounds * hours + reveal_gap_hours)
        res = self.rpc(org["id"], "create_group", f"Test group {n}", "Fictional players", "Asia/Kolkata",
                       starts.isoformat(), reveal.isoformat(), st, True)
        for u in users[1:]:
            self.rpc(u["id"], "join_group", res["invite_code"])
        return {"group": uuid.UUID(res["group_id"]), "code": res["invite_code"], "users": users, "org": org,
                "starts": starts, "hours": hours}

    def start(self, game: dict):
        self.now = game["starts"]
        self.tick(game["group"])

    def view(self, uid, group, round_id=None):
        return self.rpc(uid, "get_round_view", group, round_id)

    def pairs(self, group) -> list[dict]:
        """Ground truth (superuser only) for assertions."""
        return self.sql("""select r.round_no, a.id assignment_id, a.round_id, a.giver_id, a.receiver_id, a.status, si.alias
                             from public.assignments a join public.rounds r on r.id = a.round_id
                             join public.secret_identities si on si.assignment_id = a.id
                            where a.group_id = %s order by r.round_no""", (group,))

    def close(self):
        self.admin.close()
        self._user_conn.close()
