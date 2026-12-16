# Changelog

## [Unreleased] - 1.0.0+1 (in progress)
### Added
- Supabase backend: 29-table schema, forced RLS, server-authoritative game engine (allocation, rounds, tasks, guesses,
  reveals, ledger, achievements), messaging, moderation, notifications queue, storage policies, pg_cron scheduler.
- Edge Functions: `send-push` (FCM HTTP v1), `delete-account`.
- Backend test suites: 60 multiplayer/privacy/recovery simulations, 42 pgTAP checks, FCM helper tests.
- Flutter app: generated design tokens, bundled fonts and Phase 1 assets, widget library, 44 screens + 38 states,
  router with deep-link allow-list, offline cache, secure session storage, push service, debug-only demo data.
- Build runner, keystore and release scripts (password never stored).
- Project records: status, checklist, decisions, schema, API, security, screens, components, tests, issues, next steps.
### Changed / fixed (2026-12-16)
- Deployed the backend to Supabase project `chrisma-chris` (Mumbai); policy helpers moved to schema `private`;
  covering indexes for all foreign keys; hosted rollback-only smoke test added.
- App: `publishableKey` client init; RadioGroup migration; go_router ShellRoute for in-game tabs; splash no longer
  overrides deep links; overflow fixes (group card chips, Welcome on short screens, dashboard hero, bottom-nav labels).
- Android: application id `com.chrismachris.game`, minSdk 26, env-based release signing (never debug-signed),
  `kotlin.incremental=false` for cross-drive builds.
### Changed / fixed (2026-12-16, later)
- Security review of all 35 player RPCs with local (9 tests) and hosted (14/14 denied) attack tests; backend suite 69/69.
- Edge Functions `delete-account` and `send-push` deployed (push inert until the owner adds secrets).
- App: email links return to the app (`com.chrismachris.game://auth-callback`) + "Choose a new password" dialog.
- Design fidelity, from real emulator screenshots: Lottie review backgrounds hidden; Phase 1 shell (themes, app bars,
  48dp back button with parent fallback, sticky footer); 5 button types; inputs; checkbox; segmented control; spec widgets;
  screens 01–04 ported; tasks-tab link fix; offline cached view in demo; screenshot harness fixes; responsive matrix.
