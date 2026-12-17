# Decision register

Status values: **Proposed (unapproved)** = implemented as a default behind settings, needs the owner's sign-off before release.
**Decided** = settled technical choice. Change any of these by telling Claude; each is a small, isolated change.

| ID | Decision | Status | Where |
|----|----------|--------|-------|
| D-01 | Minimum 3 players to start; the game will not auto-start below that and the organizer is notified once. | Proposed (unapproved) | `engine_config.min_participants`, `do_start_game` |
| D-02 | Organizers may approve new players for the next round. Split one eligible unrevealed pairing per unopened round per newcomer. Preserve all existing names, scores and played rounds. | Owner approved 2026-12-17 | `20261217000100_late_join.sql` |
| D-03 | Pause freezes the clock: on resume, the current round end, all later rounds, the game end and the reveal move by the pause length. | Proposed (unapproved) | `pause_game`, `resume_game` |
| D-04 | A Chris can withdraw a task only before it is accepted. | Proposed (unapproved) | `cancel_task` |
| D-05 | Ending early closes all rounds and triggers the Grand Reveal immediately; unplayed rounds are voided, never revealed. | Proposed (unapproved) | `end_game_early`, `do_end_game` |
| D-06 | Tied top scores share the Champion title (competition ranking 1,2,3,3,5). | Proposed (unapproved) | `get_leaderboard`, `award_achievements` |
| D-07 | Removing a player mid-game voids their remaining pairings: their child has no Chris (and their Chris has no child) for those rounds. | Proposed (unapproved) | `detach_member` |
| D-08 | "Early task reveal" interpreted as: a Chris may mark ONE task "reveals my identity"; approving it reveals that round's Chris to the child (if the group's reveal policy allows). Guesses for that round are then scored. | Proposed (unapproved), interpretation of the brief | `create_task`, `review_task` |
| D-09 | Guessing: up to N attempts per round (default 1); only the LAST guess scores; correctness stays hidden until that identity is revealed (task reveal or Grand Reveal). Guesses for past rounds remain allowed until the game ends. | Proposed (unapproved) | `submit_guess`, `evaluate_guesses` |
| D-10 | Submitted proof can still be reviewed after the round ends (setting on by default); unreviewed submissions expire at the Grand Reveal. | Proposed (unapproved) | `close_round`, `review_task`, `grand_reveal` |
| T-01 | Allocation: one CSPRNG shuffle of members, then a distinct cyclic offset per round (1..N−1). Guarantees no self-draws, one give + one receive per round, no repeated ordered pair; rounds capped at N−1. | Decided | `allocate_game` |
| T-02 | Aliases: 50×50 word pool shuffled per game, unique per game (supports 50 players × 49 rounds). | Decided | `alias_words`, `allocate_game` |
| T-03 | Pair messages store `sender_role` only (no sender id); a private `message_authors` table lets the server rate-limit and warn authors without exposing them. | Decided | `messages`, `message_authors` |
| T-04 | Moderation never reveals anonymous authors to the organizer: "warn author" is delivered by the server. Hidden content is overwritten (snapshot kept in the report). | Decided | `moderate_report` |
| T-05 | Deleting an account scrubs personal data but keeps an anonymous "Former player" in finished games so other players' results stay correct. | Decided | `anonymise_my_account`, `delete-account` |
| T-06 | Firebase is configured with client values via `--dart-define` (no google-services.json in the repo). Without them, push is off and the in-app inbox still works. | Decided | `PushService`, `Env` |
| T-07 | Voice-note proof is chosen from an audio file (file picker) in v1; in-app recording is a follow-up. | Decided for v1 | `SubmitTaskScreen` |
| T-08 | Timezone display: Asia/Kolkata default per group; all server logic in UTC. | Decided | `groups.timezone` |
| T-09 | Stay on `package:flutter/material.dart` for v1 although Flutter 3.47+ deprecates it in favour of `package:material_ui` (flutter.dev, v1.14.0). Migrating needs `dart fix --code=migrate_design_widgets` plus `MaterialUiCompatibilityBridge` because go_router, lottie, flutter_svg and image_picker still use the old library. The ~45 deprecation notices are left visible, not suppressed. Revisit after v1. | Decided for v1 | all UI files |
| T-10 | Supabase client initialised with `publishableKey` (new `sb_publishable_…` keys; the legacy anon key still works). Build env name `SUPABASE_PUBLISHABLE_KEY`, falling back to `SUPABASE_ANON_KEY`. Release script refuses `sb_secret_`/`service_role` keys. | Decided | `env.dart`, `main.dart`, `build-release.ps1` |
| T-11 | Row-level-security and Storage policy helpers (`rls_*`, `storage_can_*`) live in schema `private`, which PostgREST does not expose, so they cannot be called as `/rest/v1/rpc/...`. Policies bind by OID; `authenticated` keeps USAGE/EXECUTE because policies run as the caller. | Decided | migration `20261216001000_private_helpers` |
| T-12 | Every foreign key has a covering index (Supabase advisor 0001). | Decided | migration `20261216001100_fk_indexes` |
| T-13 | The splash screen only navigates if the app is still on `/`; a deep link or notification tap that already moved on is never overridden. | Decided (bug fix) | `SplashScreen` |
| T-14 | Fixed-height bottom navigation clamps label text scale at 1.3× (as Material's NavigationBar does); all other text scales freely and screens scroll instead of overflowing. | Decided | `GroupShell`, `WelcomeScreen` |
| D-11 | Should players who were removed by the organizer (or left) still read the group's leaderboard, their own past chats and the Grand Reveal? Current behaviour: yes (membership row of any status). Alternative: active members only. No hidden identity is exposed either way. | **Decided by owner 2026-12-16**: former members keep read-only access to the historical leaderboard, their own closed-round chats, tasks, submissions and evidence, their points and achievements, and the reveal of rounds they played (original policy). They lose the current round, future rounds, new tasks, messages and guesses, the group chat and all admin. Enforced in RLS and RPCs. | migration `20261216001200`, `test_removed_member.py` |
| T-15 | Email links (confirm sign-up, reset password) return to the app via `com.chrismachris.game://auth-callback` (intent filter + `emailRedirectTo`/`redirectTo`); a reset link opens "Choose a new password". Owner adds the URL to Supabase Auth Redirect URLs. | Superseded by name-only onboarding | AndroidManifest, `SupabaseGameRepository`, `main.dart` |
| T-16 | `delete-account` runs with the gateway JWT check off and verifies the caller in code with `auth.getUser` (compatible with Supabase's new JWT signing keys). `send-push` is protected by `x-dispatch-secret`. | Decided | Edge Functions, `config.toml` |
| T-17 | Component fidelity: buttons follow Phase 1's five types (Primary, Secondary, Outline, Ghost = text only, Destructive), 58/52/48dp, no glow; Back is a 48dp ivory-6% circle; Segmented uses surface track + elevated gold-outlined selection; screens are ported from `src/screens/*.ts` 1:1. | Decided | `buttons.dart`, `scaffold.dart`, `forms.dart`, `spec.dart` |
| T-18 | Phase 1 Lottie files keep their solid "Background" review layer on disk; the app hides it at runtime (`ValueDelegate.transformOpacity(['Background'], 0)`). | Decided | `AppLottie` |
| T-19 | "Keep me signed in" (Login): when switched off, the next cold start signs the user out. | Superseded by automatic session restoration | `LoginScreen`, `SplashScreen` |
| D-12 | QR invitations: approved by the owner. The QR carries only the invitation code (no user data or keys); scanning fills the code and the backend validates it as usual. | Decided by owner 2026-12-16 | Lobby, Join Group |

## Owner change for Android 1.0.2+3

The welcome screen asks only for a full name. Supabase anonymous Auth supplies each player's authenticated UUID.
Returning players use the existing encrypted session. Reset requires an explicit warning and confirmation.
Email screens, email links and the optional sign-out on cold start are retired. The confirmed scoring defaults
are enabled leaderboard and guessing, 10 task points, 5 guess points and one guess per round.
This change does not approve other pending rule decisions.
