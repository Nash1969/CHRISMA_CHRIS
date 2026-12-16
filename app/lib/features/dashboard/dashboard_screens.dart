import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/data/models.dart';
import '../../core/providers.dart';
import '../../core/theme/app_breakpoints.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/basics.dart';
import '../../core/widgets/buttons.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/game.dart';
import '../../core/widgets/people.dart';
import '../../core/widgets/scaffold.dart';
import '../allocation/allocation_screens.dart' show seenKey;

RoundKey current(String gid) => (groupId: gid, roundId: null);

/// 12 Home Dashboard (+ States · Game not started, Offline, Server error, Game paused banner).
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key, required this.groupId});
  final String groupId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = ref.watch(roundViewProvider(current(groupId)));
    final unread = ref.watch(unreadNotificationsProvider);
    return CcScaffold(
      showBack: false,
      maxWidth: AppBreakpoints.maxContent,
      titleWidget: view.valueOrNull == null
          ? null
          : InkWell(
              onTap: () => context.go('/groups'),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(view.value!.group.name, style: AppTypography.h3, maxLines: 1, overflow: TextOverflow.ellipsis),
                Text('Switch group', style: AppTypography.caption.copyWith(color: AppColors.textAccent)),
              ]),
            ),
      actions: [CcIconButton('bell', tooltip: 'Notifications', badge: unread, onPressed: () => context.push('/notifications'))],
      body: AsyncView(
        view,
        onRetry: () => ref.invalidate(roundViewProvider(current(groupId))),
        builder: (v) => _HomeBody(v: v, groupId: groupId),
      ),
    );
  }
}

class _HomeBody extends ConsumerWidget {
  const _HomeBody({required this.v, required this.groupId});
  final RoundView v;
  final String groupId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final g = v.group;
    if (g.status == GroupStatus.scheduled || g.status == GroupStatus.draft) {
      return CcEmptyState(
        illustration: 'clock',
        title: 'The game hasn’t started yet',
        body: 'Round 1 begins ${Fmt.dayTime(g.startsAt)}. You’ll get your secret name and Chris Child then.',
        action: 'Open lobby',
        onAction: () => context.go('/g/$groupId/lobby'),
      );
    }
    if (g.status == GroupStatus.revealed) {
      return CcEmptyState(illustration: 'trophy', title: 'The Grand Reveal is here', body: 'See every secret Chris and the final standings.',
          action: 'See the results', onAction: () => context.go('/g/$groupId/reveal/results'));
    }
    final wide = MediaQuery.sizeOf(context).width >= AppBreakpoints.twoColumn;
    final r = v.round;
    // First visit in a new round: play the allocation ceremony once on this device.
    final prefs = ref.read(prefsProvider);
    if (r != null && g.status == GroupStatus.active && !v.fromCache && !(prefs.getBool(seenKey(r.id)) ?? false)) {
      unawaited(prefs.setBool(seenKey(r.id), true));
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) context.go('/g/$groupId/transition');
      });
    }
    final hero = CcCard(
      tone: CardTone.celebration,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Eyebrow(r == null ? 'Game' : 'Round ${r.roundNo} of ${g.roundCount}')),
          const Gap(8),
          StatusChip.group(g.status),
        ]),
        const Gap(10),
        if (g.status == GroupStatus.ended) ...[
          const Text('All rounds are done', style: AppTypography.h2),
          const Gap(6),
          Countdown(until: g.revealAt, skew: v.clockSkew, prefix: 'Grand Reveal in', onDone: () => ref.invalidate(roundViewProvider(current(groupId)))),
        ] else if (r != null) ...[
          Text(g.status == GroupStatus.paused ? 'The clock is frozen' : 'Time left this round', style: AppTypography.bodyS.copyWith(color: AppColors.textSecondary)),
          const Gap(4),
          if (g.status == GroupStatus.paused)
            Text(Fmt.clock(r.endsAt.difference(g.pausedAt ?? DateTime.now())), style: AppTypography.countdown.copyWith(color: AppColors.textMuted))
          else
            Countdown(until: r.endsAt, skew: v.clockSkew, big: true, onDone: () => ref.invalidate(roundViewProvider(current(groupId)))),
        ],
      ]),
    );
    final stats = Row(children: [
      Expanded(child: StatTile(label: 'Your points', value: '${v.myPoints}', icon: 'star')),
      const Gap(10),
      Expanded(child: StatTile(label: 'Tasks done', value: '${v.receivedTasks.where((t) => t.status == TaskStatus.approved).length}', icon: 'circleCheck', accent: AppColors.statusSuccess)),
      const Gap(10),
      Expanded(child: StatTile(label: 'To review', value: '${v.sentTasks.where((t) => t.status == TaskStatus.submitted).length}', icon: 'inbox', accent: AppColors.accentMint)),
    ]);
    final pairing = Column(children: [
      if (v.asChris != null) _ChildCard(v: v, groupId: groupId),
      const Gap(12),
      if (v.asChild != null) _ChrisCard(v: v, groupId: groupId),
    ]);
    final quick = Wrap(spacing: 10, runSpacing: 10, children: [
      _Quick('Guess Who', 'fingerprint', () => context.push('/g/$groupId/guess')),
      _Quick('Challenge ideas', 'sparkles', () => context.push('/g/$groupId/tasks/ideas')),
      _Quick('Round history', 'history', () => context.push('/g/$groupId/rounds')),
      if (g.isOrganizer) _Quick('Admin', 'dashboard', () => context.push('/g/$groupId/admin')),
    ]);

    final children = <Widget>[
      // Offline already shows the scaffold banner; this one is only for saved data served while online (server unreachable).
      if (v.fromCache && (ref.watch(connectivityProvider).valueOrNull ?? true))
        const Padding(padding: EdgeInsets.only(bottom: 12), child: CcBanner(BannerKind.offline, 'Showing your last saved view.')),
      if (g.status == GroupStatus.paused)
        const Padding(padding: EdgeInsets.only(bottom: 12), child: CcBanner(BannerKind.paused, 'The organizer paused the game. Deadlines move by the pause length.')),
      FadeIn(child: hero),
      const Gap(12),
      FadeIn(delay: const Duration(milliseconds: 80), child: stats),
    ];
    if (wide) {
      return PageList(onRefresh: () async => ref.invalidate(roundViewProvider(current(groupId))), children: [
        ...children,
        const Gap(12),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: pairing),
          const Gap(16),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [_PendingTasks(v: v, groupId: groupId), const Gap(12), quick])),
        ]),
      ]);
    }
    return PageList(onRefresh: () async => ref.invalidate(roundViewProvider(current(groupId))), children: [
      ...children,
      const SectionHeader('This round', eyebrow: 'Your pairings'),
      FadeIn(delay: const Duration(milliseconds: 140), child: pairing),
      _PendingTasks(v: v, groupId: groupId),
      const SectionHeader('Shortcuts'),
      quick,
    ]);
  }
}

class _Quick extends StatelessWidget {
  const _Quick(this.label, this.icon, this.onTap);
  final String label, icon;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => SizedBox(
        width: 160,
        child: CcCard(
          onTap: onTap,
          padding: const EdgeInsets.all(14),
          semanticLabel: label,
          child: Row(children: [AppIcon(icon, size: 18, color: AppColors.accentGold), const Gap(10), Flexible(child: Text(label, style: AppTypography.labelM))]),
        ),
      );
}

class _ChildCard extends StatelessWidget {
  const _ChildCard({required this.v, required this.groupId});
  final RoundView v;
  final String groupId;
  @override
  Widget build(BuildContext context) {
    final c = v.asChris!;
    return CcCard(
      tone: CardTone.elevated,
      onTap: () => context.push('/g/$groupId/child'),
      semanticLabel: 'Your Chris Child is ${c.child.displayName}. You are ${c.myAlias}.',
      child: Row(children: [
        CcAvatar(c.child, size: 56),
        const Gap(14),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Eyebrow('My Chris Child'),
          const Gap(2),
          Text(c.child.displayName, style: AppTypography.titleL),
          Text('You are ${c.myAlias}', style: AppTypography.secretS.copyWith(color: AppColors.textAccent, fontSize: 13)),
        ])),
        const AppIcon('next', color: AppColors.textMuted),
      ]),
    );
  }
}

class _ChrisCard extends StatelessWidget {
  const _ChrisCard({required this.v, required this.groupId});
  final RoundView v;
  final String groupId;
  @override
  Widget build(BuildContext context) {
    final c = v.asChild!;
    return CcCard(
      tone: CardTone.mystery,
      onTap: () => context.push('/g/$groupId/chris'),
      semanticLabel: c.revealed ? 'Your Chris was ${c.chris!.displayName}' : 'Your Chris is ${c.chrisAlias}, identity hidden',
      child: Row(children: [
        if (c.revealed && c.chris != null) CcAvatar(c.chris!, size: 56) else const CcMysteryAvatar(size: 56),
        const Gap(14),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Eyebrow('My Chris Mom/Dad'),
          const Gap(2),
          Text(c.revealed && c.chris != null ? c.chris!.displayName : c.chrisAlias,
              style: (c.revealed ? AppTypography.titleL : AppTypography.secret.copyWith(fontSize: 18)).copyWith(color: c.revealed ? null : AppColors.accentGold)),
          Text(c.revealed ? 'Revealed' : (c.guess.attemptsUsed > 0 ? 'Guess sealed · result at the reveal' : 'Who could it be?'),
              style: AppTypography.bodyS.copyWith(color: AppColors.textSecondary)),
        ])),
        const AppIcon('next', color: AppColors.textMuted),
      ]),
    );
  }
}

class _PendingTasks extends StatelessWidget {
  const _PendingTasks({required this.v, required this.groupId});
  final RoundView v;
  final String groupId;
  @override
  Widget build(BuildContext context) {
    final todo = [
      ...v.receivedTasks.where((t) => t.isOpen),
      ...v.sentTasks.where((t) => t.status == TaskStatus.submitted),
    ];
    if (todo.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SectionHeader('Needs you', action: 'All tasks', onAction: () => context.go('/g/$groupId/tasks')),
      for (final t in todo.take(3)) ...[
        TaskCard(task: t, onTap: () => context.push('/g/$groupId/tasks/${t.id}'), fromLabel: t.sent ? 'To review' : 'From your Chris'),
        const Gap(10),
      ],
    ]);
  }
}

/// 13 My Chris Child.
class MyChildScreen extends ConsumerWidget {
  const MyChildScreen({super.key, required this.groupId});
  final String groupId;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = ref.watch(roundViewProvider(current(groupId)));
    return CcScaffold(
      title: 'My Chris Child',
      body: AsyncView(view, builder: (v) {
        final c = v.asChris;
        if (c == null) {
          return const CcEmptyState(illustration: 'silhouette', title: 'No Chris Child this round', body: 'You have no one to cheer up this round.');
        }
        return PageList(children: [
          const Gap(8),
          Center(child: CcAvatar(c.child, size: 96, ring: AppColors.accentGold)),
          const Gap(12),
          Center(child: Text(c.child.displayName, style: AppTypography.h1)),
          const Gap(16),
          SecretNameCard(alias: c.myAlias, caption: 'They know you as'),
          const Gap(16),
          Row(children: [
            Expanded(child: CcButton('New task', icon: 'plus', onPressed: v.group.status == GroupStatus.active ? () => context.push('/g/$groupId/tasks/new') : null)),
            const Gap(10),
            Expanded(child: CcButton('Message', icon: 'chat', variant: BtnVariant.secondary,
                onPressed: c.conversationId == null ? null : () => context.push('/g/$groupId/chats/${c.conversationId}'))),
          ]),
          SectionHeader('Tasks you sent', eyebrow: '${c.tasks.length} this round'),
          if (c.tasks.isEmpty)
            const CcEmptyState(compact: true, illustration: 'letter', title: 'No tasks sent yet', body: 'Pick a challenge idea or write your own.'),
          for (final t in c.tasks) ...[TaskCard(task: t, onTap: () => context.push('/g/$groupId/tasks/${t.id}')), const Gap(10)],
        ]);
      }),
    );
  }
}

/// 14 My Chris Mom/Dad.
class MyChrisScreen extends ConsumerWidget {
  const MyChrisScreen({super.key, required this.groupId});
  final String groupId;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = ref.watch(roundViewProvider(current(groupId)));
    return CcScaffold(
      title: 'My Chris Mom/Dad',
      backdrop: BackdropTone.mystery,
      body: AsyncView(view, builder: (v) {
        final c = v.asChild;
        if (c == null) {
          return const CcEmptyState(illustration: 'mask', title: 'No Chris this round', body: 'Nobody is your Chris in this round.');
        }
        return PageList(children: [
          const Gap(8),
          Center(child: c.revealed && c.chris != null ? CcAvatar(c.chris!, size: 96, ring: AppColors.accentMint) : const CcMysteryAvatar(size: 96)),
          const Gap(12),
          if (c.revealed && c.chris != null) ...[
            Center(child: Text(c.chris!.displayName, style: AppTypography.h1)),
            Center(child: Text('was ${c.chrisAlias}', style: AppTypography.secretS.copyWith(color: AppColors.textAccent))),
          ] else
            SecretNameCard(alias: c.chrisAlias, caption: 'Your Chris this round', large: true),
          const Gap(16),
          Row(children: [
            Expanded(child: CcButton(c.revealed ? 'Revealed' : (c.guess.attemptsLeft > 0 ? 'Guess who' : 'Guess sealed'), icon: 'fingerprint',
                onPressed: () => context.push('/g/$groupId/guess'))),
            const Gap(10),
            Expanded(child: CcButton('Message', icon: 'chat', variant: BtnVariant.secondary,
                onPressed: c.conversationId == null ? null : () => context.push('/g/$groupId/chats/${c.conversationId}'))),
          ]),
          SectionHeader('Tasks from your Chris', eyebrow: '${c.tasks.length} this round'),
          if (c.tasks.isEmpty)
            const CcEmptyState(compact: true, illustration: 'envelopeSealed', title: 'No tasks yet', body: 'Your Chris hasn’t sent a task yet. Check back soon!'),
          for (final t in c.tasks) ...[TaskCard(task: t, onTap: () => context.push('/g/$groupId/tasks/${t.id}')), const Gap(10)],
          const Gap(AppSpacing.s16),
        ]);
      }),
    );
  }
}
