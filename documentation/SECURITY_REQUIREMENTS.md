# Security requirements and how each is met

| # | Requirement | Implementation | Verified by |
|---|-------------|----------------|-------------|
| S-01 | Server decides scores, identities, deadlines, permissions | All game writes are SECURITY DEFINER RPCs; clients have no INSERT/UPDATE/DELETE on game tables; `app_now()` server clock | `test_direct_writes_and_private_tables_denied`, pgTAP grants checks |
| S-02 | Receivers never learn their Chris before a reveal | giver→receiver only in `assignments`/`secret_identities`; tasks/chat reference opaque `assignment_id`; pair messages have no sender id; RLS `rls_assignment_visible` | `test_receiver_never_sees_their_chris` (dumps every readable table and RPC) |
| S-03 | Third players and the organizer see no pairings | RLS limits assignments/aliases/conversation members to own rows; `admin_overview` returns counts only | `test_third_players_and_organizer_see_no_pairings` |
| S-04 | Delayed guess correctness | `guesses.is_correct` stays NULL until `reveal_assignment`; `submit_guess` returns only attempt counters | `test_guess_attempts_and_latest_guess_scores`, child view test |
| S-05 | Idempotent scoring | `points_ledger` unique (source_type, source_id, user_id), append-only trigger | concurrency test, full-game ledger checks |
| S-06 | Idempotent Grand Reveal and scheduler | row lock + status check; `FOR UPDATE SKIP LOCKED`; per-group subtransactions | `test_concurrent_ticks_and_reveals_do_not_duplicate`, `test_failing_group_does_not_block_others` |
| S-07 | Private evidence | private bucket; upload only by receiver of an accepted task in an active game; read only by the pair; signed URLs 5 min | `test_evidence_storage_policies` |
| S-08 | Notification payloads carry no hidden data | generic titles/bodies; payload `{route, kind, id}` only | `test_push_queue_claim_is_exclusive` (no aliases), fcm.test.ts |
| S-09 | No privileged credentials in the APK | app holds Supabase URL + anon key only (`Env`); release script refuses a prod.json containing "service_role" | code review, build-release.ps1 |
| S-10 | Secrets out of git / zips / logs | .gitignore (env, jks, key.properties, service accounts); keystore outside project; password via hidden prompt + process env only | .gitignore, scripts |
| S-11 | Session tokens stored securely | Supabase session in Android Keystore-backed `flutter_secure_storage` | SecureSessionStorage |
| S-12 | Offline cache never leaks across accounts | cache keys prefixed by user id; cleared on sign-out and account deletion | cache_store.dart, repository |
| S-13 | Safe deep links | only `/g/...`, `/groups`, `/notifications`, `/join?code=` followed from pushes | `models_test.dart` deep-link tests |
| S-14 | Abuse controls | message rate limit 20/min, task creation 5/min, message length 1000, task limit per round, evidence ≤ 20 MB, 5 submissions max | lifecycle tests |
| S-15 | Moderation without de-anonymising | reports store a text snapshot; "warn author" delivered by server; hidden content overwritten | `test_moderation_never_reveals_author` |
| S-16 | Minimal permissions | INTERNET, POST_NOTIFICATIONS; photo picker / system file picker (no broad storage); no location | AndroidManifest (after `flutter create`) |
| S-17 | SECURITY DEFINER hygiene | every definer function pins `search_path = ''` and uses qualified names | pgTAP check |
| S-18 | Time override cannot be abused in production | `engine_config.allow_time_override` defaults false; clients cannot update engine_config | pgTAP + `test_time_override_is_off_by_default_in_migrations` |
| S-19 | Account deletion | profile anonymised, devices removed, login deleted or scrubbed; other players' results preserved | delete-account function (not yet deployed) |
| S-20 | Production never shows demo data | release build without backend shows `NotConfiguredApp`; demo repository asserts `!kReleaseMode` | main.dart |

Residual risks (tracked in KNOWN_ISSUES.md): a malicious client can still read its own allowed data rapidly (rate limits apply to writes);
an organizer could invite a sock-puppet account to learn its pairings (inherent to the game; mitigated by approval flow).
