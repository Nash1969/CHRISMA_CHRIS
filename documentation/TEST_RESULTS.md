# Test results

## Android 1.0.6+7 (2026-12-17)

Both APKs passed signature verification against the published 1.0.5 certificate. Package com.chrismachris.game, minimum API 26, version code 7, non-debuggable, release-mode Dart AOT. ARM64 packages only arm64-v8a. Universal also includes armeabi-v7a and x86_64. Use the ARM64 split with the version offset disabled. Building only with --target-platform left extra plugin libraries for unsupported processors in the first candidate, which was rejected.

A disposable API 37 emulator was seeded with a test-only encrypted value via SecureSessionStorage.forTesting(), the saved-player marker and a cached SQLite score. Installed the previous 1.0.5 APK, then ARM64 (translated), then Universal (native x86_64) with adb install -r. Both launched and showed the expected lost-session guard without creating a replacement player. App ID, first install time and data directory identifiers persisted. A separate local probe read back the same test key, preferences and score after both updates. No physical phone, 32-bit runtime or live Supabase account was tested.

60 Flutter tests passed. Analysis completed with 40 informational notices. Build warnings included legacy Kotlin plugin usage and a Cupertino icon font reference.

### Rebuilding the Android test update

Use the original tester machine without production signing variables. In a temporary PowerShell process inside `app`, run the following commands. Keep the outputs separate and compare certificates and version codes to the previous APK before sharing.

```powershell
$env:CHRISMA_TEST_UPDATE = '1'
C:\flutter\bin\flutter.bat build apk --release --split-per-abi --target-platform=android-arm64 --dart-define-from-file=env/dev.json
C:\flutter\bin\flutter.bat build apk --release --target-platform=android-arm,android-arm64,android-x64 --dart-define-from-file=env/dev.json
```

## Home Screen web app (2026-12-17)

Release build succeeded with the v1.0.5+6 gameplay bundle unchanged. 60 Flutter tests passed, analysis reported 40 informational notices. Both checks in `node --test scripts/pwa.test.mjs` passed, including offline fallback and bypass of game requests. Local Chrome at 390 x 844 loaded the manifest, registered the scoped worker, decoded the Apple icon and rendered onboarding. Physical iPhone installation and mixed-device sessions remain unverified.

## Late joining v1.0.5+6 (2026-12-17)

Migration 20261217000100 deployed. The hosted late_join_rollback.sql check passed and rolled back. Two approvals during active and paused play preserved round one, all prior aliases and a seeded score. Non-organizer approval, unopened chat writes and final-round invitations were rejected. Both players entered round two with zero points. Local database regressions also passed.

All 60 native Flutter tests passed. Analysis reported 40 informational notices. The Android emulator accepted an in-place install with the previous certificate. First launch timed out during a System UI stall. Cold retry opened name-only onboarding offline. Chrome widget tests stalled loading the test iframe. The web release compiled, displayed the splash screen locally and matched the published JS checksum. No physical Safari or live cross-device game was tested.

## Browser release (2026-12-17)

The JS release build succeeded. All 58 native tests passed. Analysis passed with 40 informational findings. The deployed page, JS and CanvasKit returned HTTP 200. At 390 x 844 the live browser displayed onboarding and enabled play after name input. Supabase reported anonymous sign-in enabled and accepted signup, preview and join CORS preflights. No hosted player was created. Automated Flutter Chrome tests stalled loading the first iframe and were stopped. Physical Safari, camera, media uploads, session recovery and a live mixed-device round remain unverified.

Only results that were actually run are listed. Each row names where the evidence lives.

## 1.0.4+5 verification (2026-12-16)

On December 17, the emulator accepted a repeat install with the original install timestamp. After a startup timeout and an Android System UI prompt, a cold launch returned OK and the welcome screen was confirmed by UI inspection and screenshot. The APK contains 179,928,067 bytes. The poster and README QR codes both decode to the public v1.0.4 APK.

58 Flutter tests passed, including owner deletion in the waiting lobby and hiding the shortcut from participants. Analysis with --no-fatal-infos passed with 41 informational findings. The local PGlite rollback test covered an owner-only scheduled group, an active group and a revealed group. No hosted data was changed. Android accepted the debug APK over 1.0.3 and retained firstInstallTime. The first cold launch returned OK before the emulator disconnected. Physical phone verification remains outstanding.

## 1.0.3+4 verification (2026-12-16)

- Reproduced on Android using the real router and fictional demo data. At frame 24 the previous picker had scheduled 26 route notifications and stacked 23 results and stamps. A mounted picker kept scheduling replacements on rebuild after invalidation. The corrected flow had 3 notifications and one result and stamp. Back returned to the game. See local reports `guess-before.log` and `v103-retry-guess_flow.log`.
- `flutter analyze --no-pub --no-fatal-infos` succeeded with 41 informational diagnostics. Standard analysis treats infos as failures. All 56 Flutter tests passed including retries, reduced motion, owner confirmation, access loss and scoped SQLite eviction. See `v103-analysis.log`, `v103-final.log` and runner job 017.
- The first final Android run disconnected. Both integration tests passed on rerun. Anonymous SDK persistence used simulated HTTP and real encrypted Android storage. No new hosted anonymous accounts were created.
- Local in-memory PostgreSQL (PGlite with the Supabase stub) passed deletion, cleanup scope and ticket replay, smoke, removed-member (6/6) and cross-group (14/14) tests. Hosted migration 20261216001300 and rollback-only deletion tests passed with three live groups before and after. Both active and revealed groups were tested under synthetic authenticated claims.
- Android SDK verified identical certificate SHA-256 and package ID for debug builds 1.0.2+3 and 1.0.3+4. Emulator install with `adb install -r` kept firstInstallTime. After a System UI timeout, a cold launch returned OK in 4937 ms and a screenshot confirmed full-name onboarding.
- APK SHA-256 is `0e5e5e331164280e55a819f26a00515dcf1fec5e97c8bebc3205d7a762bf7ec3` (202,944,754 bytes).
- The cleanup function and schedule were deployed. The first unauthenticated probe returned HTTP 401 at the gateway. Verify single-use ticket handling before distributing the APK.
- Physical-device and real-account upgrade checks remain outstanding. No real group or evidence object was deleted.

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

## Android 1.0.1+2 registration investigation (2026-12-16)

The 14:18:22 IST phone request reached Auth. Gateway POST /auth/v1/signup returned HTTP 400 email_address_invalid. Auth rejected the address before profile creation. The underlying provider validation reason is unknown. Postgres showed no errors in the inspected hour. A read-only aggregate query returned zero auth users, profiles and missing profiles. The profile trigger was enabled, used display_name, ran as definer with INSERT permission, and forced RLS remained enabled. The Android redirect was allowlisted. Signup and email confirmation were enabled. The default sender had a two-email hourly limit and restricted recipients.

The debug update shows sanitized error codes and brings registration feedback into view. Flutter tests passed 50/50, analysis reported 39 infos only. APK signature verified, emulator update succeeded and Create account appeared. SHA-256 C105FB6C80C87BBE6F67B876B9D2DCB2F734306F050B9E83A11203B3BFCEA937. External email delivery and a full real account lifecycle require verification after SMTP setup.

## Name-only Android 1.0.2+3 (2026-12-16)

- Hosted anonymous sign-ins enabled and checked through the public Auth settings endpoint. The limit is 30 per IP per hour. Email settings for existing accounts and database policies remain intact.
- Automatic approval review blocked persistent hosted signup tests because the project requires rollback. No real Auth sessions were issued by this check. A hosted SQL transaction used three temporary anonymous auth rows with authenticated role claims and no email. The first assertion incorrectly included a giver's own assignment. The corrected check denied access to other givers' mappings and finished with intentional P0001 ANON_ROLLBACK_OK. Three profiles, invitation approval, organizer controls, two rounds, six assignments, chat and history, task approvals, sealed guesses, 30 points each and Grand Reveal passed. Follow-up counts showed no test users, groups or profiles and clock override false.
- Android offline integration test passed after fixing a duplicate constructor. Mock HTTP and actual Supabase SDK with isolated Android encrypted storage verified a name-only request, restoration into a fresh client, and blocking replacement. This does not establish live sign-in or a live session across process restarts.
- Flutter tests passed 44/44. Analysis completed with 38 informational findings and no errors or warnings. Configured debug APK signature verified. Emulator install and cold launch passed. Welcome screenshot inspected in reports/screenshots/NoLogin-welcome.png. No physical phone connected.
- releases/CHRISMA_CHRIS_NoLogin.apk SHA-256 3F5A771979B1DF50F25BCA2FBE8789ABC7C68C77B7F116066C7B4D7C3AB675EE
