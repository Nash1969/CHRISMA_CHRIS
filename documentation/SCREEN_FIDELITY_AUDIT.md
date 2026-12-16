# Screen fidelity audit — Android vs approved Figma (Phase 1)

**Evidence:** real Android screenshots from job 006 (emulator `Medium_Phone_API_37.0`, 1080×2400, debug build, fictional demo data,
`D:\CHRISMA_CHRIS\reports\screenshots\*.png`). They were compared side by side with the Phase 1 reference renders
(`previews/reference-renders/*.png`, 390×845) in 21 comparison sheets.

**Ratings**

- **Match:** same structure and content; at most spacing or copy nits.
- **Minor:** same structure; some components, copy or details differ.
- **Major:** a simplified or different composition. The design system (colours, type families, cards, chips, nav) is
  correct, but the layout or key components of the Figma frame are missing.
- **Defect:** a rendering or functional bug, or a wrong capture.

## Cross-cutting findings (job 006) and status

| # | Finding | Affects | Status |
|---|---|---|---|
| X-1 | Every Phase 1 Lottie file has a solid "Background" layer for design-review renders. In the app it painted an opaque dark square behind each animation. | 10, 11, 27, 35, 36, guess states | **Verified job 007**: trophy (36) and fingerprint/stamp art render without boxes. Remaining sample-content layers (numerals, names, portraits, wordmark) are hidden per screen (`AppLottie.hide`, job 009). |
| X-2 | App bar did not follow the spec: no 48dp round back button; titles used h3 instead of h2/titleL; Back vanished when a screen was opened from a link. | all pushed screens | **Verified job 007** (round back buttons on all pushed screens, h2/titleL titles). |
| X-3 | Theme decorations missing: the aurora waves and particles, the midnight gold glow and snowflake, the mystery vignette and fingerprint. | all | **Verified job 007** (aurora waves, particles, snowflake, fingerprint visible). |
| X-4 | Buttons: the app's "ghost" was Figma's *Outline*; Figma *Ghost* is gold text only. Heights were 56/48/40 instead of 58/52/48, primary had a glow that Figma doesn't, and label weights differed. | all | **Verified job 007** (golden `buttons.png` + screens: Ghost is text-only, no glow). |
| X-5 | Segmented control was a gold pill; Figma uses a surface track with an elevated, gold-outlined selection. | 05, 15/16, 29, 38 | **Verified job 007** (screens 16, 29). |
| X-6 | Inputs: icon 18 muted vs 20 sage; label gap 6 vs 8; placeholder bodyM vs bodyL; error border 1 vs 2. | all forms | **Verified job 007** (screens 16, 29). |
| X-7 | The demo-data banner took about 56dp on every screen (not in Figma). | all (debug/demo only) | Reduced to a one-line strip; it stays visible so demo data can never pass for real data. |
| X-8 | `/tasks?tab=assigned` ignored when Tasks was already open (Received shown). | 16, state-no-assigned-task, notification links | **Verified job 007** (16 shows Assigned, state-no-assigned-task shows "No tasks assigned yet"). |
| X-9 | Offline demo scenario showed an error instead of saved data; production already served the cached view. | state-offline | **Verified job 007** (saved dashboard shown). Double banner found, fixed in job 009. |
| X-10 | Wrong captures: splash (already gone), loading-allocation (screen not reached), guess-result (= correct-guess), tied ranks (= leaderboard). | 01, state-loading-allocation, 28, state-tied | **Verified job 007** for loading-allocation and tied ranks; splash captured too early (logo not loaded): re-captured mid-animation in job 009. |
| X-11 | Figma screens show data the app does not load yet. Examples: My Groups card (round x of y, players, organizer, your alias, rank, compact countdown) and Home greeting/rank. | 05, 12, 37, 42 … | Open: needs a read-only RPC (`my_groups_overview`) and view fields. Backend change, tests first. |

## Per screen (job 006 evidence)

| Screen | Rating | Main differences from Figma | Next action |
|---|---|---|---|
| 01 Splash | Minor (job 007) | Captured after it had moved on. Figma: aurora, emblem 168, Cinzel wordmark, italic tagline, loader + "Opening the mystery club…". | Job 007: layout matches; emblem animation missing in capture (timing). Job 009: wordmark/tagline layers hidden, capture mid-animation |
| 02 Welcome | **Match (job 007)** | Figma: hero art card (open envelope + mask + particles), "Private Christmas mystery club" eyebrow, "Every round, a new mystery." headline, 3 pillar rows, free-forever note, sticky Create account / ghost link. | Ported in code; verify 007 |
| 03 Login | **Match (job 007)** | Figma: Back bar, small logo, serif "Welcome back", college email, keep-signed-in checkbox, "or" divider, rich-text sign-up link. | Ported (keep-signed-in is functional); verify 007 |
| 04 Registration | **Match (job 007)** | Figma: full name, college email, password + confirm, agreement checkbox, privacy banner, sticky disabled CTA + hint. | Ported; verify 007 |
| 05 My Groups | Major | Missing: Active/Upcoming/Finished segmented, live card with compact countdown, round progress, alias/rank pills, champion line, bottom nav. | Needs X-11 data |
| 06 Create Group | Major | Figma step 2 shows schedule card (date/time fields), round-duration chips, task limit, schedule preview card. App's step layout is simpler. | Port |
| 07 Join Group | Minor | Figma: separate code boxes with dash, "Scan QR code" outline button, invitation preview card. App shows illustration + code boxes. | Ported in code (job 008), except QR scanning (needs a camera-scanner package: owner decision); verify |
| 08 Waiting Lobby | Minor | Figma: Hero countdown panel (HH:MM:SS boxes), players grid with HOST tag, invitation QR card. App: big digits, list; showed 00:00:00 when start passed with too few players. | Ported in code (job 008); QR image pending owner decision; verify |
| 09 New Round | Major (job 007) | Figma: aurora, serif "Round 4 begins" + big numeral ring, progress, 3 info rows, "Open my envelope". App illustration rendered as a box (X-1). | Ported in code (job 009); verify |
| 10 Secret Identity | Minor (job 007) | Mask art + secret card + 3 hint rows in Figma; app shows a grey Lottie card (X-1) and different hints. | Ported in code (job 009); verify |
| 11 Chris Child Allocation | Major | Figma: dossier paper card (CLASSIFIED FILE, CONFIDENTIAL stamp, subject, "they see you as", round ends). | Port |
| 12 Home Dashboard | Major | Figma: date eyebrow + "Good morning, Divya" + avatar, Hero countdown panel, "You are" + Rank tiles, child card with task usage + Assign/message. | Port + X-11 |
| 13 My Chris Child | Minor | Figma: child card with "They know you as" pill, "This round's tasks 2 of 3 used", sent task cards. | Port |
| 14 My Chris Mom/Dad | Minor | Figma: silhouette card + "Identity hidden", "What you know" KV card, task list rows. | Port |
| 15 Received Tasks | Minor | Figma: underline tabs (Received/Assigned/Ideas with counts), "From Frosted Raven · due…" + compact countdown, card footers with timer + reveal note, "Earlier rounds". | Port |
| 16 Assigned Tasks | Minor (tab defect fixed, job 007) | Showed Received (X-8). Figma: child header card with usage dots, sent cards, review banner, Browse ideas / New task footer. | X-8 fixed; port |
| 17 Create Task | Minor | Close. Figma header "New task · For Karthik · Round 4", character counter row, "Assign task" + "Browse recommendations". | Port details |
| 18 Task Details | Major | Figma: "Secret correspondence" paper card with wax seal, status chips, reveal note, progress card with timeline + compact countdown, Decline/Accept row + report link. | Port |
| 19 Submit | Minor | Figma: task summary card, evidence player card, re-record/remove, note field with counter, privacy hint. | Port |
| 20 Review | Minor | Figma: submitter header, evidence card with video preview, their note bubble, Approve + "Ask a question". | Port |
| 21 Library | Minor | Figma: search, category chips wrap, "Shuffle challenge" card, grouped sections. | Port |
| 22 Challenge Preview | Minor | Figma: paper card with KV rows, "Why it's in the library" chips, Use + Edit actions. App has stat tiles. | Port |
| 23 Inbox ("Letters") | Major | Figma: title "Letters", info hint, "Round 4 · active" paper conversation cards, "Archived" read-only cards. | Port |
| 24 Conversation | Minor | Figma: kindness banner, date separators, system rows, paper/green bubbles with delivery ticks, attachment + composer. | Port |
| 25 Archived Conversation | Minor | Figma: archived banner with Report, read-only footer. | Port |
| 26 Guess Who | Minor | Figma: case-file card with envelope art, guesses-left + countdown pills, radio player cards. | Port |
| 27 Guess Confirmation | Major | Figma: bottom sheet over Guess Who with fingerprint, chosen player card, 3 rule rows, Lock guess / Go back. App: full screen with X-1 box. | Port |
| 28 Guess Result | Defect (capture) → Major | Figma "Your guesses": sealed envelope card, "Result sealed until the reveal", earlier rounds. | Harness fixed; port |
| 29 Leaderboard | Minor | Figma: segmented Overall/Round/Badges, podium with tall blocks, "Your standing" card, all-players list. | Port |
| 30 Points History | Minor | Figma: total card with rank pill + verified/guesses tiles, rule note, per-round sections. | Port |
| 31 Achievements | Minor | Figma: summary card with laurel, large circular badge cards. | Port |
| 32 Round History | Major | Figma: advent-calendar grid of round doors + Final Door card + legend. App: list. | Port |
| 33 Round Details | Minor | Figma: archived alias card, child card, Chris Dad card, tasks list. | Port |
| 34 Reveal Countdown | Minor | Figma: aurora, serif title, Hero countdown panel, 4 info rows, Preview CTA. | Port |
| 35 Identity Reveal | Defect + Major | Struck-through name overlapped by the Lottie bar; Figma: glowing card (avatar, crossed alias, real name, tasks chip), round dots, guess result card. | Port |
| 36 Final Results | Minor | Figma: champion card with trophy, "Your final place" card, leaderboard list, share CTA. App: podium + X-1 box. | Port |
| 37 Admin Dashboard | Minor | Figma: running card (compact countdown, progress, Pause/End), stat tiles, aggregated task bars, link rows. | Port |
| 38 Participants | Minor | Figma: segmented Players/Requests/Invites, approval card, search, rows with ⋯ menu. | Port |
| 39 Group Settings | Minor | Figma: locked banner, Basics/Schedule KV cards, reveal-policy radio cards. App: settings rows + switches. | Port |
| 40 Round Management | Minor | Figma: current-round card with stat tiles, server-time hint, Pause/Resume/End row, compact list. | Port |
| 41 Moderation | Minor | Figma: underline tabs Open/Resolved/Guidelines, paper quote card, Remove/Dismiss, anonymous reminder link. | Port |
| 42 Profile | Major | Figma: "Secret identity passport" card with stamps, 3 stat tiles, link rows. | Port + X-11 |
| 43 Notifications | Minor | Figma: TODAY/EARLIER sections, card rows with icon tiles, footer privacy hint. | Port |
| 44 Settings | Minor | Figma: cards Notifications / Accessibility / Privacy with check-switches. | Port |
| States (38) | 6 Match/Minor, 26 Minor, 6 Defect/Major | Close: empty groups, empty leaderboard, pending approval, permission denied, server error, game paused (layout). Defects: loading-allocation, correct/tied duplicates, offline, no-assigned (X-8), guess states with X-1 boxes. Task states: Figma uses the paper task card + progress card, the app a timeline card. | Port with parent screens |

## How fidelity is verified

Each port is checked only from new emulator screenshots (screenshots job), never from source code. After each job the
comparison sheets are rebuilt and this table is updated with the job number.
