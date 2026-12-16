import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/config/env.dart';
import 'core/data/app_exception.dart';
import 'core/data/cache_store.dart';
import 'core/data/demo_game_repository.dart';
import 'core/data/game_repository.dart';
import 'core/data/secure_session_storage.dart';
import 'core/data/supabase_game_repository.dart';
import 'core/providers.dart';
import 'core/push/push_service.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_colors.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/app_typography.dart';
import 'core/widgets/basics.dart';
import 'core/widgets/buttons.dart';
import 'core/widgets/forms.dart';
import 'features/onboarding/onboarding_screens.dart';

final scaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();

/// Picks the data source. Release builds REQUIRE a configured backend and never use demo data.
Future<GameRepository?> createRepository() async {
  if (Env.hasBackend) {
    await Supabase.initialize(
      url: Env.supabaseUrl,
      publishableKey: Env.supabasePublishableKey,
      authOptions: FlutterAuthClientOptions(localStorage: SecureSessionStorage()),
    );
    CacheStore? cache;
    try {
      cache = await CacheStore.open();
    } catch (e) {
      debugPrint('Offline cache unavailable: $e');
    }
    return SupabaseGameRepository(Supabase.instance.client, cache: cache);
  }
  if (!kReleaseMode) return DemoGameRepository();
  return null;
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp, DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
  FlutterError.onError = (d) => FlutterError.presentError(d);

  final repo = await createRepository();
  if (repo == null) {
    runApp(const NotConfiguredApp());
    return;
  }
  final prefs = await SharedPreferences.getInstance();
  final firebaseReady = await PushService.initFirebase();

  runApp(ProviderScope(
    overrides: [
      repositoryProvider.overrideWithValue(repo),
      prefsProvider.overrideWithValue(prefs),
    ],
    child: ChrismaApp(enablePush: firebaseReady),
  ));
}

class ChrismaApp extends ConsumerStatefulWidget {
  const ChrismaApp({super.key, this.enablePush = false});
  final bool enablePush;
  @override
  ConsumerState<ChrismaApp> createState() => _ChrismaAppState();
}

class _ChrismaAppState extends ConsumerState<ChrismaApp> {
  PushService? _push;
  StreamSubscription<void>? _recovery;

  @override
  void initState() {
    super.initState();
    // Password-reset email link opened: ask for the new password right away.
    _recovery = ref.read(repositoryProvider).passwordRecoveries().listen((_) {
      final ctx = rootNavigatorKey.currentContext;
      if (ctx != null) unawaited(showNewPasswordDialog(ctx, ref.read(repositoryProvider)));
    });
    if (widget.enablePush) {
      _push = PushService(ref.read(repositoryProvider), ref.read(routerProvider), scaffoldMessengerKey);
      unawaited(_push!.start());
    }
  }

  @override
  void dispose() {
    unawaited(_recovery?.cancel());
    _push?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = ref.watch(reduceMotionProvider);
    return MaterialApp.router(
      title: 'CHRISMA CHRIS',
      debugShowCheckedModeBanner: false,
      scaffoldMessengerKey: scaffoldMessengerKey,
      theme: AppTheme.build(reduceMotion: reduceMotion),
      darkTheme: AppTheme.build(reduceMotion: reduceMotion),
      themeMode: ThemeMode.dark,
      routerConfig: ref.watch(routerProvider),
      locale: const Locale('en', 'IN'),
      supportedLocales: const [Locale('en', 'IN'), Locale('en')],
      localizationsDelegates: const [GlobalMaterialLocalizations.delegate, GlobalWidgetsLocalizations.delegate, GlobalCupertinoLocalizations.delegate],
      builder: (context, child) {
        // Respect the user's font size, but cap extreme scaling so layouts stay usable.
        final mq = MediaQuery.of(context);
        return MediaQuery(data: mq.copyWith(textScaler: mq.textScaler.clamp(maxScaleFactor: 1.6)), child: child!);
      },
    );
  }
}


/// "Choose a new password" after a reset link. Shown over whatever screen is open.
Future<void> showNewPasswordDialog(BuildContext context, GameRepository repo) => showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        final pw = TextEditingController();
        String? error;
        var busy = false;
        return StatefulBuilder(builder: (ctx, setS) => AlertDialog(
              backgroundColor: AppColors.surfaceDefault,
              title: const Text('Choose a new password', style: AppTypography.h3),
              content: Column(mainAxisSize: MainAxisSize.min, children: [
                CcTextField(label: 'New password', controller: pw, icon: 'lock', obscure: true, helper: 'At least 8 characters',
                    autofillHints: const [AutofillHints.newPassword]),
                if (error != null) ...[const Gap(12), Text(error!, style: AppTypography.bodyS.copyWith(color: AppColors.statusError))],
              ]),
              actions: [
                CcButton('Save password', loading: busy, onPressed: () async {
                  if (pw.text.length < 8) return setS(() => error = 'Use at least 8 characters');
                  setS(() => busy = true);
                  try {
                    await repo.updatePassword(pw.text);
                    if (ctx.mounted) Navigator.of(ctx).pop();
                  } on AppException catch (e) {
                    setS(() {
                      busy = false;
                      error = e.message;
                    });
                  }
                }),
              ],
            ));
      },
    );
