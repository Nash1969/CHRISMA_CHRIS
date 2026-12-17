import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/data/app_exception.dart';
import '../../core/data/models.dart';
import '../../core/providers.dart';
import '../../core/theme/app_breakpoints.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/basics.dart';
import '../../core/widgets/buttons.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/forms.dart';
import '../../core/widgets/game.dart';
import '../../core/widgets/people.dart';
import '../../core/widgets/scaffold.dart';
import '../../core/widgets/spec.dart' show InfoBanner;

RoundKey _cur(String gid) => (groupId: gid, roundId: null);

/// Organizer-only wrapper: shows State · Permission denied to anyone else.
class _OrganizerOnly extends ConsumerWidget {
  const _OrganizerOnly({required this.groupId, required this.title, required this.builder});
  final String groupId, title;
  final Widget Function(RoundView v) builder;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = ref.watch(roundViewProvider(_cur(groupId)));
    return CcScaffold(
      title: title,
      maxWidth: AppBreakpoints.maxContent,
      body: AsyncView(view, builder: (v) => v.group.isOrganizer
          ? builder(v)
          : CcErrorState(const AppException('not_organizer'), onRetry: () => context.pop())),
    );
  }
}

/// 37 Admin Dashboard (+ States · Game paused, Game ended, Permission denied).
class AdminDashboardScreen extends ConsumerWidget {
  const AdminDashboardScreen({super.key, required this.groupId});
  final String groupId;
  @override
  Widget build(BuildContext context, WidgetRef ref) => _OrganizerOnly(
        groupId: groupId,
        title: 'Admin',
        builder: (v) {
          final admin = ref.watch(adminProvider(groupId));
          final repo = ref.read(repositoryProvider);
          void refresh() {
            ref.invalidate(adminProvider(groupId));
            ref.invalidate(roundViewProvider(_cur(groupId)));
          }

          return AsyncView(admin, builder: (a) {
            final active = a.members.where((m) => m.status == 'active').length;
            final cur = a.rounds.where((r) => r.status == RoundStatus.active || r.status == RoundStatus.paused).firstOrNull;
            final s = v.group.status;
            return PageList(children: [
              const Gap(8),
              if (s == GroupStatus.paused) const CcBanner(BannerKind.paused, 'The game is paused. The clock is frozen for everyone.'),
              if (s == GroupStatus.ended || s == GroupStatus.revealed)
                CcBanner(BannerKind.info, s == GroupStatus.revealed ? 'The game is over and results are revealed.' : 'All rounds have ended. The Grand Reveal is ${Fmt.dayTime(v.group.revealAt)}.'),
              const Gap(12),
              Row(children: [
                Expanded(child: StatTile(label: 'Players', value: '$active', icon: 'users')),
                const Gap(10),
                Expanded(child: StatTile(label: 'Round', value: cur == null ? '–' : '${cur.roundNo}/${a.rounds.length}', icon: 'timer')),
                const Gap(10),
                Expanded(child: StatTile(label: 'Open reports', value: '${a.openReports}', icon: 'flag',
                    accent: a.openReports > 0 ? AppColors.statusError : AppColors.textAccent)),
              ]),
              if (cur != null) ...[
                const Gap(12),
                CcCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Round ${cur.roundNo} progress', style: AppTypography.titleM),
                  const Gap(10),
                  LinearProgressIndicator(value: cur.tasksSent == 0 ? 0 : cur.tasksApproved / cur.tasksSent, minHeight: 8, borderRadius: BorderRadius.circular(8)),
                  const Gap(8),
                  Text('${cur.tasksApproved} of ${cur.tasksSent} tasks completed · ${cur.guesses} players guessed',
                      style: AppTypography.bodyS.copyWith(color: AppColors.textSecondary)),
                ])),
              ],
              const SectionHeader('Manage'),
              CcCard(padding: EdgeInsets.zero, child: Column(children: [
                SettingRow(title: 'Participants', subtitle: '${a.joinRequests.length} waiting for approval', icon: 'users',
                    onTap: () => context.push('/g/$groupId/admin/participants')),
                SettingRow(title: 'Group settings', icon: 'settings', onTap: () => context.push('/g/$groupId/admin/settings')),
                SettingRow(title: 'Rounds', icon: 'calendar', onTap: () => context.push('/g/$groupId/admin/rounds')),
                SettingRow(title: 'Moderation', subtitle: a.openReports == 0 ? 'No open reports' : '${a.openReports} to review', icon: 'shield',
                    onTap: () => context.push('/g/$groupId/admin/moderation')),
              ])),
              const SectionHeader('Game controls'),
              if (s == GroupStatus.scheduled)
                CcButton('Start the game now', icon: 'play', onPressed: () async {
                  if (await confirmAction(context, title: 'Start now?', confirm: 'Start game', destructive: false, icon: 'play',
                      body: 'Pairings are drawn now. Players approved later start in the next round.')) {
                    if (context.mounted && await runAction(context, () => repo.startGame(groupId), success: 'Game started')) refresh();
                  }
                }),
              if (s == GroupStatus.active)
                CcButton('Pause game', icon: 'pause', variant: BtnVariant.secondary, onPressed: () async {
                  if (await confirmAction(context, title: 'Pause the game?', confirm: 'Pause', destructive: false, icon: 'pause',
                      body: 'Everyone’s clock freezes. Tasks, guesses and reviews are on hold until you resume. Deadlines move by the pause length.')) {
                    if (context.mounted && await runAction(context, () => repo.pauseGame(groupId), success: 'Game paused')) refresh();
                  }
                }),
              if (s == GroupStatus.paused)
                CcButton('Resume game', icon: 'play', onPressed: () async {
                  if (await runAction(context, () => repo.resumeGame(groupId), success: 'Game resumed')) refresh();
                }),
              if (s == GroupStatus.active || s == GroupStatus.paused) ...[
                const Gap(8),
                CcButton('End game and reveal now', icon: 'stop', variant: BtnVariant.destructive, onPressed: () async {
                  if (await confirmAction(context, title: 'End the game early?', confirm: 'End and reveal',
                      body: 'This closes every round now and starts the Grand Reveal for everyone. It cannot be undone.')) {
                    if (context.mounted && await runAction(context, () => repo.endGameEarly(groupId), success: 'The Grand Reveal has started')) refresh();
                  }
                }),
              ],
              const Gap(16),
              const CcBanner(BannerKind.info, 'As organizer you also play. Admin tools never show who is anyone’s secret Chris.'),
            ]);
          });
        },
      );
}

/// 38 Participant Management.
class ParticipantsScreen extends ConsumerWidget {
  const ParticipantsScreen({super.key, required this.groupId});
  final String groupId;
  @override
  Widget build(BuildContext context, WidgetRef ref) => _OrganizerOnly(
        groupId: groupId,
        title: 'Participants',
        builder: (v) {
          final admin = ref.watch(adminProvider(groupId));
          final repo = ref.read(repositoryProvider);
          return AsyncView(admin, builder: (a) {
            final running = v.group.status == GroupStatus.active || v.group.status == GroupStatus.paused;
            final late = running && a.rounds.any((r) => r.status == RoundStatus.scheduled);
            final canInvite = late || v.group.status == GroupStatus.scheduled;
            final invite = a.invitations.where((i) => !i.revoked &&
                (i.maxUses == null || i.uses < i.maxUses!) &&
                (i.expiresAt == null || i.expiresAt!.isAfter(v.serverTime))).firstOrNull;
            return PageList(children: [
              if (running)
                InfoBanner('userCheck', late
                    ? 'Players you approve now join next round with zero points. Current pairings stay the same.'
                    : 'Joining is closed for the final round.'),
              if (canInvite && invite == null)
                CcButton('Create invitation code', icon: 'userPlus', onPressed: () async {
                  await runAction(context, () async { await repo.createInvitation(groupId); });
                  ref.invalidate(adminProvider(groupId));
                }),
              if (canInvite && invite != null)
                CcCard(child: Row(children: [
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Invitation code · used ${invite.uses}×', style: AppTypography.bodyS.copyWith(color: AppColors.textSecondary)),
                    Text(invite.code, style: AppTypography.score.copyWith(color: AppColors.textAccent)),
                  ])),
                  CcIconButton('copy', tooltip: 'Copy code', onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: invite.code));
                    if (context.mounted) showSnack(context, 'Code copied');
                  }),
                  CcIconButton('reset', tooltip: 'Replace code', onPressed: () async {
                    if (await confirmAction(context, title: 'Replace the code?', confirm: 'Replace',
                        body: 'The old code stops working. Anyone who hasn’t joined yet will need the new one.')) {
                      if (!context.mounted) return;
                      await runAction(context, () async {
                        await repo.revokeInvitation(invite.id);
                        await repo.createInvitation(groupId);
                      }, success: 'New code created');
                      ref.invalidate(adminProvider(groupId));
                    }
                  }),
                ])),
              if (a.joinRequests.isNotEmpty) ...[
                SectionHeader('Waiting for approval', eyebrow: '${a.joinRequests.length} requests'),
                for (final j in a.joinRequests)
                  PersonTile(
                    person: j.person,
                    subtitle: 'Asked ${Fmt.ago(j.createdAt)}',
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      CcIconButton('close', tooltip: 'Decline ${j.person.displayName}', color: AppColors.statusError, onPressed: () async {
                        if (await runAction(context, () => repo.decideJoinRequest(j.id, approve: false))) ref.invalidate(adminProvider(groupId));
                      }),
                      CcIconButton('check', tooltip: 'Approve ${j.person.displayName}', color: AppColors.statusSuccess, onPressed: () async {
                        if (await runAction(context, () => repo.decideJoinRequest(j.id, approve: true), success: late ? '${j.person.firstName} joins next round' : '${j.person.firstName} approved')) {
                          ref.invalidate(adminProvider(groupId));
                        }
                      }),
                    ]),
                  ),
              ],
              SectionHeader('Players', eyebrow: '${a.members.where((m) => m.status == 'active').length} active'),
              for (final m in a.members)
                PersonTile(
                  person: m.person,
                  isMe: m.person.id == ref.read(repositoryProvider).currentUserId,
                  subtitle: m.role == 'organizer' ? 'Organizer' : (m.status == 'active' ? 'Joined ${Fmt.day(m.joinedAt)}' : (m.status == 'removed' ? 'Removed' : 'Left')),
                  trailing: m.role == 'organizer' || m.status != 'active' || v.group.status == GroupStatus.revealed
                      ? null
                      : CcIconButton('userX', tooltip: 'Remove ${m.person.displayName}', color: AppColors.statusError, onPressed: () async {
                          final ok = await confirmAction(context, title: 'Remove ${m.person.firstName}?', confirm: 'Remove',
                              body: v.group.status == GroupStatus.scheduled
                                  ? 'They leave the group and can’t rejoin with the code.'
                                  : 'Their pairings in the remaining rounds are cancelled: their child has no Chris for those rounds. This cannot be undone.');
                          if (ok && context.mounted && await runAction(context, () => repo.removeMember(groupId, m.person.id), success: '${m.person.firstName} removed')) {
                            ref.invalidate(adminProvider(groupId));
                          }
                        }),
                ),
            ]);
          });
        },
      );
}

/// 39 Group Settings (locked once the game starts).
class GroupSettingsScreen extends ConsumerStatefulWidget {
  const GroupSettingsScreen({super.key, required this.groupId});
  final String groupId;
  @override
  ConsumerState<GroupSettingsScreen> createState() => _GroupSettingsScreenState();
}

class _GroupSettingsScreenState extends ConsumerState<GroupSettingsScreen> {
  GroupSettings? _s;
  final _name = TextEditingController();
  bool _busy = false;

  Future<void> _delete(GroupInfo group) async {
    if (_busy || !group.isOrganizer) return;
    final repo = ref.read(repositoryProvider);
    setState(() => _busy = true);
    final deleted = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _DeleteGroupDialog(group.name, () => repo.deleteGroup(group.id)),
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (deleted != true) return;
    ref.invalidate(groupsProvider);
    ref.invalidate(notificationsProvider);
    ref.invalidate(lastGroupProvider);
    showSnack(context, 'Group deleted');
    context.go('/groups');
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _OrganizerOnly(
        groupId: widget.groupId,
        title: 'Group settings',
        builder: (v) {
          _s ??= v.settings;
          if (_name.text.isEmpty) _name.text = v.group.name;
          final locked = v.group.status != GroupStatus.scheduled && v.group.status != GroupStatus.draft;
          final s = _s!;
          void set(GroupSettings n) => setState(() => _s = n);
          return PageList(children: [
            if (locked) const CcBanner(BannerKind.info, 'Rules are locked because the game has started. This keeps the game fair for everyone.'),
            const Gap(12),
            CcTextField(label: 'Group name', controller: _name, enabled: !locked, maxLength: 60),
            CcCard(padding: EdgeInsets.zero, child: Column(children: [
              SettingRow(title: 'Rounds', trailingText: '${s.roundCount}', icon: 'calendar'),
              SettingRow(title: 'Hours per round', trailingText: '${s.roundHours}h', icon: 'timer'),
              SettingRow(title: 'Task limit per round', trailingText: s.taskLimit == null ? 'None' : '${s.taskLimit}', icon: 'tasks'),
              SettingRow(title: 'Points per task', trailingText: '${s.pointsTask}', icon: 'star'),
              SettingRow(title: 'Points per correct guess', trailingText: '${s.pointsGuess}', icon: 'fingerprint'),
              SettingRow(title: 'Guesses per round', trailingText: '${s.guessAttempts}', icon: 'target'),
              SettingRow(title: 'Approve join requests', icon: 'userCheck', value: s.requiresApproval,
                  onChanged: locked ? null : (x) => set(s.copyWith(requiresApproval: x))),
              SettingRow(title: 'Allow reveal tasks', icon: 'unlock', value: s.revealPolicy == 'task_optional',
                  onChanged: locked ? null : (x) => set(s.copyWith(revealPolicy: x ? 'task_optional' : 'grand_only'))),
              SettingRow(title: 'Guessing', icon: 'fingerprint', value: s.guessingEnabled, onChanged: locked ? null : (x) => set(s.copyWith(guessingEnabled: x))),
              SettingRow(title: 'Live leaderboard', icon: 'ranks', value: s.leaderboardEnabled, onChanged: locked ? null : (x) => set(s.copyWith(leaderboardEnabled: x))),
              SettingRow(title: 'Achievements', icon: 'award', value: s.achievementsEnabled, onChanged: locked ? null : (x) => set(s.copyWith(achievementsEnabled: x))),
              SettingRow(title: 'Review submissions after a round ends', icon: 'eye', value: s.reviewAfterDeadline,
                  onChanged: locked ? null : (x) => set(s.copyWith(reviewAfterDeadline: x))),
              SettingRow(title: 'Show everyone’s pairings at the end', icon: 'users', value: s.finalHistoryVisibility == 'group',
                  onChanged: locked ? null : (x) => set(s.copyWith(finalHistoryVisibility: x ? 'group' : 'involved'))),
            ])),
            const Gap(16),
            if (!locked)
              CcButton('Save changes', loading: _busy, onPressed: () async {
                setState(() => _busy = true);
                final ok = await runAction(context, () => ref.read(repositoryProvider).updateGroup(widget.groupId, name: _name.text.trim(), settings: _s),
                    success: 'Settings saved');
                if (mounted) setState(() => _busy = false);
                if (ok) ref.invalidate(roundViewProvider(_cur(widget.groupId)));
              }),
              if (v.group.isOrganizer) ...[
                const Gap(24),
                const SectionHeader('Danger Zone'),
                CcButton('Delete Group', variant: BtnVariant.destructive, icon: 'trash',
                    onPressed: _busy ? null : () => _delete(v.group)),
              ],
          ]);
        },
      );
}

/// 40 Round Management (+ State · Destructive action confirmation).
class RoundManagementScreen extends ConsumerWidget {
  const RoundManagementScreen({super.key, required this.groupId});
  final String groupId;
  @override
  Widget build(BuildContext context, WidgetRef ref) => _OrganizerOnly(
        groupId: groupId,
        title: 'Rounds',
        builder: (v) {
          final admin = ref.watch(adminProvider(groupId));
          return AsyncView(admin, builder: (a) => PageList(children: [
            if (a.rounds.isEmpty) const CcEmptyState(compact: true, illustration: 'clock', title: 'Rounds appear at the start',
                body: 'Rounds are created when the game starts, capped at players − 1.'),
            for (final r in a.rounds) ...[
              CcCard(
                tone: r.status == RoundStatus.active ? CardTone.elevated : CardTone.normal,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Text('Round ${r.roundNo}', style: AppTypography.titleM),
                    const Spacer(),
                    StatusChip(
                      switch (r.status) { RoundStatus.active => 'Current', RoundStatus.paused => 'Paused', RoundStatus.closed => 'Closed', RoundStatus.scheduled => 'Upcoming' },
                      color: switch (r.status) {
                        RoundStatus.active => AppColors.statusSuccess,
                        RoundStatus.paused => AppColors.statusWarning,
                        RoundStatus.closed => AppColors.textMuted,
                        RoundStatus.scheduled => AppColors.statusInfo,
                      },
                    ),
                  ]),
                  const Gap(4),
                  Text('${Fmt.dayTime(r.startsAt)} → ${Fmt.dayTime(r.endsAt)}', style: AppTypography.bodyS.copyWith(color: AppColors.textSecondary)),
                  if (r.status != RoundStatus.scheduled) ...[
                    const Gap(8),
                    Text('${r.tasksSent} tasks sent · ${r.tasksApproved} completed · ${r.guesses} guessed', style: AppTypography.caption),
                  ],
                ]),
              ),
              const Gap(10),
            ],
            const CcBanner(BannerKind.info, 'Round times follow the schedule automatically. Pausing shifts every future deadline. '
                'Ending the game early (Admin) closes all rounds at once.'),
          ]));
        },
      );
}

/// 41 Moderation.
class ModerationScreen extends ConsumerWidget {
  const ModerationScreen({super.key, required this.groupId});
  final String groupId;
  @override
  Widget build(BuildContext context, WidgetRef ref) => _OrganizerOnly(
        groupId: groupId,
        title: 'Moderation',
        builder: (v) {
          final reports = ref.watch(reportsProvider(groupId));
          return AsyncView(reports, builder: (list) {
            if (list.isEmpty) {
              return const CcEmptyState(illustration: 'holly', title: 'All calm', body: 'No reports. Everyone is playing kindly.');
            }
            return PageList(children: [
              const CcBanner(BannerKind.info, 'You see what was reported, never who wrote anonymous content. “Warn author” is delivered privately by the server.'),
              for (final r in list) ...[
                const Gap(12),
                CcCard(
                  tone: r.status == 'open' ? CardTone.elevated : CardTone.normal,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      StatusChip(r.reason, color: AppColors.statusError, icon: 'flag'),
                      const Gap(8),
                      Text(r.targetType, style: AppTypography.caption.copyWith(color: AppColors.textMuted)),
                      const Spacer(),
                      StatusChip(r.status == 'open' ? 'Open' : (r.action ?? r.status), color: r.status == 'open' ? AppColors.statusWarning : AppColors.textMuted),
                    ]),
                    const Gap(10),
                    if (r.content != null)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(color: AppColors.backgroundDefault, borderRadius: BorderRadius.circular(10)),
                        child: Text('“${r.content}”', style: AppTypography.bodyM),
                      ),
                    if (r.details != null) ...[const Gap(8), Text(r.details!, style: AppTypography.bodyS.copyWith(color: AppColors.textSecondary))],
                    const Gap(6),
                    Text('Reported by ${r.reporter} · ${Fmt.ago(r.createdAt)}', style: AppTypography.caption.copyWith(color: AppColors.textMuted)),
                    if (r.status == 'open') ...[
                      const Gap(12),
                      Wrap(spacing: 8, runSpacing: 8, children: [
                        for (final (a, l, variant) in [
                          ('hide_content', 'Hide content', BtnVariant.destructive),
                          ('warn_author', 'Warn author', BtnVariant.secondary),
                          ('dismiss', 'Dismiss', BtnVariant.ghost),
                        ])
                          CcButton(l, size: BtnSize.small, expand: false, variant: variant, onPressed: () async {
                            if (await runAction(context, () => ref.read(repositoryProvider).moderate(r.id, a), success: 'Done')) {
                              ref.invalidate(reportsProvider(groupId));
                            }
                          }),
                      ]),
                    ],
                  ]),
                ),
              ],
            ]);
          });
        },
      );
}

class _DeleteGroupDialog extends StatefulWidget {
  const _DeleteGroupDialog(this.name, this.remove);
  final String name;
  final Future<void> Function() remove;
  @override
  State<_DeleteGroupDialog> createState() => _DeleteGroupDialogState();
}

class _DeleteGroupDialogState extends State<_DeleteGroupDialog> {
  bool _confirmed = false;
  bool _saving = false;
  String? _error;

  Future<void> _submit() async {
    if (!_confirmed || _saving) return;
    setState(() { _saving = true; _error = null; });
    try {
      await widget.remove();
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e is AppException && !e.isNetwork ? e.message : 'Deletion could not be confirmed. Reconnect and retry.';
      });
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: AlertDialog(
      scrollable: true,
      title: const Text('Delete group permanently?'),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(widget.name, style: AppTypography.h3),
        const Gap(12),
        const Text('Everyone will lose access. This permanently deletes group membership, invitations, rounds, tasks, evidence, chats, guesses, scores and achievements. Player accounts and other groups stay intact. This cannot be undone.'),
        const Gap(16),
        CcTextField(label: 'Type DELETE to confirm', enabled: !_saving,
            onChanged: (value) => setState(() => _confirmed = value == 'DELETE')),
        if (_error != null) Text(_error!, style: AppTypography.bodyS.copyWith(color: AppColors.statusError)),
        const Gap(12),
        CcButton('Delete Group', variant: BtnVariant.destructive, loading: _saving,
            onPressed: _confirmed && !_saving ? _submit : null),
        CcButton('Cancel', variant: BtnVariant.ghost, onPressed: _saving ? null : () => Navigator.pop(context, false)),
      ]),
    ),
  );
}
