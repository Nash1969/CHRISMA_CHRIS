# Test results

Only results that were actually run are listed. Each row names where the evidence lives.

## Backend (run 2026-12-16 on PostgreSQL 16.16 + pg_cron 1.6 + pgTAP 1.3.2, cloud workspace)

| Suite | Result | Evidence |
|-------|--------|----------|
| pytest `supabase/tests/sim` | **74 passed, 0 failed** (2026-12-16 12:20, incl. 5 removed-member tests) — earlier: 69 passed (two consecutive runs, 2026-12-16; includes 9 authorization tests in `test_cross_group.py`) | console output; rerun with `python3 -m pytest -q` |
| pgTAP `001_structure.sql` | **43/43 ok** (43rd: policy helpers not exposed via REST, added 2026-12-16) | `pg_prove` output |
| FCM helper tests (`node --test fcm.test.ts`) | **3/3 pass** | console output |
| pg_cron | `engine_tick()` job ran every minute: "cron job 1 completed: 1 row" | server log |

### Multiplayer simulations (full games to the Grand Reveal, scores checked against ground truth)
| Players | Rounds | Result |
|---------|--------|--------|
| 3 | 2 | pass |
| 5 | 4 | pass (+ achievements, tied champions) |
| 11 | 6 | pass |
| 30 | 3 | pass |
| 50 | 2 | pass |

### Allocation (all N−1 rounds): 3, 4, 5, 11, 30, 50 players: no self-draws, one give/one receive per round, no repeated ordered pair, unique aliases. All pass.

### Measured server timings (cloud workspace, single connection)
| Operation | Time |
|-----------|------|
| Start + allocate 50 players × 49 rounds (2,450 pairings, aliases, chats) | 266 ms |
| Start + allocate 30 × 29 | 102 ms |
| Task cycle (create → accept → submit → approve), 50-player game | median 3.2 ms, p95 4.1 ms |

### Privacy (multiple real participant identities + organizer, through RLS as role `authenticated`)
receiver cannot read their Chris (every readable table and RPC dumped and searched) · third players and organizer see no pairings ·
pair chats private · task reveal and Grand Reveal unlock exactly the right rows · final history visibility both modes ·
evidence storage upload/read rules · moderation never exposes authors · no secret names in push payloads: **all pass**.

### Failure and recovery
scheduler catch-up after full downtime · 8 concurrent ticks/reveals without duplicates · one failing group isolated and logged ·
exclusive push-queue claims: **all pass**.

## Hosted Supabase (project jloqyxwakocmpkybxkjk, ap-south-1, Postgres 17), 2026-12-16

| Check | Result |
|-------|--------|
| Structure after deploy | 29 tables, all with forced RLS; 0 anon table grants; 0 client INSERT/DELETE/TRUNCATE; 0 anon-executable functions; every definer function pins `search_path`; clients cannot run `grand_reveal`/`engine_tick` |
| Scheduler | `chrisma-engine-tick` every minute, `chrisma-housekeeping` daily 03:17 |
| Storage | `evidence` (private, 20 MB) and `avatars` (private, 2 MB), 6 policies |
| Policy helpers | 13 `rls_*`/`storage_can_*` helpers moved to non-exposed schema `private`; 0 left in `public`, 0 stale references, 21 policies use them |
| Removed member (D-11) | **REMOVAL_OK 6/6**: after removal in round 2 the player cannot read the round-2 pairing, alias or pair chat, nor round 3's players; `get_round_view` refuses round 2 and opens round 1 (history). Rolled back; 0 users/groups afterwards |
| Cross-group attack (`supabase/tests/hosted/cross_group_rollback.sql`) | **CROSS_OK denied=14/14**: a member of group B calling 14 RPCs on group A objects was refused every time; group A unchanged; rolled back (0 users/groups/tasks afterwards) |
| Rollback smoke test (`supabase/tests/hosted/smoke_rollback.sql`) | **SMOKE_OK**: 3 players, 2 rounds, tasks + guesses → status `revealed`, scores = ground truth, privacy leaks 0, reveal idempotent, 191 ms. Afterwards: 0 users, 0 groups, 0 profiles, 0 notifications, time override off |
| Security advisor | 35 "signed-in users can execute SECURITY DEFINER" warnings reviewed **one by one** (documentation/SECURITY_REVIEW_RPC.md): all pin `search_path=''`, none anon-executable, caller from JWT, object-derived group checks; proven by local and hosted attack tests. One low-risk finding F-1 (removed members can still read leaderboard/own chats/reveal) awaits an owner decision (D-11). 4 INFO "RLS enabled, no policy" = intended deny-all |
| Edge Functions | `delete-account` and `send-push` deployed (version 1, ACTIVE). `send-push` refuses every call until the owner sets its secrets; refusal not yet observed live (the PC shell was offline and the workspace cannot reach the host) |
| Performance advisor | 24 unindexed foreign keys fixed (migration `20261216001100_fk_indexes`); "unused index" notes are expected on an empty database |

## App (Flutter), on the owner's PC through the build runner

| Run | Result | Evidence |
|-----|--------|----------|
| `flutter pub get` | 156 dependencies resolved | reports/jobs/002-setup-fixed.log |
| `flutter analyze` | exit 0; 32 issues, all info/deprecation (T-09), no errors | reports/jobs/005-run.log |
| Goldens (`--update-goldens --tags golden`) | 2/2 generated | reports/jobs/005-run.log |
| Unit (`models_test`) | 8/8 pass | reports/jobs/005-run.log |
| Widget tests (job 006) | **20/20 pass** (8 unit, 2 golden, 10 widget) | reports/jobs/006-verify.log |
| Widget tests (job 005) | 12 pass / 8 fail in job 005. Causes found and fixed: splash timer overrode deep links (all `/g/...` tests landed on My Groups); overflows in group card chips, Welcome (short screens), dashboard hero row and bottom-nav labels at 2× text. Rerun pending (job 006) | reports/jobs/005-run.log |
| Debug APK | `flutter build apk --debug` succeeded (412 s first build) | reports/jobs/005-run.log |
| Emulator | `Medium_Phone_API_37.0` booted; `adb install` Success; app launched | reports/jobs/005-run.log |
| Debug APK (job 006, real backend config) | built 61 s, installed, launched | reports/jobs/006-verify.log |
| Screenshots 44 + 38 (job 006) | **82/82 captured on the emulator**, no framework exceptions logged. Compared with Figma: see SCREEN_FIDELITY_AUDIT.md (most screens are simplified compositions; 4 wrong captures, 2 rendering defects) | reports/screenshots/, reports/jobs/006-verify.log |
| Job 007 (shell, components, Lottie backdrops, screens 01–04) | analyze exit 0 (34 infos; 1 const lint fixed after), goldens 2/2 regenerated and inspected, tests **20/20**, debug APK built + installed, **82/82 screenshots**. Verified visually: Welcome/Login/Registration match Figma; back buttons, theme decorations, button types, segmented control, Assigned-tab link, offline saved view, loading and tied-rank captures fixed | reports/jobs/007-verify.log, reports/screenshots |
| Job 008 (auth deep link, screens 07/08, responsive + text-scale matrix) | running | — |

## MVP private debug APK (2026-12-16)

Checkpoint bf5efe1. Direct Flutter build with the ignored public client config succeeded after runner job 015 failed. No application or database changes. All 41 Flutter tests passed, including demo route and state checks. Logs in reports/mvp-{build,test,analyze}.log. The earlier responsive matrix remains unresolved and was excluded.

Verified releases/CHRISMA_CHRIS_v1.0.0_MVP.apk (1.0.0+1, min API 26, debug, v2 signature) by adb install -r on emulator-5554. Cold launch succeeded and Create account appeared. Android resolved the auth callback. Supabase Auth settings showed email signup enabled with confirmation required. The unsigned-in user endpoint returned 401. Live registration, confirmation, login, multiplayer and scheduled round changes still require a live session. No production data created.

SHA-256 8C6B74A6FE341ACF38412209C59BB2F7FF19B0018C61FF2D6DE2CC18FC8EB57F
