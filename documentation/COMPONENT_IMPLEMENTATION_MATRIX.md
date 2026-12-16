# Component implementation matrix

Phase 1 Figma component sets → Flutter widgets. Tokens come only from the generated `app_*.dart` files.

| Figma component | Flutter implementation | File (lib/core or lib/features) |
|---|---|---|
| `button` | CcButton (primary/secondary/ghost/destructive/paper × large/medium/small, loading, disabled) | widgets/buttons.dart |
| `iconButton` | CcIconButton (48dp target, tooltip, badge) | widgets/buttons.dart |
| `input` | CcTextField | widgets/forms.dart |
| `textArea` | CcTextField(maxLines>1, counter) | widgets/forms.dart |
| `checkbox` | CheckboxListTile (themed) | onboarding_screens.dart |
| `radio` | RadioListTile in reportSheet | tasks/task_screens.dart |
| `switch` | SettingRow(value:) | widgets/forms.dart |
| `segmented` | Segmented<T> | widgets/forms.dart |
| `chip` | CcChip | widgets/forms.dart |
| `datePicker` | showDatePicker (themed) | groups/group_screens.dart |
| `timePicker` | showTimePicker (themed) | groups/group_screens.dart |
| `radioCard` | PersonTile(selected:) on Guess Who | widgets/people.dart |
| `statusBar` | system status bar (SystemUiOverlayStyle) | theme/app_theme.dart |
| `navItem` | _NavIcon (active pill + badge) | shell/group_shell.dart |
| `bottomNav` | GroupShell bottom bar | shell/group_shell.dart |
| `rail` | GroupShell NavigationRail (≥700dp) | shell/group_shell.dart |
| `sidebar` | NavigationRail (desktop scope deferred) | shell/group_shell.dart |
| `backButton` | CcIconButton("back") in CcScaffold | widgets/scaffold.dart |
| `appBar` | CcScaffold header row | widgets/scaffold.dart |
| `tabs` | Segmented on Tasks | tasks/task_screens.dart |
| `breadcrumbs` | not used on Android (desktop-only in design) | – |
| `statusChip` | StatusChip.task / .group | widgets/game.dart |
| `secretCard` | SecretNameCard | widgets/game.dart |
| `childCard` | _ChildCard (Home) | dashboard/dashboard_screens.dart |
| `parentCard` | _ChrisCard (Home) | dashboard/dashboard_screens.dart |
| `envelope` | Illustration envelopeSealed/Open + envelope-open Lottie | widgets/basics.dart |
| `countdown` | Countdown (server-time skew aware) | widgets/game.dart |
| `roundProgress` | LinearProgressIndicator in Admin; hero card on Home | admin/admin_screens.dart |
| `roundTile` | Round history card | scores/score_screens.dart |
| `taskCard` | TaskCard (paper) | widgets/game.dart |
| `recoCard` | _IdeaTile | tasks/task_screens.dart |
| `evidenceCard` | _SubmissionView / _EvidenceTile | tasks/task_screens.dart |
| `candidate` | PersonTile (guess candidates) | widgets/people.dart |
| `guessCard` | _Result + Stamp | guess/guess_screens.dart |
| `revealCard` | IdentityRevealScreen card | reveal/reveal_screens.dart |
| `convItem` | ConversationTile | widgets/chat.dart |
| `bubble` | MessageBubble (mine/theirs/anonymous, sending/failed) | widgets/chat.dart |
| `systemMsg` | MessageBubble(senderRole: system) | widgets/chat.dart |
| `composer` | Composer (read-only reason) | widgets/chat.dart |
| `archivedBanner` | CcBanner(info) in ConversationScreen | chat/chat_screens.dart |
| `timestamp` | Fmt.time / Fmt.ago in bubbles and lists | utils/format.dart |
| `rankChange` | not shown in v1 (no rank-delta data) | – |
| `lbRow` | LeaderboardTile (= for ties) | widgets/game.dart |
| `podium` | Podium | widgets/game.dart |
| `scoreCard` | StatTile | widgets/game.dart |
| `pointsItem` | PointsHistoryScreen row | scores/score_screens.dart |
| `badge` | AchievementTile | widgets/game.dart |
| `toast` | showSnack | widgets/feedback.dart |
| `snackbar` | showSnack with action | widgets/feedback.dart |
| `dialog` | AlertDialog (themed) | theme/app_theme.dart |
| `confirmModal` | confirmAction | widgets/feedback.dart |
| `sheet` | showModalBottomSheet (decline, report, edit name) | theme/app_theme.dart |
| `loading` | AppLottie("loading") / CircularProgressIndicator | widgets/basics.dart |
| `skeleton` | SkeletonList | widgets/feedback.dart |
| `empty` | CcEmptyState | widgets/feedback.dart |
| `error` | CcErrorState | widgets/feedback.dart |
| `offline` | CcBanner(offline) in CcScaffold | widgets/scaffold.dart |
| `notification` | NotificationsScreen row + push snackbar | account/account_screens.dart |

56 of 58 components implemented; 2 intentionally not used on Android (breadcrumbs: desktop pattern; rankChange: needs rank history the backend does not keep in v1).