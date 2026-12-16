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
      // "Keep me signed in" (Login screen): when it was switched off, a cold start ends the previous session.
      if (repo.currentUserId != null && !(ref.read(prefsProvider).getBool(keepSignedInKey) ?? true)) {
        await repo.signOut();
      }
      if (!context.mounted) return;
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

/// Preference key for the Login screen's "Keep me signed in".
const keepSignedInKey = 'keep_signed_in';

/// 02 Welcome Screen (Figma 02, theme midnight): hero art, headline, three pillars, free-forever note; sticky actions.
class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key, this.from});
  final String? from;

  /// Carries a deep link (e.g. an invitation) through sign-up or sign-in.
  String _with(String path) => from == null ? path : Uri(path: path, queryParameters: {'from': from}).toString();

  @override
  Widget build(BuildContext context) => CcScaffold(
        showBack: false,
        bottom: BottomDock(children: [
          CcButton('Create account', onPressed: () => context.push(_with('/register'))),
          CcButton('I already have an account', variant: BtnVariant.ghost, onPressed: () => context.push(_with('/login'))),
        ]),
        body: ListView(padding: const EdgeInsets.only(top: 8, bottom: 24), children: [
          FadeIn(
            child: Container(
              height: 220,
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

String? _emailValidator(String? v) =>
    v != null && RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v.trim()) ? null : 'Use a valid email address, e.g. name@college.edu';
String? _passwordValidator(String? v) => v != null && v.length >= 8 ? null : 'At least 8 characters';

/// 03 Login Screen (Figma 03): back bar, small logo, headline, email + password, keep-signed-in, log in, link to sign up.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key, this.from});
  final String? from;
  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false, _show = false;
  late bool _keep = ref.read(prefsProvider).getBool(keepSignedInKey) ?? true;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(repositoryProvider).signIn(email: _email.text, password: _password.text);
      await ref.read(prefsProvider).setBool(keepSignedInKey, _keep);
      if (mounted) context.go(widget.from ?? '/groups');
    } on AppException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _forgot() async {
    if (_emailValidator(_email.text) != null) {
      setState(() => _error = 'Enter your email above, then tap “Forgot password?” again.');
      return;
    }
    await runAction(context, () => ref.read(repositoryProvider).sendPasswordReset(_email.text),
        success: 'If that email has an account, a reset link is on its way.');
  }

  @override
  Widget build(BuildContext context) => CcScaffold(
        body: Form(
          key: _form,
          child: AutofillGroup(
            child: ListView(padding: const EdgeInsets.only(top: 12, bottom: 24), children: [
              const Illustration('small', folder: 'branding', size: 48),
              const Gap(8),
              Semantics(header: true, child: const Text('Welcome back', style: AppTypography.displayS)),
              const Gap(8),
              Text('Log in to continue your mystery.', style: AppTypography.bodyL.copyWith(color: AppColors.textSecondary)),
              const Gap(20),
              if (_error != null) ...[InfoBanner('alertCircle', _error!, tone: Tone.error), const Gap(20)],
              CcTextField(label: 'College email', controller: _email, icon: 'mail', keyboard: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.email], validator: _emailValidator, textInputAction: TextInputAction.next),
              const Gap(20),
              CcTextField(
                label: 'Password',
                controller: _password,
                icon: 'lock',
                obscure: !_show,
                autofillHints: const [AutofillHints.password],
                validator: (v) => (v ?? '').isEmpty ? 'Enter your password' : null,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _submit(),
                suffix: CcIconButton(_show ? 'eyeOff' : 'eye', tooltip: _show ? 'Hide password' : 'Show password',
                    color: AppColors.textSecondary, onPressed: () => setState(() => _show = !_show)),
              ),
              const Gap(12),
              Row(children: [
                Expanded(child: CcCheckbox(value: _keep, label: 'Keep me signed in', onChanged: (v) => setState(() => _keep = v))),
                TextButton(
                  onPressed: _busy ? null : _forgot,
                  child: Text('Forgot password?', style: AppTypography.labelM.copyWith(color: AppColors.textAccent)),
                ),
              ]),
              const Gap(20),
              CcButton('Log in', loading: _busy, onPressed: _submit),
              const Gap(20),
              const OrDivider('or'),
              const Gap(20),
              Center(
                child: Semantics(
                  button: true,
                  label: 'New to CHRISMA CHRIS? Create an account',
                  excludeSemantics: true,
                  child: InkWell(
                    onTap: () => context.pushReplacement('/register'),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Text.rich(TextSpan(children: [
                        TextSpan(text: 'New to CHRISMA CHRIS? ', style: AppTypography.bodyM.copyWith(color: AppColors.textSecondary)),
                        TextSpan(text: 'Create an account', style: AppTypography.labelL.copyWith(color: AppColors.accentGold)),
                      ]), textAlign: TextAlign.center),
                    ),
                  ),
                ),
              ),
            ]),
          ),
        ),
      );
}

/// 04 Registration Screen (Figma 04): back bar "Create account", name, email, password + confirm, kindness agreement,
/// privacy note; sticky Create account (disabled until the form is valid).
class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key, this.from});
  final String? from;
  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false, _agree = false, _show = false;
  String? _error, _info;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  bool get _valid =>
      _name.text.trim().length >= 2 && _emailValidator(_email.text) == null && _passwordValidator(_password.text) == null &&
      _confirm.text == _password.text && _agree;

  Future<void> _submit() async {
    if (!_form.currentState!.validate() || !_valid) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(repositoryProvider).signUp(displayName: _name.text.trim(), email: _email.text.trim(), password: _password.text);
      if (mounted) context.go(widget.from ?? '/groups');
    } on AppException catch (e) {
      setState(() => e.code == 'confirm_email' ? _info = e.message : _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => CcScaffold(
        title: 'Create account',
        bottom: BottomDock(children: [
          CcButton('Create account', loading: _busy, onPressed: _valid ? _submit : null),
          if (!_valid)
            Text(_agree ? 'Fill in every field to continue' : 'Fill in every field and agree to continue',
                textAlign: TextAlign.center, style: AppTypography.caption.copyWith(color: AppColors.textMuted)),
        ]),
        body: Form(
          key: _form,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          onChanged: () => setState(() {}),
          child: AutofillGroup(
            child: ListView(padding: const EdgeInsets.only(top: 12, bottom: 24), children: [
              Text('Your real name appears on leaderboards. Secret names are assigned each round and can’t be chosen.',
                  style: AppTypography.bodyM.copyWith(color: AppColors.textSecondary)),
              const Gap(18),
              if (_error != null) ...[InfoBanner('alertCircle', _error!, tone: Tone.error), const Gap(18)],
              if (_info != null) ...[InfoBanner('mail', _info!), const Gap(18)],
              CcTextField(label: 'Full name', controller: _name, icon: 'profile', capitalization: TextCapitalization.words,
                  autofillHints: const [AutofillHints.name], maxLength: 40, textInputAction: TextInputAction.next,
                  validator: (v) => (v ?? '').trim().length >= 2 ? null : 'Enter at least 2 characters'),
              const Gap(18),
              CcTextField(label: 'College email', controller: _email, icon: 'mail', keyboard: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.email], validator: _emailValidator, textInputAction: TextInputAction.next),
              const Gap(18),
              CcTextField(label: 'Password', controller: _password, icon: 'lock', obscure: !_show, helper: 'At least 8 characters',
                  autofillHints: const [AutofillHints.newPassword], validator: _passwordValidator, textInputAction: TextInputAction.next,
                  suffix: CcIconButton(_show ? 'eyeOff' : 'eye', tooltip: _show ? 'Hide password' : 'Show password',
                      color: AppColors.textSecondary, onPressed: () => setState(() => _show = !_show))),
              const Gap(18),
              CcTextField(label: 'Confirm password', controller: _confirm, icon: 'lock', obscure: !_show,
                  autofillHints: const [AutofillHints.newPassword], textInputAction: TextInputAction.done,
                  validator: (v) => v == _password.text ? null : 'Passwords don’t match'),
              const Gap(12),
              CcCheckbox(value: _agree, label: 'I agree to keep tasks kind, safe and free', onChanged: (v) => setState(() => _agree = v)),
              const Gap(18),
              const InfoBanner('info', 'Email and phone numbers are never shown to other players.'),
            ]),
          ),
        ),
      );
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
