# Project status: CHRISMA CHRIS Phase 2 (Android)

## Android 1.0.3+4 (2026-12-16)

The current private debug build uses name-only onboarding. The Guess Who navigation loop was reproduced and fixed. Owner deletion and attempt-specific guess retries use migration 20261216001300. See [test results](documentation/TEST_RESULTS.md) and [changes](CHANGELOG.md) for the current evidence and limitations. Older build counts and email onboarding notes below are historical.


_Last updated: 2026-12-16 11:55 IST_

Status words used here: **implemented** (code written), **verified** (ran and passed, with evidence), **not yet run**.

| Area | State | Evidence |
|------|-------|----------|
| Environment (Windows PC) | Flutter 3.50.1 / Dart 3.14.0, Android SDK 37, NDK 28.2, Java 21, AVD `Medium_Phone_API_37.0`. Emulator acceleration check passed and the AVD boots. | reports/environment-check.log, reports/jobs/005-run.log |
| Backend schema, RLS, engine | implemented, **verified** locally (PostgreSQL 16.16) and **deployed** to Supabase | 60/60 pytest, 43/43 pgTAP; hosted rollback smoke test SMOKE_OK |
| Supabase project | **created and deployed**: `chrisma-chris` (ref jloqyxwakocmpkybxkjk), Mumbai ap-south-1, free plan, Postgres 17. 12 migrations applied; security/performance advisors reviewed | DEPLOYMENT notes below, TEST_RESULTS.md |
| Production data | none: no users, no groups (smoke test runs in a rolled-back transaction) | hosted count query after smoke test: 0/0/0/0 |
| Edge Functions | `delete-account` and `send-push` **deployed** (ACTIVE v1). Push stays off until the owner adds Firebase + dispatch secrets; not yet exercised from a device | DEVICE_AND_LIVE_TEST_GUIDE.md §5–6 |
| Security review of the 35 player RPCs | **done**: each reviewed and attacked locally (9 tests) and on the hosted project (14/14 denied). One owner decision open (D-11) | documentation/SECURITY_REVIEW_RPC.md |
| Flutter app | **compiles**; `flutter analyze` exit 0 (32 infos/deprecations, T-09); debug APK **built, installed and launched** on the emulator | reports/jobs/005-run.log |
| App tests | **20/20 pass** in job 006 (the 8 earlier failures verified fixed) | reports/jobs/006-verify.log |
| Android screenshots (44 + 38) | **82/82 captured** (job 006). Fidelity vs Figma: mostly simplified compositions, see SCREEN_FIDELITY_AUDIT.md. Job 007 verified: shell, components, Lottie backdrops, screens 02–04 now match Figma, capture errors fixed. Jobs 008/009 (screens 07–10, responsive/text-scale matrix, auth deep link) running | reports/screenshots/ |
| Firebase / push | not configured | n/a |
| Release signing / APK | not started (owner-run scripts) | n/a |

See documentation/IMPLEMENTATION_CHECKLIST.md for item-level status and NEXT_STEPS.md for what happens next.

## 2026-12-17 | Late admission, 1.0.5+6

D-02 now permits organizer approval for next-round entry on Android and web. Migration 20261217000100 deployed. Android and web v1.0.5 published. Local Flutter tests passed (60), analysis returned only 40 informational notices. Local PostgreSQL via PGlite passed late admission, group deletion, cleanup, smoke, removed-member and cross-group checks. Hosted `supabase/tests/hosted/late_join_rollback.sql` passed with rollback.

## 2026-12-17 | Android 1.0.6+7

Optimized direct downloads use the existing test certificate. ARM64 is primary and Universal is the fallback. Both use version code 7. The production signing path is separate. No hosted backend changes. See documentation/TEST_RESULTS.md for emulator coverage and limitations.
