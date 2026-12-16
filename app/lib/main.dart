import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/config/env.dart';
import 'core/data/cache_store.dart';
import 'core/data/demo_game_repository.dart';
import 'core/data/game_repository.dart';
import 'core/data/secure_session_storage.dart';
import 'core/data/supabase_game_repository.dart';
import 'core/providers.dart';
import 'core/push/push_service.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'features/onboarding/onboarding_screens.dart';

final scaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();

/// Picks the data source. Release builds REQUIRE a configured backend and never use demo data.
Future<GameRepository?> createRepository() async {
  if (Env.hasBackend) {
    await Supabase.initialize(
      url: Env.supabaseUrl,
      publishableKey: Env.supabasePublishableKey,
      authOptions: FlutterAuthClientOptions(localStorage: SecureSessionStorage(), detectSessionInUri: false),
    );
    CacheStore? cache;
    try {
      cache = await CacheStore.open();
    } catch (e) {
      debugPrint('Offline cache unavailable: $e');
    }
    final prefs = await SharedPreferences.getInstance();
    final client = Supabase.instance.client;
    if (client.auth.currentUser != null || await SecureSessionStorage().hasAccessToken()) {
      await prefs.setBool(SupabaseGameRepository.identityKey, true);
    }
    return SupabaseGameRepository(client, prefs, cache: cache);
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
  Timer? _accessTimer;
  AppLifecycleListener? _lifecycle;
  bool _checking = false;

  // Deleted rows are no longer selectable under RLS, so a filtered Realtime
  // subscription alone cannot reliably signal that a group disappeared.
  Future<void> _checkAccess() async {
    if (!mounted || _checking || WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) return;
    final router = ref.read(routerProvider);
    final repo = ref.read(repositoryProvider);
    final user = repo.currentUserId;
    if (user == null || router.routerDelegate.currentConfiguration.isEmpty) return;
    final location = router.state.uri;
    if (location.path == '/groups') {
      ref.invalidate(groupsProvider);
      return;
    }
    final parts = location.pathSegments;
    if (parts.length < 2 || parts.first != 'g') return;
    final group = parts[1];
    _checking = true;
    try {
      final accessible = await repo.groupAccessible(group);
      if (!mounted || accessible || user != repo.currentUserId) return;
      ref.invalidate(groupsProvider);
      ref.invalidate(lastGroupProvider);
      ref.invalidate(notificationsProvider);
      final current = router.state.uri.pathSegments;
      if (current.length < 2 || current.first != 'g' || current[1] != group) return;
      router.go('/groups');
      scaffoldMessengerKey.currentState?.showSnackBar(const SnackBar(content: Text('This group is no longer available.')));
    } catch (_) {
      // Offline, timeout or an expired token is not evidence of deletion.
    } finally {
      _checking = false;
    }
  }

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _checkAccess);
    _accessTimer = Timer.periodic(const Duration(seconds: 20), (_) => _checkAccess());
    if (widget.enablePush) {
      _push = PushService(ref.read(repositoryProvider), ref.read(routerProvider), scaffoldMessengerKey);
      unawaited(_push!.start());
    }
  }

  @override
  void dispose() {
    _accessTimer?.cancel();
    _lifecycle?.dispose();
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
