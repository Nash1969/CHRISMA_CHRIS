import 'package:chrisma_chris/core/data/demo_game_repository.dart';
import 'package:chrisma_chris/core/providers.dart';
import 'package:chrisma_chris/core/router/app_router.dart';
import 'package:chrisma_chris/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Boots the real app on fictional demo data with reduced motion (deterministic frames for tests and screenshots).
Future<(ProviderContainer, GoRouter, DemoGameRepository)> pumpApp(WidgetTester tester,
    {DemoScenario scenario = DemoScenario.active, Size? size = const Size(390, 844), Map<String, Object> prefs = const {},
    Duration latency = const Duration(milliseconds: 250)}) async {
  SharedPreferences.setMockInitialValues({
    'reduce_motion': true,
    // The allocation ceremony has been seen for every demo round (so Home doesn't redirect).
    for (var i = 1; i <= 9; i++) 'seen_round_${DemoGameRepository.roundId(i)}': true,
    ...prefs,
  });
  final sp = await SharedPreferences.getInstance();
  final repo = DemoGameRepository(scenario: scenario, latency: latency);
  if (size != null) {
    tester.view.physicalSize = size * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
  }
  final container = ProviderContainer(overrides: [
    repositoryProvider.overrideWithValue(repo),
    prefsProvider.overrideWithValue(sp),
    connectivityProvider.overrideWith((ref) => Stream.value(scenario != DemoScenario.offline)),
  ]);
  addTearDown(container.dispose);
  await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const ChrismaApp()));
  final router = container.read(routerProvider);
  return (container, router, repo);
}

/// Lets futures resolve and frames render without waiting for endless animations to stop.
Future<void> settle(WidgetTester tester, {int frames = 12}) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 150));
  }
}

Future<void> go(WidgetTester tester, GoRouter router, String path) async {
  router.go(path);
  await settle(tester);
}

const gid = DemoGameRepository.groupId;

Widget host(Widget child) => MaterialApp(home: Scaffold(body: child));
