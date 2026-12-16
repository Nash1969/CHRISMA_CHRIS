import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/data/models.dart';
import '../../core/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/basics.dart';
import '../../core/widgets/buttons.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/game.dart';
import '../../core/widgets/people.dart';
import '../../core/widgets/scaffold.dart';

RoundKey _key(String gid, String? rid) => (groupId: gid, roundId: rid);

/// 26 Guess Your Chris Mom/Dad.
class GuessScreen extends ConsumerStatefulWidget {
  const GuessScreen({super.key, required this.groupId, this.roundId});
  final String groupId;
  final String? roundId;
  @override
  ConsumerState<GuessScreen> createState() => _GuessScreenState();
}

class _GuessScreenState extends ConsumerState<GuessScreen> {
  String? _picked;
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final view = ref.watch(roundViewProvider(_key(widget.groupId, widget.roundId)));
    return CcScaffold(
      title: 'Guess Who',
      backdrop: BackdropTone.mystery,
      body: AsyncView(view, builder: (v) {
        final c = v.asChild;
        final r = v.round;
        if (c == null || r == null) {
          return const CcEmptyState(illustration: 'mask', title: 'Nobody to guess', body: 'You don’t have a Chris in this round.');
        }
        if (c.revealed || c.guess.attemptsLeft == 0 || !c.guess.enabled || v.group.status != GroupStatus.active) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (context.mounted) context.pushReplacement('/g/${widget.groupId}/guess/result?round=${r.id}');
          });
          return const SkeletonList(count: 2);
        }
        final members = ref.watch(roundMembersProvider(r.id));
        final me = ref.read(repositoryProvider).currentUserId;
        return Column(children: [
          const Gap(8),
          SecretNameCard(alias: c.chrisAlias, caption: 'Who is your Round ${r.roundNo} Chris?'),
          const Gap(12),
          Text('Your guess stays sealed until this Chris is revealed. ${c.guess.attemptsLeft} ${c.guess.attemptsLeft == 1 ? 'guess' : 'guesses'} left; only your last one counts.',
              style: AppTypography.bodyS.copyWith(color: AppColors.textSecondary)),
          const Gap(12),
          TextField(onChanged: (s) => setState(() => _q = s.toLowerCase()),
              decoration: const InputDecoration(hintText: 'Search players',
                  prefixIcon: Padding(padding: EdgeInsets.all(14), child: AppIcon('search', size: 18, color: AppColors.textMuted)))),
          const Gap(8),
          Expanded(
            child: AsyncView(members, builder: (people) {
              final list = people.where((p) => p.id != me && (_q.isEmpty || p.displayName.toLowerCase().contains(_q))).toList();
              return ListView.separated(
                itemCount: list.length,
                separatorBuilder: (_, __) => const Gap(4),
                itemBuilder: (_, i) => PersonTile(
                  person: list[i],
                  selected: _picked == list[i].id,
                  onTap: () => setState(() => _picked = list[i].id),
                  trailing: _picked == list[i].id ? const AppIcon('circleCheck', color: AppColors.focusRing) : null,
                ),
              );
            }),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.s12),
            child: CcButton('Continue', icon: 'fingerprint', onPressed: _picked == null
                ? null
                : () => context.push('/g/${widget.groupId}/guess/confirm?round=${r.id}&user=$_picked')),
          ),
        ]);
      }),
    );
  }
}

/// 27 Guess Confirmation.
class GuessConfirmScreen extends ConsumerStatefulWidget {
  const GuessConfirmScreen({super.key, required this.groupId, required this.roundId, required this.userId});
  final String groupId, roundId, userId;
  @override
  ConsumerState<GuessConfirmScreen> createState() => _GuessConfirmScreenState();
}

class _GuessConfirmScreenState extends ConsumerState<GuessConfirmScreen> {
  bool _busy = false;
  @override
  Widget build(BuildContext context) {
    final people = ref.watch(roundMembersProvider(widget.roundId)).valueOrNull;
    final p = people?.where((x) => x.id == widget.userId).firstOrNull;
    final v = ref.watch(roundViewProvider(_key(widget.groupId, null))).valueOrNull;
    return CcScaffold(
      title: 'Confirm your guess',
      backdrop: BackdropTone.mystery,
      body: p == null
          ? const SkeletonList(count: 2)
          : Column(children: [
              const Spacer(),
              const AppLottie('guess-stamp', size: 160),
              const Gap(8),
              Text('You think your Chris is', style: AppTypography.bodyL.copyWith(color: AppColors.textSecondary)),
              const Gap(12),
              CcAvatar(p, size: 96, ring: AppColors.focusRing),
              const Gap(10),
              Text(p.displayName, style: AppTypography.h1),
              if (v?.asChild != null) Text('behind “${v!.asChild!.chrisAlias}”', style: AppTypography.secretS.copyWith(color: AppColors.textAccent)),
              const Gap(16),
              const CcBanner(BannerKind.info, 'You won’t see if you’re right until the Chris is revealed. A correct final guess earns points then.'),
              const Spacer(),
              CcButton('Seal my guess', icon: 'lock', loading: _busy, onPressed: () async {
                setState(() => _busy = true);
                final ok = await runAction(context, () => ref.read(repositoryProvider).submitGuess(widget.roundId, widget.userId));
                if (mounted) setState(() => _busy = false);
                if (ok && context.mounted) {
                  ref.invalidate(roundViewProvider(_key(widget.groupId, null)));
                  context.pushReplacement('/g/${widget.groupId}/guess/result?round=${widget.roundId}&fresh=1');
                }
              }),
              const Gap(8),
              CcButton('Choose someone else', variant: BtnVariant.ghost, onPressed: () => context.pop()),
              const Gap(16),
            ]),
    );
  }
}

/// 28 Guess Result (+ States · Guess available, locked, pending result, correct, incorrect, deadline expired, already revealed).
class GuessResultScreen extends ConsumerWidget {
  const GuessResultScreen({super.key, required this.groupId, this.roundId, this.fresh = false});
  final String groupId;
  final String? roundId;
  final bool fresh;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = ref.watch(roundViewProvider(_key(groupId, roundId)));
    return CcScaffold(
      title: 'Guess Who',
      backdrop: BackdropTone.mystery,
      body: AsyncView(view, builder: (v) {
        final c = v.asChild;
        if (c == null) return const CcEmptyState(illustration: 'mask', title: 'Nobody to guess', body: 'You don’t have a Chris in this round.');
        final g = c.guess;
        final people = v.round == null ? null : ref.watch(roundMembersProvider(v.round!.id)).valueOrNull;
        final guessed = people?.where((p) => p.id == g.guessedUserId).firstOrNull;
        final active = v.group.status == GroupStatus.active;

        // Correct / incorrect: only ever known after the reveal.
        if (c.revealed && g.isCorrect != null) {
          final right = g.isCorrect!;
          return _Result(
            lottie: right ? 'correct-guess' : 'incorrect-guess',
            stamp: Stamp(right ? 'Correct' : 'Not quite', color: right ? AppColors.statusSuccess : AppColors.statusError),
            title: right ? 'You guessed it!' : 'Good try!',
            body: right
                ? '${c.chris?.displayName ?? 'Your Chris'} was ${c.chrisAlias}. +${v.settings.pointsGuess} points.'
                : 'You guessed ${guessed?.displayName ?? 'someone else'}, but ${c.chrisAlias} was ${c.chris?.displayName ?? 'someone else'}.',
            person: c.chris,
          );
        }
        if (c.revealed) {
          return _Result(
            lottie: 'identity-reveal',
            title: 'Identity already revealed',
            body: '${c.chrisAlias} was ${c.chris?.displayName ?? 'revealed'}. ${g.attemptsUsed == 0 ? 'You didn’t make a guess this round.' : ''}',
            person: c.chris,
          );
        }
        if (g.attemptsUsed > 0) {
          return _Result(
            lottie: fresh ? 'guess-stamp' : null,
            illustration: 'envelopeSealed',
            stamp: const Stamp('Sealed', color: AppColors.accentGold),
            title: fresh ? 'Guess sealed' : 'Result pending',
            body: 'You guessed ${guessed?.displayName ?? 'a player'} for ${c.chrisAlias}. You’ll find out at the reveal.',
            action: g.attemptsLeft > 0 && active ? 'Change my guess (${g.attemptsLeft} left)' : null,
            onAction: () => context.pushReplacement('/g/$groupId/guess${roundId == null ? '' : '?round=$roundId'}'),
          );
        }
        if (!g.enabled) {
          return const _Result(illustration: 'classified', title: 'Guessing is off', body: 'The organizer turned off guessing for this game.');
        }
        if (!active) {
          return const _Result(illustration: 'clock', title: 'Guessing has closed',
              body: 'The deadline for guesses has passed. Everything will be revealed at the Grand Reveal.');
        }
        return _Result(
          illustration: 'fingerprint',
          title: 'Make your guess',
          body: 'Who is ${c.chrisAlias}? You have ${g.attemptsLeft} ${g.attemptsLeft == 1 ? 'guess' : 'guesses'}.',
          action: 'Guess now',
          onAction: () => context.pushReplacement('/g/$groupId/guess${roundId == null ? '' : '?round=$roundId'}'),
        );
      }),
    );
  }
}

class _Result extends StatelessWidget {
  const _Result({this.lottie, this.illustration, this.stamp, required this.title, required this.body, this.person, this.action, this.onAction});
  final String? lottie, illustration, action;
  final Widget? stamp;
  final String title, body;
  final Person? person;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) => Column(children: [
        const Spacer(),
        if (lottie != null) AppLottie(lottie!, size: 200) else if (illustration != null) Illustration(illustration!, size: 140),
        if (person != null) ...[const Gap(8), CcAvatar(person!, size: 88, ring: AppColors.accentMint)],
        if (stamp != null) ...[const Gap(16), stamp!],
        const Gap(16),
        Semantics(header: true, liveRegion: true, child: Text(title, style: AppTypography.displayS, textAlign: TextAlign.center)),
        const Gap(8),
        Text(body, style: AppTypography.bodyL.copyWith(color: AppColors.textSecondary), textAlign: TextAlign.center),
        const Spacer(),
        if (action != null) CcButton(action!, onPressed: onAction),
        const Gap(8),
        CcButton('Back', variant: BtnVariant.ghost, onPressed: () => Navigator.of(context).maybePop()),
        const Gap(16),
      ]);
}
