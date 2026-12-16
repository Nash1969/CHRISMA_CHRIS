import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/data/models.dart';
import '../../core/providers.dart';
import '../../core/theme/app_breakpoints.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/basics.dart';
import '../../core/widgets/buttons.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/game.dart';
import '../../core/widgets/scaffold.dart';

/// 29 Leaderboard (+ States · Empty leaderboard, Tied leaderboard ranks).
class LeaderboardScreen extends ConsumerWidget {
  const LeaderboardScreen({super.key, required this.groupId});
  final String groupId;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final board = ref.watch(leaderboardProvider(groupId));
    return CcScaffold(
      title: 'Leaderboard',
      showBack: false,
      maxWidth: AppBreakpoints.maxContent,
      actions: [
        CcIconButton('history', tooltip: 'My points history', onPressed: () => context.push('/g/$groupId/leaderboard/points')),
        CcIconButton('award', tooltip: 'Achievements', onPressed: () => context.push('/g/$groupId/leaderboard/achievements')),
      ],
      body: AsyncView(board, onRetry: () => ref.invalidate(leaderboardProvider(groupId)), builder: (rows) {
        if (rows.isEmpty || rows.every((r) => r.points == 0)) {
          return const CcEmptyState(illustration: 'trophy', title: 'No points yet',
              body: 'Points appear when tasks are approved. Correct guesses add points when identities are revealed.');
        }
        final rankCounts = <int, int>{};
        for (final r in rows) {
          rankCounts[r.rank] = (rankCounts[r.rank] ?? 0) + 1;
        }
        final ties = rankCounts.values.any((n) => n > 1);
        final me = rows.where((r) => r.isMe).firstOrNull;
        final list = [
          for (final r in rows) ...[LeaderboardTile(row: r, tied: (rankCounts[r.rank] ?? 0) > 1), const Gap(8)],
        ];
        final wide = MediaQuery.sizeOf(context).width >= AppBreakpoints.twoColumn;
        final header = [
          const Gap(8),
          Podium(rows: rows),
          const Gap(16),
          if (me != null)
            CcCard(
              tone: CardTone.elevated,
              child: Row(children: [
                const AppIcon('star', color: AppColors.accentGold),
                const Gap(10),
                Expanded(child: Text('You’re ${(rankCounts[me.rank] ?? 0) > 1 ? 'tied ' : ''}${Fmt.rank(me.rank)} with ${me.points} points', style: AppTypography.titleS)),
              ]),
            ),
          if (ties) ...[
            const Gap(10),
            const CcBanner(BannerKind.info, 'Players with the same points share a rank (=). Tied champions share the title at the reveal.'),
          ],
          const Gap(8),
          const CcBanner(BannerKind.info, 'Guess points are added only when identities are revealed.'),
        ];
        if (wide) {
          return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: ListView(children: header)),
            const Gap(24),
            Expanded(child: ListView(padding: const EdgeInsets.only(top: 8), children: list)),
          ]);
        }
        return PageList(onRefresh: () async => ref.invalidate(leaderboardProvider(groupId)), children: [...header, const SectionHeader('Standings'), ...list]);
      }),
    );
  }
}

/// 30 Points History.
class PointsHistoryScreen extends ConsumerWidget {
  const PointsHistoryScreen({super.key, required this.groupId});
  final String groupId;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hist = ref.watch(pointsHistoryProvider(groupId));
    return CcScaffold(
      title: 'Points history',
      body: AsyncView(hist, builder: (rows) {
        if (rows.isEmpty) {
          return const CcEmptyState(illustration: 'star', title: 'No points yet', body: 'Complete tasks from your Chris to start earning.');
        }
        final total = rows.fold<int>(0, (a, r) => a + r.points);
        return PageList(children: [
          const Gap(8),
          CcCard(tone: CardTone.celebration, child: Row(children: [
            const AppIcon('star', size: 28, color: AppColors.accentAchievement),
            const Gap(12),
            const Expanded(child: Text('Total points', style: AppTypography.titleM)),
            Text('$total', style: AppTypography.score),
          ])),
          const SectionHeader('Every point, newest first'),
          for (final r in rows)
            Semantics(
              label: '${Fmt.reason(r.reason)}, ${Fmt.points(r.points)} points, ${Fmt.dayTime(r.createdAt)}',
              excludeSemantics: true,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(children: [
                  AppIcon(r.reason == 'correct_guess' ? 'fingerprint' : 'circleCheck', color: AppColors.accentGold),
                  const Gap(12),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(Fmt.reason(r.reason), style: AppTypography.titleS),
                    Text(Fmt.dayTime(r.createdAt), style: AppTypography.caption.copyWith(color: AppColors.textMuted)),
                  ])),
                  Text(Fmt.points(r.points), style: AppTypography.ranking.copyWith(color: AppColors.statusSuccess)),
                ]),
              ),
            ),
        ]);
      }),
    );
  }
}

/// 31 Achievements (+ State · No achievements).
class AchievementsScreen extends ConsumerWidget {
  const AchievementsScreen({super.key, required this.groupId});
  final String groupId;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(achievementsProvider(groupId));
    return CcScaffold(
      title: 'Achievements',
      subtitle: list.valueOrNull == null ? null : '${list.value!.where((a) => a.unlocked).length} of ${list.value!.length} unlocked',
      body: AsyncView(list, builder: (items) {
        final none = items.every((a) => !a.unlocked);
        final cols = MediaQuery.sizeOf(context).width >= AppBreakpoints.twoColumn ? 3 : 2;
        return CustomScrollView(slivers: [
          if (none)
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: CcBanner(BannerKind.info, 'No achievements yet. They are awarded at the Grand Reveal, so keep playing!'),
              ),
            ),
          SliverGrid.count(
            crossAxisCount: cols,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 0.78,
            children: [for (final a in items) AchievementTile(achievement: a)],
          ),
          const SliverToBoxAdapter(child: Gap(24)),
        ]);
      }),
    );
  }
}

/// 32 Round History.
class RoundHistoryScreen extends ConsumerWidget {
  const RoundHistoryScreen({super.key, required this.groupId});
  final String groupId;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rounds = ref.watch(roundsProvider(groupId));
    return CcScaffold(
      title: 'Round history',
      body: AsyncView(rounds, builder: (rs) {
        final played = rs.where((r) => r.status != RoundStatus.scheduled).toList().reversed.toList();
        if (played.isEmpty) return const CcEmptyState(illustration: 'clock', title: 'No rounds yet', body: 'Rounds appear here once the game starts.');
        return PageList(children: [
          for (final r in played) ...[
            CcCard(
              onTap: () => context.push('/g/$groupId/rounds/${r.id}'),
              semanticLabel: 'Round ${r.roundNo}, ${r.status.name}',
              child: Row(children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: r.status == RoundStatus.closed ? AppColors.surfaceElevated : AppColors.actionPrimary),
                  child: Center(child: Text('${r.roundNo}', style: AppTypography.ranking.copyWith(
                      color: r.status == RoundStatus.closed ? AppColors.textPrimary : AppColors.textOnAction))),
                ),
                const Gap(14),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Round ${r.roundNo}', style: AppTypography.titleM),
                  Text('${Fmt.dayTime(r.startsAt)} → ${Fmt.time(r.endsAt)}', style: AppTypography.caption.copyWith(color: AppColors.textSecondary)),
                ])),
                StatusChip(r.status == RoundStatus.closed ? 'Closed' : 'Now', color: r.status == RoundStatus.closed ? AppColors.textMuted : AppColors.statusSuccess),
              ]),
            ),
            const Gap(10),
          ],
        ]);
      }),
    );
  }
}

/// 33 Round Details.
class RoundDetailsScreen extends ConsumerWidget {
  const RoundDetailsScreen({super.key, required this.groupId, required this.roundId});
  final String groupId, roundId;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = ref.watch(roundViewProvider((groupId: groupId, roundId: roundId)));
    return CcScaffold(
      title: view.valueOrNull?.round == null ? 'Round' : 'Round ${view.value!.round!.roundNo}',
      body: AsyncView(view, builder: (v) {
        final chris = v.asChris;
        final child = v.asChild;
        return PageList(children: [
          const Gap(8),
          if (chris != null) ...[
            const SectionHeader('You were the Chris of', eyebrow: 'Giving'),
            CcCard(child: Row(children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(chris.child.displayName, style: AppTypography.titleL),
                Text('as ${chris.myAlias}', style: AppTypography.secretS.copyWith(color: AppColors.textAccent, fontSize: 13)),
              ])),
              Text('${chris.tasks.where((t) => t.status == TaskStatus.approved).length}/${chris.tasks.length} done', style: AppTypography.labelM),
            ])),
          ],
          if (child != null) ...[
            const SectionHeader('Your Chris', eyebrow: 'Receiving'),
            CcCard(
              tone: CardTone.mystery,
              child: Row(children: [
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(child.revealed && child.chris != null ? child.chris!.displayName : 'Still a mystery', style: AppTypography.titleL),
                  Text(child.chrisAlias, style: AppTypography.secretS.copyWith(color: AppColors.textAccent, fontSize: 13)),
                ])),
                StatusChip(child.revealed ? 'Revealed' : 'Hidden', color: child.revealed ? AppColors.accentMint : AppColors.textMuted,
                    icon: child.revealed ? 'unlock' : 'lock'),
              ]),
            ),
            const Gap(8),
            CcCard(
              onTap: () => context.push('/g/$groupId/guess/result?round=$roundId'),
              child: Row(children: [
                const AppIcon('fingerprint', color: AppColors.accentGold),
                const Gap(12),
                Expanded(child: Text(child.guess.attemptsUsed == 0 ? 'No guess made' : (child.guess.isCorrect == null ? 'Guess sealed' : (child.guess.isCorrect! ? 'Correct guess' : 'Incorrect guess')))),
                const AppIcon('next', color: AppColors.textMuted),
              ]),
            ),
          ],
          const SectionHeader('Tasks this round'),
          if (v.sentTasks.isEmpty && v.receivedTasks.isEmpty) const Text('No tasks this round.'),
          for (final t in [...v.receivedTasks, ...v.sentTasks]) ...[
            TaskCard(task: t, onTap: () => context.push('/g/$groupId/tasks/${t.id}')),
            const Gap(10),
          ],
        ]);
      }),
    );
  }
}
