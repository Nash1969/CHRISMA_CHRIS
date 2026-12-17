import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/data/app_exception.dart';
import '../../core/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/basics.dart';
import '../../core/widgets/buttons.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/forms.dart';
import '../../core/widgets/scaffold.dart';
import '../../core/widgets/spec.dart';

/// 01 Splash Screen (Figma 01, theme aurora): logo lockup, tagline, small loader; then route by session.
class SplashScreen extends ConsumerWidget {
  const SplashScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Future<void> next() async {
      if (!context.mounted) return;
      // Only leave the splash if the app is still on it; a deep link or notification tap may already have moved on.
      final router = GoRouter.of(context);
      if (router.routerDelegate.currentConfiguration.uri.path != '/') return;
      final repo = ref.read(repositoryProvider);
      context.go(repo.currentUserId != null ? '/groups' : '/welcome');
    }

    return Scaffold(
      body: CcBackdrop(
        tone: BackdropTone.aurora,
        child: SafeArea(
          child: Column(children: [
            const Spacer(flex: 3),
            Semantics(
              header: true,
              label: 'CHRISMA CHRIS. Every round, a new mystery.',
              excludeSemantics: true,
              child: Column(children: [
                AppLottie('splash-logo', size: 168, hide: const ['Wordmark', 'Tagline'], onDone: () => Future<void>.delayed(const Duration(milliseconds: 250), next)),
                const Gap(18),
                Text('CHRISMA CHRIS', style: AppTypography.secret.copyWith(color: AppColors.accentGold, fontSize: 30)),
                const Gap(18),
                Text('Every round, a new mystery.', style: AppTypography.bodyL.copyWith(fontStyle: FontStyle.italic, color: AppColors.textPrimary)),
              ]),
            ),
            const Spacer(flex: 4),
            const SizedBox.square(dimension: 24, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.textPrimary)),
            const Gap(12),
            Text('Opening the mystery club…', style: AppTypography.caption.copyWith(color: AppColors.textSecondary)),
            const Gap(48),
          ]),
        ),
      ),
    );
  }
}

const identityWarning = kIsWeb
    ? 'Use the same browser each time. Private browsing or clearing website data can permanently remove access to your games. Your name cannot restore them.'
    : 'Uninstalling the app, clearing its data or losing this session may permanently cut off access to your groups and game history.';

Future<void> resetPlayer(BuildContext context, WidgetRef ref) async {
  final repo = ref.read(repositoryProvider);
  final ok = await confirmAction(context, title: 'Forget this player?', confirm: 'Forget player',
      body: 'This removes your local identity. It does not delete your server data. You may permanently lose access to your groups and history. Your name cannot restore them.');
  if (!ok || !context.mounted) return;
  ref.invalidate(lastGroupProvider);
  if (await runAction(context, repo.signOut) && context.mounted) context.go('/welcome');
}

class WelcomeScreen extends ConsumerStatefulWidget {
  const WelcomeScreen({super.key});
  @override
  ConsumerState<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends ConsumerState<WelcomeScreen> {
  final _name = TextEditingController();
  bool _busy = false;
  String? _error;
  bool get _valid {
    final length = _name.text.trim().runes.length;
    return length >= 2 && length <= 40;
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _play() async {
    if (_busy || !_valid) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      // Router refresh follows the authenticated UUID and validates any pending invite.
      await ref.read(repositoryProvider).startPlaying(_name.text);
    } on AppException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not connect. Check your connection and try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final locked = ref.watch(repositoryProvider).hasSavedIdentity;
    return CcScaffold(
        showBack: false,
        bottom: BottomDock(children: [
          if (_error != null) InfoBanner('alertCircle', _error!, tone: Tone.error),
          if (locked)
            CcButton('Reset local identity', variant: BtnVariant.ghost, onPressed: () => resetPlayer(context, ref))
          else
            CcButton("Let's Play", loading: _busy, onPressed: _valid && !_busy ? _play : null),
        ]),
        body: ListView(padding: const EdgeInsets.only(top: 8, bottom: 24), children: [
          FadeIn(
            child: Container(
              height: 168,
              decoration: BoxDecoration(
                color: AppColors.surfaceDefault,
                borderRadius: BorderRadius.circular(28),
                border: Border.all(color: AppColors.borderDefault),
              ),
              clipBehavior: Clip.antiAlias,
              child: const Stack(alignment: Alignment.center, children: [
                Positioned(left: 20, top: 0, child: Illustration('particles', size: 300)),
                Illustration('envelopeOpen', size: 170, semanticLabel: 'An open envelope with a secret letter'),
                Positioned(right: 16, top: 18, child: Illustration('mask', size: 120)),
              ]),
            ),
          ),
          const Gap(24),
          Text('Private Christmas mystery club'.toUpperCase(), style: AppTypography.labelS.copyWith(color: AppColors.accentGold)),
          const Gap(10),
          Semantics(header: true, child: const Text('Every round, a new mystery.', style: AppTypography.displayM)),
          const Gap(10),
          Text('Secret identities, creative challenges and a Grand Reveal — made for classmates and close friends.',
              style: AppTypography.bodyL.copyWith(color: AppColors.textSecondary)),
          const Gap(24),
          if (locked)
            const InfoBanner('alertCircle', 'Your saved player is unavailable. Check your connection and reopen the app. Only reset if you want to start over.')
          else
            CcTextField(label: 'Full name', controller: _name, icon: 'profile', enabled: !_busy,
                capitalization: TextCapitalization.words, maxLength: 40, textInputAction: TextInputAction.done,
                onChanged: (_) => setState(() {}), onSubmitted: (_) => _play(),
                helper: 'Visible to players in your group.'),
          const Gap(12),
          Text(identityWarning, style: AppTypography.bodyS.copyWith(color: AppColors.textSecondary)),
          const Gap(18),
          const IconRow(icon: 'mask', title: 'A new secret name every round', meta: 'Assigned automatically — no one can pick or change theirs'),
          const Gap(4),
          const IconRow(icon: 'mail', title: 'Send playful tasks anonymously', meta: 'Creative, safe and free challenges for your Chris Child'),
          const Gap(4),
          const IconRow(icon: 'sparkles', title: 'Unmask everyone on the final day', meta: 'Scores, guesses and the Christmas Champion revealed'),
          const Gap(24),
          const HintLine('shieldCheck', 'Free forever. No payments, gifts or purchases — ever.', color: AppColors.statusSuccess),
        ]),
      );
  }
}

/// Shown by RELEASE builds that were compiled without server configuration (never falls back to demo data).
class NotConfiguredApp extends StatelessWidget {
  const NotConfiguredApp({super.key});
  @override
  Widget build(BuildContext context) => const MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Scaffold(
          backgroundColor: AppColors.backgroundDefault,
          body: CcEmptyState(
            illustration: 'classified',
            title: 'Not connected',
            body: 'This build of CHRISMA CHRIS was made without a server address, so it cannot be used. '
                'Please install the official release from your organizer.',
          ),
        ),
      );
}
