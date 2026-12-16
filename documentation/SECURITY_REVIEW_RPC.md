# Security review — the 35 client-callable SECURITY DEFINER functions

_Reviewed 2026-12-16 against Supabase advisor 0029 ("signed-in users can execute SECURITY DEFINER function")._

## Why these 35 warnings stay

CHRISMA CHRIS is server-authoritative. Clients have **no** INSERT/UPDATE/DELETE grant on any table. Every change goes
through one of these RPCs, which must run with owner rights so they can write rows that RLS hides from the caller (for example
creating a task without revealing the giver to the receiver). Revoking EXECUTE would break the app, and switching to SECURITY
INVOKER would require write grants plus policies that expose hidden pairings. The advisor's own remediation says "if that is
not intentional", and here it is intentional. Each function was therefore reviewed for the five risks below.

## Checks that apply to all 35 (verified by query and test)

| Check | Result | Evidence |
|---|---|---|
| `search_path` pinned to `''` (no schema hijacking) | 35/35 | pgTAP 43/43; `test_exactly_these_35_rpcs_are_client_callable_and_hardened` |
| Not executable by `anon` | 35/35 | `test_anon_cannot_execute_any_rpc` (real calls as `anon` → permission denied) |
| No other definer function is client-callable | exactly these 35 | same test compares the full list |
| Caller identity from the JWT only (`auth.uid()` via `require_user`/`require_organizer`), never from a parameter | 35/35 | code review below |
| Policy helpers not callable over REST | 0 in `public` (moved to `private`, migration `20261216001000`) | pgTAP test 43 |

`require_user()` fails `not_authenticated` without a JWT and `profile_missing` for deleted accounts.
`require_organizer(g)` additionally needs an **active** organizer membership of `g`.
`group_for_play(g)` needs an **active** membership and rejects paused games.

## Per-function review

**Object-derived group:** functions that take a task, round, request, report, invitation or conversation id read the
object first and use *its* `group_id`. A group id supplied by the client is never trusted for those.

| # | Function | Who may call | How cross-group access is blocked |
|---|---|---|---|
| 1 | `admin_overview(g)` | organizer of g | `require_organizer(g)` |
| 2 | `anonymise_my_account()` | the caller, about themself | acts only on `auth.uid()`; refused while organizing an open group |
| 3 | `cancel_task(task)` | giver of that task | row loaded with `a.giver_id = caller` → otherwise `not_found`; then `group_for_play(task.group_id)` |
| 4 | `create_group(...)` | any signed-in user | creates a new group with the caller as organizer; settings validated server-side |
| 5 | `create_invitation(g, …)` | organizer of g | `require_organizer(g)`; refused after the game starts |
| 6 | `create_task(g, …)` | the caller's active Chris assignment in g's current round | `group_for_play(g)` + assignment `giver_id = caller`; category/limit/rate checks |
| 7 | `decide_join_request(req, …)` | organizer of the request's group | object-derived: `require_organizer(request.group_id)` |
| 8 | `end_game_early(g)` | organizer of g | `require_organizer(g)` |
| 9 | `get_conversations(g)` | member of g | membership check + rows filtered to `cm.user_id = caller` (see F-1) |
| 10 | `get_leaderboard(g)` | member of g | membership check; names/points only, never pairings (see F-1) |
| 11 | `get_reveal(g)` | member of g, after the reveal | membership + `status = 'revealed'`; honours `final_history_visibility` (see F-1) |
| 12 | `get_round_view(g, r)` | active member of g | `is_group_member(g)`; hidden Chris returned as alias only |
| 13 | `join_group(code)` | any signed-in user with a valid code | code validated (`valid_invitation`); approval flow if enabled |
| 14 | `leave_group(g)` | active member of g | `is_group_member(g)` |
| 15 | `list_reports(g)` | organizer of g | `require_organizer(g)`; authors of anonymous content never returned |
| 16 | `mark_conversation_read(c)` | the caller's own membership row | `where user_id = auth.uid()` (touches nothing else) |
| 17 | `mark_notifications_read(ids)` | the caller's own notifications | `where user_id = auth.uid()` |
| 18 | `moderate_report(report, action)` | organizer of the report's group | object-derived `require_organizer(report.group_id)`; target was bound to that group when reported |
| 19 | `pause_game(g)` | organizer of g | `require_organizer(g)` |
| 20 | `preview_invitation(code)` | any signed-in user with a valid code | returns only public invitation facts (11 fields; tested) |
| 21 | `publish_group(g)` | organizer of g | `require_organizer(g)` |
| 22 | `register_device(token, …)` | the caller | token stored for `auth.uid()` |
| 23 | `remove_member(g, user)` | organizer of g | `require_organizer(g)` + target must be a member of g |
| 24 | `report_content(type, id, …)` | a party to that message/task/submission | object loaded only if the caller is in the conversation / is giver or receiver; group taken from the object |
| 25 | `respond_task(task, …)` | receiver of that task | `receiver_id = caller` else `not_found`; `group_for_play(task.group_id)` |
| 26 | `resume_game(g)` | organizer of g | `require_organizer(g)` |
| 27 | `review_task(task, …)` | giver of that task | row loaded with `giver_id = caller`; points written server-side, idempotent ledger |
| 28 | `revoke_invitation(inv)` | organizer of the invitation's group | object-derived `require_organizer(inv.group_id)` |
| 29 | `send_message(c, …)` | member of that conversation | `is_group_member` + conversation membership; rate limit; author kept in private `message_authors` |
| 30 | `set_conversation_muted(c, …)` | the caller's own membership row | `where user_id = auth.uid()` |
| 31 | `start_game(g)` | organizer of g | `require_organizer(g)`; minimum players enforced |
| 32 | `submit_guess(round, user)` | receiver in that round | object-derived `group_for_play(round.group_id)` + receiver assignment; guessed user must be in the round and not the caller |
| 33 | `submit_task(task, …)` | receiver of that task | `receiver_id = caller`; evidence paths must be `<group>/<task>/…`; size and count limits |
| 34 | `unregister_device(token)` | the caller | `where user_id = auth.uid()` |
| 35 | `update_group(g, …)` | organizer of g | `require_organizer(g)`; schedule/rules locked once started |

## Attack tests (real calls as the `authenticated` / `anon` roles)

| Test | What it proves | Local (PG 16) | Hosted (Supabase) |
|---|---|---|---|
| `test_outsider_cannot_touch_another_group` | 25 RPCs called by a member of another group on group A objects are all denied, and group A, its report and invitation are unchanged | pass | 14 of these repeated in `tests/hosted/cross_group_rollback.sql`: **CROSS_OK denied=14/14**, rolled back |
| `test_decide_join_request_is_organizer_of_that_group_only` | the organizer of group A cannot decide requests of group C | pass | n/a |
| `test_members_cannot_use_organizer_rpcs` | 9 organizer RPCs → `not_organizer` for an ordinary member | pass | n/a |
| `test_task_actions_belong_to_the_right_party` | a third member, the giver and the receiver can each only do their own task steps; foreign evidence paths rejected | pass | n/a |
| `test_guess_targets_must_be_in_the_round` | no guessing yourself or an outsider | pass | n/a |
| `test_self_scoped_rpcs_only_touch_own_rows` | read/mute/notification/device RPCs cannot touch other users' rows | pass | n/a |
| `test_invitation_preview_needs_a_valid_code_only` | preview fields are limited; revoked or unknown codes are rejected | pass | n/a |
| `test_exactly_these_35_rpcs_are_client_callable_and_hardened` | the client-callable surface is exactly these 35, all definer + pinned search_path + no anon | pass | structure query 2026-12-16: same 35 |
| `test_anon_cannot_execute_any_rpc` | all 35 → permission denied for `anon` | pass | anon-executable functions = 0 |

Full backend suite: **74/74 pytest** (after D-11), **43/43 pgTAP**.

## Findings

| ID | Finding | Risk | Status |
|---|---|---|---|
| F-1 | Former members (removed / left). Owner decision D-11 (2026-12-16): keep their own history read-only, deny everything current or future. While implementing it, a **real leak** was found and fixed: `get_round_view` still answered a removed player for the running round and returned their **voided current pairing** (child's name and own alias). The RLS helpers also allowed the voided assignment, the current pair chat and future rounds' player lists. | **Fixed** | Migration `20261216001200_removed_member_access` (helpers + `get_round_view` patch). Tests: `test_removed_member.py` 5/5 locally; hosted rollback check **REMOVAL_OK 6/6** |
| F-2 | Advisor INFO "RLS enabled, no policy" on `alias_words`, `engine_config`, `message_authors`, `scheduled_jobs`. | None | Intended deny-all internal tables. |
