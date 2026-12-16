import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/data/models.dart';
import '../../core/data/app_exception.dart';
import '../../core/theme/app_theme_extensions.dart';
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
    final current = view.valueOrNull;
    final child = current?.asChild;
    // Rendering restored state must never mutate the navigator, including while offstage.
    if (child != null && (child.revealed || child.guess.attemptsLeft == 0 ||
        !child.guess.enabled || current!.group.status != GroupStatus.active)) {
      return GuessResultScreen(groupId: widget.groupId, roundId: widget.roundId);
    }
    return CcScaffold(
      title: 'Guess Who',
      backdrop: BackdropTone.mystery,
      body: AsyncView(view, builder: (v) {
        final c = v.asChild;
        final r = v.round;
        if (c == null || r == null) {
          return const CcEmptyState(illustration: 'mask', title: 'Nobody to guess', body: 'You don’t have a Chris in this round.');
        }
        final members = ref.watch(roundMembersProvider(r.id));
        final me = ref.read(repositoryProvider).currentUserId;
        return LayoutBuilder(builder: (context, constraints) => SingleChildScrollView(
          child: SizedBox(height: constraints.maxHeight.clamp(610.0 * MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.4), double.infinity).toDouble(),
          child: Column(children: [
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
                : () => context.pushReplacement('/g/${widget.groupId}/guess/confirm?round=${r.id}&user=$_picked')),
          ),
        ]))));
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
  bool _leaving = false;
  int? _attempt;
  String? _error;

  void _choose() {
    if (_busy || _leaving) return;
    _leaving = true;
    context.pushReplacement('/g/${widget.groupId}/guess?round=${widget.roundId}');
  }

  Future<void> _seal(int attempt) async {
    if (_busy || _leaving) return;
    final repo = ref.read(repositoryProvider);
    final key = _key(widget.groupId, widget.roundId);
    _attempt ??= attempt;
    setState(() {
      _busy = true;
      _error = null;
    });
    var fresh = false;
    try {
      await repo.submitGuess(widget.roundId, widget.userId, attempt: _attempt!);
      fresh = true;
    } catch (error) {
      // A timeout can happen after the transaction commits. Read back before offering a retry.
      try {
        final now = await repo.roundView(widget.groupId, roundId: widget.roundId)
            .timeout(const Duration(seconds: 8));
        if (now.fromCache || (now.asChild?.guess.attemptsUsed ?? 0) < _attempt!) rethrow;
      } catch (_) {
        if (mounted) {
          setState(() {
            _busy = false;
            _error = error is AppException && !error.isNetwork
                ? error.message : 'Could not confirm your guess. Check your connection, then try again.';
          });
        }
        return;
      }
    }
    if (!mounted || _leaving) return;
    _leaving = true;
    ref.invalidate(roundViewProvider(key));
    ref.invalidate(roundViewProvider(_key(widget.groupId, null)));
    if (ModalRoute.of(context)?.isCurrent != true) return;
    context.pushReplacement('/g/${widget.groupId}/guess/result?round=${widget.roundId}&fresh=${fresh ? 1 : 0}');
  }

  @override
  Widget build(BuildContext context) {
    final members = ref.watch(roundMembersProvider(widget.roundId));
    final key = _key(widget.groupId, widget.roundId);
    final view = ref.watch(roundViewProvider(key));
    final p = members.valueOrNull?.where((x) => x.id == widget.userId).firstOrNull;
    final child = view.valueOrNull?.asChild;
    if (!_busy && child != null && (child.revealed || child.guess.attemptsLeft == 0)) {
      return GuessResultScreen(groupId: widget.groupId, roundId: widget.roundId);
    }
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (popped, _) { if (!popped) _choose(); },
      child: CcScaffold(
      title: 'Confirm your guess',
      backdrop: BackdropTone.mystery,
      onBack: _choose,
      body: members.hasError || view.hasError
          ? CcErrorState(members.error ?? view.error!, onRetry: () {
              ref.invalidate(roundMembersProvider(widget.roundId));
              ref.invalidate(roundViewProvider(key));
            })
          : members.isLoading || view.isLoading
          ? const SkeletonList(count: 2)
          : p == null || child == null
          ? const CcEmptyState(illustration: 'mask', title: 'Player unavailable', body: 'Return to the game and check this round.')
          : _CenteredPage(children: [
              const Illustration('envelopeSealed', size: 108),
              const Gap(8),
              Text('You think your Chris is', style: AppTypography.bodyL.copyWith(color: AppColors.textSecondary)),
              const Gap(12),
              CcAvatar(p, size: 88, ring: AppColors.focusRing),
              const Gap(10),
              Text(p.displayName, style: AppTypography.h1, textAlign: TextAlign.center),
              Text('behind \u201c${child.chrisAlias}\u201d', textAlign: TextAlign.center, style: AppTypography.secretS.copyWith(color: AppColors.textAccent)),
              const Gap(16),
              const CcBanner(BannerKind.info, 'Your guess stays sealed until your Chris is revealed. A correct final guess earns points then.'),
              if (_error != null) ...[const Gap(12), CcBanner(BannerKind.error, _error!)],
              const Gap(20),
              CcButton('Seal my guess', icon: 'lock', loading: _busy,
                  onPressed: _busy ? null : () => _seal(child.guess.attemptsUsed + 1)),
              const Gap(8),
              CcButton('Choose someone else', variant: BtnVariant.ghost, onPressed: _busy ? null : _choose),
            ]),
    ));
  }
}

class _CenteredPage extends StatelessWidget {
  const _CenteredPage({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (_, box) => SingleChildScrollView(
    child: ConstrainedBox(constraints: BoxConstraints(minHeight: box.maxHeight, minWidth: box.maxWidth),
      child: Padding(padding: const EdgeInsets.symmetric(vertical: 16),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: children))),
  ));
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
      showBack: false,
      backdrop: BackdropTone.mystery,
      body: AsyncView(view, onRetry: () => ref.invalidate(roundViewProvider(_key(groupId, roundId))), builder: (v) {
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
            seal: fresh,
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
  const _Result({this.seal = false, this.lottie, this.illustration, this.stamp, required this.title, required this.body, this.person, this.action, this.onAction});
  final bool seal;
  final String? lottie, illustration, action;
  final Widget? stamp;
  final String title, body;
  final Person? person;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) => _CenteredPage(children: [
        if (lottie != null) AppLottie(lottie!, size: 200) else if (illustration != null) Illustration(illustration!, size: 140),
        if (person != null) ...[const Gap(8), CcAvatar(person!, size: 88, ring: AppColors.accentMint)],
        if (stamp != null) ...[
          const Gap(16),
          if (seal && !context.reduceMotion)
            TweenAnimationBuilder<double>(tween: Tween(begin: 1.25, end: 1), duration: const Duration(milliseconds: 360),
              curve: Curves.easeOutBack, child: stamp,
              builder: (_, value, child) => Transform.scale(scale: value, child: child))
          else stamp!,
        ],
        const Gap(16),
        Semantics(header: true, liveRegion: true, child: Text(title, style: AppTypography.displayS, textAlign: TextAlign.center)),
        const Gap(8),
        Text(body, style: AppTypography.bodyL.copyWith(color: AppColors.textSecondary), textAlign: TextAlign.center),
        const Gap(24),
        if (action != null) CcButton(action!, onPressed: onAction),
        const Gap(8),
        CcButton('Back', variant: BtnVariant.ghost, onPressed: () {
          final router = GoRouter.of(context);
          if (router.canPop()) {
            router.pop();
          } else {
            router.go('/g/${GoRouterState.of(context).pathParameters['gid']}');
          }
        }),
        const Gap(16),
      ]);
}
