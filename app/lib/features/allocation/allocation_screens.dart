import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/data/models.dart';
import '../../core/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/basics.dart';
import '../../core/widgets/buttons.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/game.dart';
import '../../core/widgets/people.dart';
import '../../core/widgets/scaffold.dart';
import '../../core/widgets/spec.dart';

/// Remembers which round's allocation ceremony this device already showed, so it plays once per round.
String seenKey(String roundId) => 'seen_round_$roundId';

/// 09 New Round Transition (+ State · Loading allocation).
class RoundTransitionScreen extends ConsumerWidget {
  const RoundTransitionScreen({super.key, required this.groupId});
  final String groupId;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = ref.watch(roundViewProvider((groupId: groupId, roundId: null)));
    return Scaffold(
      body: CcBackdrop(
        tone: BackdropTone.aurora,
        ambient: true,
        child: SafeArea(
          child: view.when(
            error: (e, _) => CcErrorState(e, onRetry: () => ref.invalidate(roundViewProvider((groupId: groupId, roundId: null)))),
            loading: () => const _LoadingAllocation(),
            data: (v) {
              final r = v.round;
              if (r == null) return const _LoadingAllocation();
              // Figma 09: date eyebrow, "Round N begins", numeral ring (Lottie rays + ring, numeral drawn live), round track,
              // what-changed card; sticky "Open my envelope".
              return Column(children: [
                Expanded(
                  child: ListView(padding: const EdgeInsets.fromLTRB(20, 40, 20, 20), children: [
                    Center(child: Text(Fmt.dayTime(r.startsAt).toUpperCase(), style: AppTypography.labelS.copyWith(color: AppColors.accentMint))),
                    const Gap(20),
                    Semantics(header: true, child: Text('Round ${r.roundNo} begins', style: AppTypography.displayL, textAlign: TextAlign.center)),
                    const Gap(20),
                    Center(
                      child: SizedBox.square(
                        dimension: 220,
                        child: Stack(alignment: Alignment.center, children: [
                          const AppLottie('round-transition', size: 220, hide: ['Numeral', 'Aurora']),
                          Container(
                            width: 180, height: 180,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: AppColors.backgroundAurora.withValues(alpha: 0.6),
                              border: Border.all(color: AppColors.accentGold, width: 2),
                              boxShadow: [BoxShadow(color: AppColors.accentGold.withValues(alpha: 0.35), blurRadius: 32)],
                            ),
                            alignment: Alignment.center,
                            child: Text('${r.roundNo}', style: AppTypography.displayL.copyWith(color: AppColors.accentGold, fontSize: 96, height: 1)),
                          ),
                        ]),
                      ),
                    ),
                    const Gap(20),
                    RoundTrack(current: r.roundNo, total: v.group.roundCount),
                    const Gap(20),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      decoration: BoxDecoration(
                        color: AppColors.backgroundAurora.withValues(alpha: 0.7),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: AppColors.accentMint.withValues(alpha: 0.3)),
                      ),
                      child: Column(children: [
                        IconRow(icon: 'mask', title: 'New secret identity', color: AppColors.accentMint,
                            meta: r.roundNo > 1 ? 'Your Round ${r.roundNo - 1} name is archived' : 'Assigned at random, just for you'),
                        const IconRow(icon: 'users', title: 'New Chris Child and Chris Mom/Dad', meta: 'Assigned privately to everyone',
                            color: AppColors.accentMint),
                        if (r.roundNo > 1)
                          IconRow(icon: 'archive', title: 'Round ${r.roundNo - 1} chats are now read-only',
                              meta: 'Unfinished tasks expired at ${Fmt.time(r.startsAt)}', color: AppColors.accentMint),
                      ]),
                    ),
                  ]),
                ),
                BottomDock(children: [
                  CcButton('Open my envelope', icon: 'mailOpen', onPressed: () => context.go('/g/$groupId/identity')),
                ]),
              ]);
            },
          ),
        ),
      ),
    );
  }
}

class _LoadingAllocation extends StatelessWidget {
  const _LoadingAllocation();
  @override
  Widget build(BuildContext context) => Center(
        child: Semantics(
          liveRegion: true,
          label: 'Drawing secret pairings',
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const AppLottie('loading', size: 120, repeat: true),
            const Gap(16),
            const Text('Shuffling the secret pairings…', style: AppTypography.h3),
            const Gap(6),
            Text('Nobody, not even the organizer, can see who drew whom.',
                style: AppTypography.bodyS.copyWith(color: AppColors.textSecondary), textAlign: TextAlign.center),
          ]),
        ),
      );
}

/// 10 Secret Identity Allocation.
class SecretIdentityScreen extends ConsumerWidget {
  const SecretIdentityScreen({super.key, required this.groupId});
  final String groupId;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = ref.watch(roundViewProvider((groupId: groupId, roundId: null)));
    // Figma 10 (theme mystery, no app bar): eyebrow + h1, mask (with the secret-name shimmer), secret card, rules; sticky CTA.
    return CcScaffold(
      backdrop: BackdropTone.mystery,
      showBack: false,
      bottom: view.valueOrNull?.asChris == null
          ? null
          : BottomDock(children: [CcButton('Meet my Chris Child', icon: 'next', onPressed: () => context.go('/g/$groupId/allocation'))]),
      body: AsyncView(view, builder: (v) {
        final me = v.asChris;
        if (me == null) {
          return const CcEmptyState(illustration: 'mask', title: 'No secret name this round',
              body: 'You are not giving in this round. You can still chat and guess.');
        }
        final n = v.round?.roundNo;
        return ListView(padding: const EdgeInsets.only(top: 24, bottom: 24), children: [
          Center(child: Text('Classified · Round ${n ?? ''}'.toUpperCase(), style: AppTypography.labelS.copyWith(color: AppColors.accentGold))),
          const Gap(8),
          Semantics(header: true, child: const Text('Your secret identity', style: AppTypography.h1, textAlign: TextAlign.center)),
          const Gap(22),
          const SizedBox(
            height: 150,
            child: Stack(alignment: Alignment.center, children: [
              Illustration('mask', size: 220, semanticLabel: 'A golden mask'),
              AppLottie('secret-name-reveal', size: 220, hide: ['Name', 'Eyebrow', 'Card', 'Rule']),
            ]),
          ),
          const Gap(22),
          FadeIn(
            delay: const Duration(milliseconds: 400),
            child: SecretNameCard(alias: me.myAlias, caption: 'Your secret identity · Round ${n ?? ''}', large: true),
          ),
          const Gap(22),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: AppColors.surfaceMystery, borderRadius: BorderRadius.circular(16)),
            child: Column(children: [
              const HintLine('lock', 'Assigned at random — it can’t be changed or chosen.'),
              const Gap(10),
              const HintLine('eyeOff', 'Your Chris Child sees only this name until an authorized reveal.'),
              if ((n ?? 1) > 1) ...[
                const Gap(10),
                HintLine('archive', 'Your Round ${n! - 1} name is now archived with its chats.'),
              ],
            ]),
          ),
        ]);
      }),
    );
  }
}

/// 11 Chris Child Allocation.
class ChildAllocationScreen extends ConsumerWidget {
  const ChildAllocationScreen({super.key, required this.groupId});
  final String groupId;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = ref.watch(roundViewProvider((groupId: groupId, roundId: null)));
    return CcScaffold(
      backdrop: BackdropTone.aurora,
      title: 'Your Chris Child',
      onBack: () => context.go('/g/$groupId'),
      body: AsyncView(view, builder: (v) {
        final me = v.asChris;
        if (me == null) return const SizedBox.shrink();
        return Column(children: [
          const Spacer(),
          SizedBox(
            height: 220,
            child: Stack(alignment: Alignment.center, children: [
              const AppLottie('child-allocation', size: 220),
              FadeIn(delay: const Duration(milliseconds: 900), child: CcAvatar(me.child, size: 112, ring: AppColors.accentGold)),
            ]),
          ),
          const Gap(12),
          Text('This round you are the secret Chris of', style: AppTypography.bodyL.copyWith(color: AppColors.textSecondary)),
          const Gap(6),
          FadeIn(delay: const Duration(milliseconds: 1100), child: Text(me.child.displayName, style: AppTypography.displayS, textAlign: TextAlign.center)),
          const Gap(16),
          Text('Send kind, fun challenges and chat as ${me.myAlias}. Don’t give yourself away!',
              style: AppTypography.bodyM.copyWith(color: AppColors.textSecondary), textAlign: TextAlign.center),
          const Spacer(),
          CcButton('Send a first task', icon: 'sparkles', onPressed: () async {
            if (v.round != null) await (await SharedPreferences.getInstance()).setBool(seenKey(v.round!.id), true);
            if (context.mounted) context.go('/g/$groupId/tasks/new');
          }),
          const Gap(8),
          CcButton('Go to home', variant: BtnVariant.ghost, onPressed: () async {
            if (v.round != null) await (await SharedPreferences.getInstance()).setBool(seenKey(v.round!.id), true);
            if (context.mounted) context.go('/g/$groupId');
          }),
          const Gap(16),
        ]);
      }),
    );
  }
}

/// Shared helper: is this person me?
bool isMe(WidgetRef ref, Person p) => ref.read(repositoryProvider).currentUserId == p.id;
