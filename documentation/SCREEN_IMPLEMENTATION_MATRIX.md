# Screen implementation matrix

Source of truth: Phase 1 Figma screen list. Status: **Implemented** = Dart screen exists and is routed;
**Screenshot** = captured on the Android emulator by `integration_test/screens_test.dart` (filled in once that run has happened).

| # | Figma screen | Route · Widget | File | Status | Screenshot |
|---|---|---|---|---|---|
| 01 | Splash Screen | `/ · SplashScreen` | features/onboarding/onboarding_screens.dart | Implemented | pending |
| 02 | Welcome Screen | `/welcome · WelcomeScreen` | features/onboarding/onboarding_screens.dart | Implemented | pending |
| 03 | Login Screen | `/login · LoginScreen` | features/onboarding/onboarding_screens.dart | Implemented | pending |
| 04 | Registration Screen | `/register · RegisterScreen` | features/onboarding/onboarding_screens.dart | Implemented | pending |
| 05 | My Groups | `/groups · MyGroupsScreen` | features/groups/group_screens.dart | Implemented | pending |
| 06 | Create Group | `/groups/create · CreateGroupScreen` | features/groups/group_screens.dart | Implemented | pending |
| 07 | Join Group | `/join · JoinGroupScreen` | features/groups/group_screens.dart | Implemented | pending |
| 08 | Waiting Lobby | `/g/:gid/lobby · LobbyScreen` | features/groups/group_screens.dart | Implemented | pending |
| 09 | New Round Transition | `/g/:gid/transition · RoundTransitionScreen` | features/allocation/allocation_screens.dart | Implemented | pending |
| 10 | Secret Identity Allocation | `/g/:gid/identity · SecretIdentityScreen` | features/allocation/allocation_screens.dart | Implemented | pending |
| 11 | Chris Child Allocation | `/g/:gid/allocation · ChildAllocationScreen` | features/allocation/allocation_screens.dart | Implemented | pending |
| 12 | Home Dashboard | `/g/:gid · HomeScreen` | features/dashboard/dashboard_screens.dart | Implemented | pending |
| 13 | My Chris Child | `/g/:gid/child · MyChildScreen` | features/dashboard/dashboard_screens.dart | Implemented | pending |
| 14 | My Chris Mom/Dad | `/g/:gid/chris · MyChrisScreen` | features/dashboard/dashboard_screens.dart | Implemented | pending |
| 15 | Received Tasks | `/g/:gid/tasks · TasksScreen (Received)` | features/tasks/task_screens.dart | Implemented | pending |
| 16 | Assigned Tasks | `/g/:gid/tasks?tab=assigned · TasksScreen (Assigned)` | features/tasks/task_screens.dart | Implemented | pending |
| 17 | Create Task | `/g/:gid/tasks/new · CreateTaskScreen` | features/tasks/task_screens.dart | Implemented | pending |
| 18 | Task Details | `/g/:gid/tasks/:tid · TaskDetailsScreen` | features/tasks/task_screens.dart | Implemented | pending |
| 19 | Task Completion Submission | `/g/:gid/tasks/:tid/submit · SubmitTaskScreen` | features/tasks/task_screens.dart | Implemented | pending |
| 20 | Task Review | `/g/:gid/tasks/:tid/review · ReviewTaskScreen` | features/tasks/task_screens.dart | Implemented | pending |
| 21 | Task Recommendation Library | `/g/:gid/tasks/ideas · IdeasScreen` | features/tasks/task_screens.dart | Implemented | pending |
| 22 | Challenge Preview | `/g/:gid/tasks/ideas/:rid · IdeaPreviewScreen` | features/tasks/task_screens.dart | Implemented | pending |
| 23 | Anonymous Inbox | `/g/:gid/chats · InboxScreen` | features/chat/chat_screens.dart | Implemented | pending |
| 24 | Active Anonymous Conversation | `/g/:gid/chats/:cid · ConversationScreen` | features/chat/chat_screens.dart | Implemented | pending |
| 25 | Archived Read-Only Conversation | `/g/:gid/chats/:cid · ConversationScreen (read-only)` | features/chat/chat_screens.dart | Implemented | pending |
| 26 | Guess Your Chris Mom/Dad | `/g/:gid/guess · GuessScreen` | features/guess/guess_screens.dart | Implemented | pending |
| 27 | Guess Confirmation | `/g/:gid/guess/confirm · GuessConfirmScreen` | features/guess/guess_screens.dart | Implemented | pending |
| 28 | Guess Result | `/g/:gid/guess/result · GuessResultScreen` | features/guess/guess_screens.dart | Implemented | pending |
| 29 | Leaderboard | `/g/:gid/leaderboard · LeaderboardScreen` | features/scores/score_screens.dart | Implemented | pending |
| 30 | Points History | `/g/:gid/leaderboard/points · PointsHistoryScreen` | features/scores/score_screens.dart | Implemented | pending |
| 31 | Achievements | `/g/:gid/leaderboard/achievements · AchievementsScreen` | features/scores/score_screens.dart | Implemented | pending |
| 32 | Round History | `/g/:gid/rounds · RoundHistoryScreen` | features/scores/score_screens.dart | Implemented | pending |
| 33 | Round Details | `/g/:gid/rounds/:rid · RoundDetailsScreen` | features/scores/score_screens.dart | Implemented | pending |
| 34 | Grand Reveal Countdown | `/g/:gid/reveal/countdown · RevealCountdownScreen` | features/reveal/reveal_screens.dart | Implemented | pending |
| 35 | Identity Reveal | `/g/:gid/reveal/identity · IdentityRevealScreen` | features/reveal/reveal_screens.dart | Implemented | pending |
| 36 | Final Results | `/g/:gid/reveal/results · FinalResultsScreen` | features/reveal/reveal_screens.dart | Implemented | pending |
| 37 | Admin Dashboard | `/g/:gid/admin · AdminDashboardScreen` | features/admin/admin_screens.dart | Implemented | pending |
| 38 | Participant Management | `/g/:gid/admin/participants · ParticipantsScreen` | features/admin/admin_screens.dart | Implemented | pending |
| 39 | Group Settings | `/g/:gid/admin/settings · GroupSettingsScreen` | features/admin/admin_screens.dart | Implemented | pending |
| 40 | Round Management | `/g/:gid/admin/rounds · RoundManagementScreen` | features/admin/admin_screens.dart | Implemented | pending |
| 41 | Moderation | `/g/:gid/admin/moderation · ModerationScreen` | features/admin/admin_screens.dart | Implemented | pending |
| 42 | Profile | `/profile, /g/:gid/me · ProfileScreen` | features/account/account_screens.dart | Implemented | pending |
| 43 | Notifications | `/notifications · NotificationsScreen` | features/account/account_screens.dart | Implemented | pending |
| 44 | Application Settings | `/settings · AppSettingsScreen` | features/account/account_screens.dart | Implemented | pending |

## Supporting states (38)

| State | Shown on | How it is reached | Status | Screenshot |
|---|---|---|---|---|
| Empty groups | 05-my-groups | no memberships | Implemented | pending |
| Invalid invitation | 07-join-group | preview_invitation → invalid_code | Implemented | pending |
| Pending approval | 07-join-group | join with approval on | Implemented | pending |
| Game not started | 12-home-dashboard | group scheduled | Implemented | pending |
| Waiting for participants | 08-waiting-lobby | lobby before start (<3 players warning) | Implemented | pending |
| Loading allocation | 09-new-round-transition | round view loading | Implemented | pending |
| No received task | 15-received-tasks | no tasks received | Implemented | pending |
| No assigned task | 16-assigned-tasks | no tasks sent | Implemented | pending |
| Task accepted | 18-task-details | after Accept | Implemented | pending |
| Task in progress | 18-task-details | status accepted | Implemented | pending |
| Task submitted | 18-task-details | status submitted | Implemented | pending |
| Task completed | 18-task-details | status approved | Implemented | pending |
| Task declined | 18-task-details | status declined | Implemented | pending |
| Task expired | 18-task-details | status expired | Implemented | pending |
| Task cancelled | 18-task-details | status cancelled | Implemented | pending |
| No recommendations found | 21-task-recommendation-library | search with no match | Implemented | pending |
| Report submitted | 18-task-details | report sheet → dialog | Implemented | pending |
| Empty chat | 24-active-anonymous-conversation | no messages | Implemented | pending |
| Archived chat (revealed round) | 25-archived-read-only-conversation | earlier-round chat / revealed game | Implemented | pending |
| Message sending | 24-active-anonymous-conversation | optimistic bubble | Implemented | pending |
| Message failed | 24-active-anonymous-conversation | send error → tap to retry | Implemented | pending |
| Guess available | 28-guess-result | attempts left, no guess | Implemented | pending |
| Guess locked | 28-guess-result | guess sealed | Implemented | pending |
| Guess pending result | 28-guess-result | guessed, not revealed | Implemented | pending |
| Correct guess | 28-guess-result | revealed + correct | Implemented | pending |
| Incorrect guess | 28-guess-result | revealed + wrong | Implemented | pending |
| Guess deadline expired | 28-guess-result | game no longer active | Implemented | pending |
| Identity already revealed | 28-guess-result | revealed, no guess | Implemented | pending |
| Empty leaderboard | 29-leaderboard | no points | Implemented | pending |
| Tied leaderboard ranks | 29-leaderboard | equal points share rank (=) | Implemented | pending |
| No achievements | 31-achievements | none unlocked | Implemented | pending |
| Game paused | 37-admin-dashboard | status paused | Implemented | pending |
| Game ended | 37-admin-dashboard | status ended/revealed | Implemented | pending |
| Destructive action confirmation | 40-round-management | End game / remove player dialogs | Implemented | pending |
| Offline | 12-home-dashboard | network error (+ cached view banner) | Implemented | pending |
| Reconnecting | 24-active-anonymous-conversation | realtime stream error banner | Implemented | pending |
| Server error | 12-home-dashboard | server error state | Implemented | pending |
| Permission denied | 37-admin-dashboard | non-organizer opens admin | Implemented | pending |

## Responsive layouts

- Compact 360, standard 390, large 430: single column, 16/20 dp gutters.
- Tablet ≥ 700 dp: navigation rail instead of bottom bar; Home, Leaderboard and Achievements switch to two/three columns; content max 1120 dp.
- Text scaling respected up to 1.6× (clamped); every interactive element ≥ 48 dp.