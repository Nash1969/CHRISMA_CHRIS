# CHRISMA CHRIS changes

## 1.0.6+7 Android (2026-12-17)

Optimized ARM64 (26.5 MB) and Universal (73.6 MB) APKs replace the previous 180 MB debug download for testers. Both retain the existing signing certificate, Android package, encrypted session storage and Supabase project. Install over the current app. No database or gameplay changes.

## 1.0.5+6 web update (2026-12-17)

Added Home Screen installation, Christmas icons and a reconnect screen for offline launches. The web app uses the same URL, multiplayer backend, game code and invitation codes. Install before creating a player. Safari and the installed app may keep separate identities.

## 1.0.5+6 (2026-12-17)

Android and web organizers can invite players during active or paused games with a round still to come. Every late request requires approval. The server reserves seats until the next round opens and blocks access to future pairings and chats. Existing players keep their scores and aliases. If the server cannot find safe pairings, approval fails without changing the game. Requires Supabase migration `20261217000100`.

## 1.0.4+5 (2026-12-16)

Owners can open Group settings directly from the waiting lobby and delete a group before the first round. This works with only one player. The confirmation, permissions and scoring rules are unchanged. No migration is required beyond 20261216001300.

## 1.0.3+4 (2026-12-16)

Private Android debug build. Install over 1.0.2 without uninstalling or clearing app storage.

- Fixed a Guess Who navigation loop that stacked result screens and sealing animations.
- Added a loading state, duplicate tap protection, attempt-specific retries and readback after a lost response. Guesses remain sealed until reveal.
- Added permanent owner-only deletion under Group settings with exact DELETE confirmation. Removed groups leave the active screen and local group caches after access is checked.
- Added migration 20261216001300, retained security audit records and scheduled evidence cleanup through the Storage API.
- Preserved name-only onboarding, anonymous sessions, invitation codes, multiplayer, leaderboard, guessing, 10 task points, 5 guess points and one attempt per round.

See [verification results](documentation/TEST_RESULTS.md) for scope and limitations.

## 1.0.2+3

Introduced name-only onboarding and encrypted anonymous session persistence.

## 1.0.1+2

Improved feedback for registration failures in the earlier email-based flow.

## 1.0.0+1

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
