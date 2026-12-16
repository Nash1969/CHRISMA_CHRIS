# Implementation checklist (Phase 2)

Legend: ✅ verified with evidence · 🟡 implemented, not yet verified · ⬜ not started · ⏸ blocked on the owner

## 0. Setup
- ✅ Environment discovery (reports/environment-check.log)
- ✅ Phase 1 originals copied unchanged to design/original-packages; tokens to design/tokens
- ✅ Persistent records (this folder, CLAUDE.md, PROJECT_STATUS.md)
- 🟡 Build runner (scripts/build-runner.ps1): written; not yet started by the owner
- ⬜ git repository initialised on the PC (after first successful build)

## 1. Backend (Supabase / Postgres)
- ✅ Schema: 29 tables, constraints, indexes (DATABASE_SCHEMA.md)
- ✅ RLS forced on every table; client writes only via RPC; anon denied
- ✅ Allocation (cyclic offsets, CSPRNG), unique aliases (3/4/5/11/30/50 players)
- ✅ Group lifecycle: draft/scheduled/active/paused/ended/revealed; rounds scheduled/active/paused/closed
- ✅ Tasks (send/accept/decline/cancel/submit/review/expire), evidence paths, limits
- ✅ Guessing with delayed correctness; latest guess scores
- ✅ Idempotent ledger; competition ranking; achievements at reveal
- ✅ Early task reveal (D-08), idempotent Grand Reveal, early end (D-05)
- ✅ Messaging (anonymous pairs, group chat), rate limits, idempotent client ids
- ✅ Moderation without de-anonymising; reports
- ✅ Notifications queue with preferences; push claim/complete
- ✅ pg_cron scheduler (engine_tick every minute) and housekeeping
- ✅ Storage buckets + policies (evidence, avatars)
- 🟡 Edge Functions send-push / delete-account (FCM helpers unit-tested; functions not deployed)
- ⏸ Supabase project creation + `supabase db push` (owner creates the project)

## 2. App foundation
- 🟡 Generated tokens (colors, typography, spacing, radius, shadows, durations, curves, breakpoints) + theme + extensions
- 🟡 Bundled fonts (OFL) and Phase 1 Lottie/SVG/icons/recommendations
- 🟡 Repository (Supabase), demo repository (debug only), offline cache (Drift), secure session storage
- 🟡 Router with auth redirects and deep-link allow-list; push service
- 🟡 Widget library (58 Figma components mapped, see COMPONENT_IMPLEMENTATION_MATRIX.md)

## 3. Screens: 44 primary + 38 states (SCREEN_IMPLEMENTATION_MATRIX.md)
- 🟡 All implemented and routed; pending compile, analyze, tests and emulator screenshots

## 4. Quality
- 🟡 Unit tests (models, formatting, deep links, error copy), widget tests (10), golden tests (2), integration screenshots, perf run
- ✅ Backend: 60 pytest simulations + 42 pgTAP + 3 FCM helper tests
- ⬜ Accessibility pass on device (TalkBack, 200% text)
- ⬜ Performance measurements on emulator

## 5. Release
- ⏸ Release keystore (owner runs scripts/create-keystore.ps1)
- ⏸ Production config app/env/prod.json (needs the Supabase project)
- ⬜ Signed release APK + SHA-256 (owner runs scripts/build-release.ps1)
- ⬜ Packages: Android_Source, Backend, Flutter_Assets, Test_And_Validation
- 🟡 Guides: user, organizer, developer, deployment, installation, security report, release notes, final validation report
