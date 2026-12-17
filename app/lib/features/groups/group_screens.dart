import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/data/app_exception.dart';
import '../../core/data/models.dart';
import '../../core/invite/invite_qr.dart';
import '../../core/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/basics.dart';
import '../../core/widgets/buttons.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/forms.dart';
import '../../core/widgets/game.dart';
import '../../core/widgets/people.dart';
import '../../core/widgets/scaffold.dart';
import '../../core/widgets/spec.dart';

/// Where a group card should take you, by game state.
String groupEntryRoute(GroupSummary g) => switch (g.status) {
      GroupStatus.draft || GroupStatus.scheduled => '/g/${g.id}/lobby',
      GroupStatus.revealed => '/g/${g.id}/reveal/results',
      _ => '/g/${g.id}',
    };

/// 05 My Groups (+ State · Empty groups).
class MyGroupsScreen extends ConsumerWidget {
  const MyGroupsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final groups = ref.watch(groupsProvider);
    final unread = ref.watch(unreadNotificationsProvider);
    return CcScaffold(
      title: 'My Groups',
      showBack: false,
      actions: [
        CcIconButton('bell', tooltip: 'Notifications', badge: unread, onPressed: () => context.push('/notifications')),
        CcIconButton('profile', tooltip: 'Profile', onPressed: () => context.push('/profile')),
        CcIconButton('settings', tooltip: 'Settings', onPressed: () => context.push('/settings')),
      ],
      body: AsyncView(
        groups,
        onRetry: () => ref.invalidate(groupsProvider),
        builder: (list) => list.isEmpty
            ? CcEmptyState(
                illustration: 'envelopeSealed',
                title: 'No groups yet',
                body: 'Join your class with the code your organizer shared, or start a new game for your friends.',
                action: 'Join with a code',
                onAction: () => context.push('/join'),
                secondary: 'Create a group',
                onSecondary: () => context.push('/groups/create'),
              )
            : PageList(
                onRefresh: () async => ref.invalidate(groupsProvider),
                children: [
                  for (final g in list) ...[
                    FadeIn(child: _GroupCard(g, onTap: () {
                      ref.read(lastGroupProvider.notifier).set(g.id);
                      context.push(groupEntryRoute(g));
                    })),
                    const Gap(12),
                  ],
                  const Gap(8),
                  Row(children: [
                    Expanded(child: CcButton('Join', icon: 'userPlus', variant: BtnVariant.secondary, onPressed: () => context.push('/join'))),
                    const Gap(12),
                    Expanded(child: CcButton('Create', icon: 'plus', onPressed: () => context.push('/groups/create'))),
                  ]),
                ],
              ),
      ),
    );
  }
}

class _GroupCard extends StatelessWidget {
  const _GroupCard(this.g, {required this.onTap});
  final GroupSummary g;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => CcCard(
        tone: g.status == GroupStatus.active ? CardTone.elevated : CardTone.normal,
        onTap: onTap,
        semanticLabel: '${g.name}, ${StatusChip.group(g.status).label}${g.isOrganizer ? ', you organize this group' : ''}',
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
            width: double.infinity,
            child: Wrap(alignment: WrapAlignment.spaceBetween, spacing: 8, runSpacing: 6, children: [
              StatusChip.group(g.status),
              if (g.isOrganizer) const StatusChip('Organizer', color: AppColors.accentGold, icon: 'crown'),
            ]),
          ),
          const Gap(12),
          Text(g.name, style: AppTypography.h2),
          const Gap(6),
          Row(children: [
            const AppIcon('calendar', size: 14, color: AppColors.textMuted),
            const Gap(6),
            Expanded(
              child: Text(
                g.status == GroupStatus.scheduled ? 'Starts ${Fmt.dayTime(g.startsAt)}' : 'Grand Reveal ${Fmt.dayTime(g.revealAt)}',
                style: AppTypography.bodyS.copyWith(color: AppColors.textSecondary),
              ),
            ),
            const AppIcon('next', size: 18, color: AppColors.textMuted),
          ]),
        ]),
      );
}

/// 06 Create Group: details → schedule → rules → review.
class CreateGroupScreen extends ConsumerStatefulWidget {
  const CreateGroupScreen({super.key});
  @override
  ConsumerState<CreateGroupScreen> createState() => _CreateGroupScreenState();
}

class _CreateGroupScreenState extends ConsumerState<CreateGroupScreen> {
  int _step = 0;
  final _name = TextEditingController();
  final _desc = TextEditingController();
  late DateTime _start = DateTime.now().add(const Duration(days: 1)).copyWith(hour: 18, minute: 0, second: 0, millisecond: 0, microsecond: 0);
  GroupSettings _s = GroupSettings.defaults;
  int _revealGapHours = 7;
  bool _busy = false;
  String? _error;

  DateTime get _end => _start.add(Duration(hours: _s.roundCount * _s.roundHours));
  DateTime get _reveal => _end.add(Duration(hours: _revealGapHours));

  @override
  void dispose() {
    _name.dispose();
    _desc.dispose();
    super.dispose();
  }

  Future<void> _pickStart() async {
    final d = await showDatePicker(context: context, initialDate: _start, firstDate: DateTime.now(), lastDate: DateTime.now().add(const Duration(days: 365)));
    if (d == null || !mounted) return;
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(_start));
    if (t == null) return;
    setState(() => _start = DateTime(d.year, d.month, d.day, t.hour, t.minute));
  }

  Future<void> _create() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final r = await ref.read(repositoryProvider).createGroup(name: _name.text.trim(), description: _desc.text.trim(),
          startsAt: _start, revealAt: _reveal, settings: _s);
      ref.invalidate(groupsProvider);
      if (mounted) context.pushReplacement('/g/${r.groupId}/lobby?created=${r.inviteCode}');
    } on AppException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _stepper(String label, int value, int min, int max, ValueChanged<int> on, {String unit = ''}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(children: [
          Expanded(child: Text(label, style: AppTypography.titleS)),
          CcIconButton('minus', tooltip: 'Decrease $label', onPressed: value > min ? () => on(value - 1) : null, filled: true),
          SizedBox(width: 64, child: Text('$value$unit', textAlign: TextAlign.center, style: AppTypography.ranking)),
          CcIconButton('plus', tooltip: 'Increase $label', onPressed: value < max ? () => on(value + 1) : null, filled: true),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final steps = ['Details', 'Schedule', 'Rules', 'Review'];
    final canNext = switch (_step) { 0 => _name.text.trim().length >= 3, _ => true };
    final body = switch (_step) {
      0 => [
          CcTextField(label: 'Group name', controller: _name, hint: 'e.g. CSE Final Year Winter Mystery', maxLength: 60,
              capitalization: TextCapitalization.words, onChanged: (_) => setState(() {})),
          const Gap(12),
          CcTextField(label: 'Description (optional)', controller: _desc, maxLines: 3, maxLength: 280,
              hint: 'Section B · secret challenges before the holidays'),
        ],
      1 => [
          CcCard(
            onTap: _pickStart,
            semanticLabel: 'Start time ${Fmt.dayTime(_start)}. Tap to change.',
            child: Row(children: [
              const AppIcon('calendar', color: AppColors.accentGold),
              const Gap(12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('First round starts', style: AppTypography.bodyS.copyWith(color: AppColors.textSecondary)),
                Text(Fmt.dayTime(_start), style: AppTypography.titleM),
              ])),
              const AppIcon('edit', size: 18, color: AppColors.textMuted),
            ]),
          ),
          const Gap(12),
          _stepper('Rounds', _s.roundCount, 1, 49, (v) => setState(() => _s = _s.copyWith(roundCount: v))),
          _stepper('Hours per round', _s.roundHours, 1, 168, (v) => setState(() => _s = _s.copyWith(roundHours: v)), unit: 'h'),
          _stepper('Reveal after last round', _revealGapHours, 0, 72, (v) => setState(() => _revealGapHours = v), unit: 'h'),
          const Gap(8),
          CcBanner(BannerKind.info, 'Last round ends ${Fmt.dayTime(_end)} · Grand Reveal ${Fmt.dayTime(_reveal)}. '
              'Rounds are capped at players − 1 when the game starts.'),
        ],
      2 => [
          _stepper('Points per completed task', _s.pointsTask, 0, 100, (v) => setState(() => _s = _s.copyWith(pointsTask: v))),
          _stepper('Points per correct guess', _s.pointsGuess, 0, 100, (v) => setState(() => _s = _s.copyWith(pointsGuess: v))),
          _stepper('Guesses per round', _s.guessAttempts, 1, 3, (v) => setState(() => _s = _s.copyWith(guessAttempts: v))),
          _stepper('Task limit per round', _s.taskLimit ?? 0, 0, 20,
              (v) => setState(() => _s = v == 0 ? _s.copyWith(clearTaskLimit: true) : _s.copyWith(taskLimit: v))),
          Text(_s.taskLimit == null ? 'No task limit' : 'Each Chris can send up to ${_s.taskLimit} tasks per round',
              style: AppTypography.caption.copyWith(color: AppColors.textMuted)),
          const Gap(12),
          CcCard(
            padding: EdgeInsets.zero,
            child: Column(children: [
              SettingRow(title: 'Approve join requests', subtitle: 'You approve each person before they join', icon: 'userCheck',
                  value: _s.requiresApproval, onChanged: (v) => setState(() => _s = _s.copyWith(requiresApproval: v))),
              SettingRow(title: 'Allow reveal tasks', subtitle: 'A Chris may reveal themselves early with a special task', icon: 'unlock',
                  value: _s.revealPolicy == 'task_optional',
                  onChanged: (v) => setState(() => _s = _s.copyWith(revealPolicy: v ? 'task_optional' : 'grand_only'))),
              SettingRow(title: 'Guessing', subtitle: 'Players guess who their Chris is', icon: 'fingerprint',
                  value: _s.guessingEnabled, onChanged: (v) => setState(() => _s = _s.copyWith(guessingEnabled: v))),
              SettingRow(title: 'Live leaderboard', subtitle: 'Show points during the game', icon: 'ranks',
                  value: _s.leaderboardEnabled, onChanged: (v) => setState(() => _s = _s.copyWith(leaderboardEnabled: v))),
              SettingRow(title: 'Achievements', subtitle: 'Award badges at the Grand Reveal', icon: 'award',
                  value: _s.achievementsEnabled, onChanged: (v) => setState(() => _s = _s.copyWith(achievementsEnabled: v))),
              SettingRow(title: 'Show everyone’s pairings at the end', subtitle: 'Off: players only see pairings they were part of',
                  icon: 'eye', value: _s.finalHistoryVisibility == 'group',
                  onChanged: (v) => setState(() => _s = _s.copyWith(finalHistoryVisibility: v ? 'group' : 'involved'))),
            ]),
          ),
        ],
      _ => [
          CcCard(
            tone: CardTone.elevated,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_name.text.trim(), style: AppTypography.h2),
              if (_desc.text.trim().isNotEmpty) Text(_desc.text.trim(), style: AppTypography.bodyM.copyWith(color: AppColors.textSecondary)),
              const Gap(12),
              _ReviewLine('Starts', Fmt.dayTime(_start)),
              _ReviewLine('Rounds', '${_s.roundCount} × ${_s.roundHours}h'),
              _ReviewLine('Grand Reveal', Fmt.dayTime(_reveal)),
              _ReviewLine('Points', '${_s.pointsTask} per task · ${_s.pointsGuess} per correct guess'),
              _ReviewLine('Join', _s.requiresApproval ? 'Organizer approval' : 'Anyone with the code'),
            ]),
          ),
          const Gap(12),
          const CcBanner(BannerKind.info, 'Rules lock when the game starts. You also play, and you will not see anyone’s secret pairing.'),
          if (_error != null) ...[const Gap(12), CcBanner(BannerKind.error, _error!)],
        ],
    };
    return CcScaffold(
      title: 'Create Group',
      bottom: BottomDock(children: [
        Row(children: [
          if (_step > 0) ...[
            Expanded(child: CcButton('Back', variant: BtnVariant.secondary, onPressed: () => setState(() => _step--))),
            const Gap(12),
          ],
          Expanded(
            flex: 2,
            child: _step < 3
                ? CcButton('Continue', onPressed: canNext ? () => setState(() => _step++) : null)
                : CcButton('Create group', icon: 'sparkles', loading: _busy, onPressed: _create),
          ),
        ]),
      ]),
      body: ListView(children: [
        const Gap(8),
        StepHeader(steps: steps, current: _step),
        const Gap(AppSpacing.s20),
        ...body,
        const Gap(24),
      ]),
    );
  }
}

class _ReviewLine extends StatelessWidget {
  const _ReviewLine(this.k, this.v);
  final String k, v;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 110, child: Text(k, style: AppTypography.bodyS.copyWith(color: AppColors.textMuted))),
          Expanded(child: Text(v, style: AppTypography.bodyM)),
        ]),
      );
}

/// 07 Join Group (+ States · Invalid invitation, Pending approval).
class JoinGroupScreen extends ConsumerStatefulWidget {
  const JoinGroupScreen({super.key, this.code});
  final String? code;
  @override
  ConsumerState<JoinGroupScreen> createState() => _JoinGroupScreenState();
}

class _JoinGroupScreenState extends ConsumerState<JoinGroupScreen> {
  InvitationPreview? _preview;
  String? _code, _error, _scanned;
  bool _busy = false, _pending = false;

  @override
  void initState() {
    super.initState();
    if (widget.code != null) WidgetsBinding.instance.addPostFrameCallback((_) => _lookup(widget.code!));
  }

  Future<void> _lookup(String code) async {
    setState(() {
      _busy = true;
      _error = null;
      _code = code;
    });
    try {
      final p = await ref.read(repositoryProvider).previewInvitation(code);
      setState(() => _preview = p);
    } on AppException catch (e) {
      setState(() {
        _preview = null;
        _error = e.message;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _join() async {
    setState(() => _busy = true);
    try {
      final r = await ref.read(repositoryProvider).joinGroup(_code!);
      ref.invalidate(groupsProvider);
      if (!mounted) return;
      if (r.status == 'reserved') {
        showSnack(context, 'Already approved. Your group appears when the next round starts.');
        context.go('/groups');
      } else if (r.status == 'pending') {
        setState(() => _pending = true);
      } else if (r.status == 'already_member') {
        showSnack(context, 'You’re already in this group.');
        context.go('/g/${r.groupId}/lobby');
      } else {
        context.go('/g/${r.groupId}/lobby');
      }
    } on AppException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_pending) {
      return CcScaffold(
        title: 'Request sent',
        body: CcEmptyState(
          illustration: 'envelopeSealed',
          title: 'Waiting for approval',
          body: '${_preview?.organizer ?? 'The organizer'} will review your request to join ${_preview?.name ?? 'the group'}. '
              'We’ll notify you as soon as you’re in.',
          action: 'Back to My Groups',
          onAction: () => context.go('/groups'),
        ),
      );
    }
    final p = _preview;
    final late = p?.status == GroupStatus.active || p?.status == GroupStatus.paused;
    return CcScaffold(
      title: 'Join a group',
      bottom: p == null
          ? null
          : BottomDock(children: [
              CcButton(p.requiresApproval ? 'Request to join' : 'Join group', icon: 'userPlus', loading: _busy, onPressed: _join),
            ]),
      body: ListView(padding: const EdgeInsets.only(top: 12, bottom: 24), children: [
        Text('Enter the invitation code from your organizer, or scan their QR code.',
            style: AppTypography.bodyL.copyWith(color: AppColors.textSecondary)),
        const Gap(20),
        CodeInput(key: ValueKey(_scanned), initial: _scanned ?? widget.code, error: _error != null && p == null, onCompleted: _lookup),
        const Gap(20),
        CcButton('Scan QR code', icon: 'qr', variant: BtnVariant.outline, onPressed: _busy
            ? null
            : () async {
                final code = await context.push<String>('/join/scan');
                if (code == null || !mounted) return;
                setState(() => _scanned = code);
                await _lookup(code);
              }),
        const Gap(20),
        if (_busy && p == null) const Center(child: CircularProgressIndicator()),
        if (_error != null) InfoBanner('alertCircle', _error!, tone: Tone.error),
        if (p != null)
          FadeIn(
            child: SpecCard(stroke: AppColors.accentGold.withValues(alpha: 0.4), children: [
              Row(children: [
                const Illustration('small', folder: 'branding', size: 44),
                const Gap(12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(p.name, style: AppTypography.titleL),
                  const Gap(2),
                  Text('Organised by ${p.organizer}', style: AppTypography.bodyS.copyWith(color: AppColors.textSecondary)),
                ])),
              ]),
              const Divider(),
              Column(children: [
                if (late) const KvRow('You start', 'Next round') else KvRow('Starts', Fmt.dayTime(p.startsAt)),
                KvRow('Rounds', '${p.roundCount} × ${p.roundHours}h'),
                KvRow('Players', '${p.memberCount} joined'),
                KvRow('Grand Reveal', Fmt.dayTime(p.revealAt)),
              ]),
              if (late)
                const HintLine('userCheck', 'After approval, this group appears in My Groups when the next round starts. You start with zero points.', color: AppColors.accentMint)
              else if (p.requiresApproval)
                const HintLine('userCheck', 'The organizer approves new players. You’ll be notified when you’re in.', color: AppColors.accentMint),
            ]),
          ),
      ]),
    );
  }
}

/// 08 Waiting Lobby (Figma 08 + State · Waiting for participants): Hero countdown, players grid with Host tag,
/// invitation card, "How it works". The Figma QR image is not drawn yet (it needs a QR package: owner decision).
class LobbyScreen extends ConsumerWidget {
  const LobbyScreen({super.key, required this.groupId, this.createdCode});
  final String groupId;
  final String? createdCode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = (groupId: groupId, roundId: null);
    final view = ref.watch(roundViewProvider(key));
    final v0 = view.valueOrNull;
    final admin0 = v0 != null && v0.group.isOrganizer ? ref.watch(adminProvider(groupId)).valueOrNull : null;
    final code0 = createdCode ?? admin0?.invitations.where((i) => !i.revoked).map((i) => i.code).firstOrNull;
    Future<void> copy(String code) async {
      await Clipboard.setData(ClipboardData(text: code));
      if (context.mounted) showSnack(context, 'Invitation code copied. Share it with your friends.');
    }

    return CcScaffold(
      title: 'Waiting lobby',
      subtitle: v0?.group.name,
      onBack: () => context.go('/groups'),
      actions: [
        if (code0 != null)
          CcIconButton('share', tooltip: 'Share invitation',
              onPressed: () => runAction(context, () => PlatformBridge.shareInvite(code: code0, groupName: v0!.group.name))),
      ],
      body: AsyncView(
        view,
        onRetry: () => ref.invalidate(roundViewProvider(key)),
        builder: (v) {
          if (v.group.status != GroupStatus.scheduled && v.group.status != GroupStatus.draft) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (context.mounted) context.go('/g/$groupId/transition');
            });
          }
          final admin = v.group.isOrganizer ? ref.watch(adminProvider(groupId)).valueOrNull : null;
          final members = admin?.members.where((m) => m.status == 'active').toList();
          final code = createdCode ?? admin?.invitations.where((i) => !i.revoked).map((i) => i.code).firstOrNull;
          final started = !v.group.startsAt.isAfter(DateTime.now().add(v.clockSkew));
          final tooFew = members != null && members.length < 3;
          // Still "scheduled" after its start time means the engine is waiting for at least 3 players (for everyone).
          return PageList(children: [
            if (v.group.isOrganizer) ...[
              CcButton('Group settings', icon: 'settings', variant: BtnVariant.secondary,
                  onPressed: () => context.push('/g/$groupId/admin/settings')),
              const Gap(12),
            ],
            if (started) ...[
              const InfoBanner('users', 'At least 3 players are needed so nobody is paired with themselves. Share the invite to get started.',
                  tone: Tone.warn),
              const Gap(18),
            ] else ...[
              SpecCard(stroke: AppColors.accentGold.withValues(alpha: 0.4), children: [
                CountdownPanel(
                  until: v.group.startsAt,
                  skew: v.clockSkew,
                  label: 'Game starts in',
                  note: 'Server time · everyone switches at ${Fmt.time(v.group.startsAt)}',
                  onDone: () => ref.invalidate(roundViewProvider(key)),
                ),
                Center(
                  child: Text('${Fmt.dayTime(v.group.startsAt)} · first secret names arrive then', textAlign: TextAlign.center,
                      style: AppTypography.bodyS.copyWith(color: AppColors.textSecondary)),
                ),
              ]),
              const Gap(18),
            ],
            if (members != null) ...[
              SectionHeader('Players · ${members.length}', action: code == null ? null : 'Invite', onAction: code == null ? null : () => copy(code)),
              const Gap(12),
              Wrap(spacing: 12, runSpacing: 14, children: [
                for (final m in members)
                  SizedBox(
                    width: 74,
                    child: Column(children: [
                      CcAvatar(m.person, size: 52, ring: m.role == 'organizer' ? AppColors.accentGold : null),
                      const Gap(6),
                      Text(m.person.firstName, style: AppTypography.caption, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center),
                      if (m.role == 'organizer') Text('HOST', style: AppTypography.labelS.copyWith(color: AppColors.accentGold)),
                    ]),
                  ),
              ]),
              const Gap(18),
              if (code != null) ...[
                SpecCard(children: [
                  Row(children: [
                    InviteQr(code: code),
                    const Gap(16),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('INVITATION CODE', style: AppTypography.labelS.copyWith(color: AppColors.accentGold)),
                      const Gap(6),
                      Text(code, style: AppTypography.score.copyWith(color: AppColors.textPrimary)),
                      const Gap(6),
                      Text('Scan in CHRISMA CHRIS → Join a group', style: AppTypography.caption.copyWith(color: AppColors.textSecondary)),
                    ])),
                  ]),
                  Row(children: [
                    Expanded(child: CcButton('Copy code', icon: 'copy', size: BtnSize.small, variant: BtnVariant.secondary, onPressed: () => copy(code))),
                    const Gap(10),
                    Expanded(child: CcButton('Share', icon: 'share', size: BtnSize.small, variant: BtnVariant.secondary,
                        onPressed: () => runAction(context, () => PlatformBridge.shareInvite(code: code, groupName: v.group.name)))),
                  ]),
                ]),
                const Gap(18),
              ],
              if ((admin?.joinRequests.length ?? 0) > 0) ...[
                CcButton('Review ${admin!.joinRequests.length} join requests', variant: BtnVariant.secondary,
                    onPressed: () => context.push('/g/$groupId/admin/participants')),
                const Gap(10),
              ],
              CcButton('Start the game now', icon: 'play', onPressed: tooFew
                  ? null
                  : () async {
                      final ok = await confirmAction(context, title: 'Start now?', confirm: 'Start game', destructive: false, icon: 'play',
                          body: 'Pairings are drawn now. Players approved later start in the next round.');
                      if (ok && context.mounted) {
                        await runAction(context, () => ref.read(repositoryProvider).startGame(groupId));
                        ref.invalidate(roundViewProvider(key));
                      }
                    }),
              const Gap(18),
            ] else ...[
              const CcEmptyState(
                compact: true,
                illustration: 'clock',
                title: 'You’re in!',
                body: 'Sit tight. When the game starts you’ll get your secret name and your Chris Child for round 1.',
              ),
              const Gap(18),
            ],
            SpecCard(gap: 2, children: [
              Text('HOW IT WORKS', style: AppTypography.labelS.copyWith(color: AppColors.accentGold)),
              IconRow(icon: 'mask', title: 'New secret name every round', meta: 'Unique, random, assigned at ${Fmt.time(v.group.startsAt)}'),
              const IconRow(icon: 'users', title: 'One Chris Child, one Chris Mom/Dad', meta: 'Never yourself; reshuffled every round'),
              IconRow(icon: 'eyeOff', title: 'Identities stay hidden', meta: 'Everyone is unmasked at the Grand Reveal · ${Fmt.dayTime(v.group.revealAt)}'),
            ]),
          ]);
        },
      ),
    );
  }
}
