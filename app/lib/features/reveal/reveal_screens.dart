import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/data/models.dart';
import '../../core/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_theme_extensions.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/basics.dart';
import '../../core/widgets/buttons.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/game.dart';
import '../../core/widgets/people.dart';
import '../../core/widgets/scaffold.dart';

/// 34 Grand Reveal Countdown.
class RevealCountdownScreen extends ConsumerWidget {
  const RevealCountdownScreen({super.key, required this.groupId});
  final String groupId;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = ref.watch(roundViewProvider((groupId: groupId, roundId: null)));
    return CcScaffold(
      backdrop: BackdropTone.aurora,
      ambient: true,
      title: 'Grand Reveal',
      body: AsyncView(view, builder: (v) {
        final ready = v.group.status == GroupStatus.revealed;
        return Column(children: [
          const Spacer(),
          const AppLottie('grand-reveal-intro', size: 220, repeat: true),
          Text(ready ? 'It’s time!' : 'The Grand Reveal begins in', style: AppTypography.h2, textAlign: TextAlign.center),
          const Gap(12),
          if (!ready)
            Countdown(until: v.group.revealAt, skew: v.clockSkew, big: true, onDone: () => ref.invalidate(roundViewProvider((groupId: groupId, roundId: null)))),
          const Gap(8),
          Text(Fmt.dayTime(v.group.revealAt), style: AppTypography.bodyS.copyWith(color: AppColors.textSecondary)),
          const Gap(20),
          Text('Every secret Chris, every alias and every guess will be revealed at once.',
              style: AppTypography.bodyL.copyWith(color: AppColors.textSecondary), textAlign: TextAlign.center),
          const Spacer(),
          CcButton(ready ? 'Begin the reveal' : 'Waiting for the reveal…', icon: 'sparkles',
              onPressed: ready ? () => context.go('/g/$groupId/reveal/identity') : null),
          const Gap(16),
        ]);
      }),
    );
  }
}

/// 35 Identity Reveal: one card per round, flipping from alias to person.
class IdentityRevealScreen extends ConsumerStatefulWidget {
  const IdentityRevealScreen({super.key, required this.groupId});
  final String groupId;
  @override
  ConsumerState<IdentityRevealScreen> createState() => _IdentityRevealScreenState();
}

class _IdentityRevealScreenState extends ConsumerState<IdentityRevealScreen> {
  int _i = 0;
  bool _shown = false;

  @override
  Widget build(BuildContext context) {
    final res = ref.watch(revealProvider(widget.groupId));
    final me = ref.read(repositoryProvider).currentUserId;
    return CcScaffold(
      backdrop: BackdropTone.aurora,
      title: 'Your Chris, round by round',
      body: AsyncView(res, onRetry: () => ref.invalidate(revealProvider(widget.groupId)), builder: (r) {
        final mine = r.pairings.where((p) => p.child.id == me).toList()..sort((a, b) => a.roundNo.compareTo(b.roundNo));
        if (mine.isEmpty) {
          return CcEmptyState(illustration: 'mask', title: 'Nothing to reveal', body: 'You had no Chris in the played rounds.',
              action: 'See final results', onAction: () => context.go('/g/${widget.groupId}/reveal/results'));
        }
        final p = mine[_i.clamp(0, mine.length - 1)];
        final guess = r.myGuesses.where((g) => g.roundNo == p.roundNo).lastOrNull;
        final last = _i >= mine.length - 1;
        return Column(children: [
          const Gap(8),
          Eyebrow('Round ${p.roundNo} · ${_i + 1} of ${mine.length}'),
          const Spacer(),
          SizedBox(
            height: 280,
            child: Stack(alignment: Alignment.center, children: [
              if (_shown) const AppLottie('identity-reveal', size: 280, hide: ['Secret name (struck)', 'Real name', 'Portrait']),
              AnimatedSwitcher(
                duration: context.reduceMotion ? Duration.zero : const Duration(milliseconds: 500),
                child: _shown
                    ? Column(key: const ValueKey('person'), mainAxisSize: MainAxisSize.min, children: [
                        CcAvatar(p.chris, size: 112, ring: AppColors.accentGold),
                        const Gap(12),
                        Text(p.chris.displayName, style: AppTypography.displayS, textAlign: TextAlign.center),
                        Text('was ${p.alias}', style: AppTypography.secretS.copyWith(color: AppColors.textAccent)),
                      ])
                    : Column(key: const ValueKey('alias'), mainAxisSize: MainAxisSize.min, children: [
                        const CcMysteryAvatar(size: 112),
                        const Gap(12),
                        Text(p.alias, style: AppTypography.secret.copyWith(color: AppColors.accentGold, fontSize: 28)),
                      ]),
              ),
            ]),
          ),
          const Gap(12),
          if (_shown && guess != null)
            Stamp(guess.isCorrect == true ? 'You guessed right' : 'You guessed ${guess.guessed.split(' ').first}',
                color: guess.isCorrect == true ? AppColors.statusSuccess : AppColors.statusError),
          if (_shown && guess == null) Text('You didn’t guess this round', style: AppTypography.bodyS.copyWith(color: AppColors.textSecondary)),
          const Spacer(),
          if (!_shown)
            CcButton('Reveal', icon: 'unlock', onPressed: () => setState(() => _shown = true))
          else
            CcButton(last ? 'See final results' : 'Next round', icon: last ? 'trophy' : 'next', onPressed: () {
              if (last) {
                context.go('/g/${widget.groupId}/reveal/results');
              } else {
                setState(() {
                  _i++;
                  _shown = false;
                });
              }
            }),
          const Gap(8),
          CcButton('Skip to results', variant: BtnVariant.ghost, onPressed: () => context.go('/g/${widget.groupId}/reveal/results')),
          const Gap(16),
        ]);
      }),
    );
  }
}

/// 36 Final Results.
class FinalResultsScreen extends ConsumerWidget {
  const FinalResultsScreen({super.key, required this.groupId});
  final String groupId;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final res = ref.watch(revealProvider(groupId));
    final me = ref.read(repositoryProvider).currentUserId;
    return CcScaffold(
      backdrop: BackdropTone.aurora,
      title: 'Final results',
      onBack: () => context.go('/groups'),
      body: AsyncView(res, onRetry: () => ref.invalidate(revealProvider(groupId)), builder: (r) {
        final champs = r.leaderboard.where((x) => x.rank == 1).toList();
        final myRow = r.leaderboard.where((x) => x.isMe).firstOrNull;
        final byRound = <int, List<RevealPairing>>{};
        for (final p in r.pairings) {
          (byRound[p.roundNo] ??= []).add(p);
        }
        return PageList(children: [
          const SizedBox(height: 150, child: Stack(alignment: Alignment.center, children: [
            AppLottie('grand-reveal-celebration', size: 220),
            Illustration('trophy', size: 96),
          ])),
          Center(child: Text(champs.length > 1 ? 'Christmas Champions' : 'Christmas Champion', style: AppTypography.h2)),
          const Gap(4),
          Center(child: Text(champs.map((c) => c.person.displayName).join(' & '), style: AppTypography.displayS.copyWith(color: AppColors.accentAchievement), textAlign: TextAlign.center)),
          if (champs.length > 1) Center(child: Text('Tied on ${champs.first.points} points, they share the title', style: AppTypography.bodyS.copyWith(color: AppColors.textSecondary))),
          const Gap(AppSpacing.s20),
          Podium(rows: r.leaderboard),
          const Gap(16),
          if (myRow != null)
            CcCard(tone: CardTone.elevated, child: Row(children: [
              const AppIcon('star', color: AppColors.accentGold),
              const Gap(10),
              Expanded(child: Text('You finished ${Fmt.rank(myRow.rank)} with ${myRow.points} points', style: AppTypography.titleS)),
            ])),
          const SectionHeader('Final standings'),
          for (final row in r.leaderboard) ...[LeaderboardTile(row: row, tied: r.leaderboard.where((x) => x.rank == row.rank).length > 1), const Gap(8)],
          const SectionHeader('Who was who'),
          for (final e in (byRound.entries.toList()..sort((a, b) => a.key.compareTo(b.key)))) ...[
            Eyebrow('Round ${e.key}'),
            const Gap(6),
            for (final p in e.value)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(children: [
                  CcAvatar(p.chris, size: 32, ring: p.chris.id == me ? AppColors.accentGold : null),
                  const Gap(8),
                  Expanded(child: Text.rich(TextSpan(children: [
                    TextSpan(text: p.chris.displayName, style: AppTypography.titleS),
                    TextSpan(text: ' as ', style: AppTypography.bodyS.copyWith(color: AppColors.textMuted)),
                    TextSpan(text: p.alias, style: AppTypography.secretS.copyWith(color: AppColors.textAccent, fontSize: 13)),
                    TextSpan(text: ' → ${p.child.displayName}', style: AppTypography.bodyS),
                  ]))),
                ]),
              ),
            const Gap(12),
          ],
          const Gap(12),
          CcButton('Back to My Groups', variant: BtnVariant.secondary, onPressed: () => context.go('/groups')),
          const Gap(24),
        ]);
      }),
    );
  }
}
