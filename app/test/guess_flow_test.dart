import 'dart:async';

// Guess Who regression tests: one submission, one navigation, one result, one seal animation, safe Back, retries,
// restored state and no early disclosure. Fictional demo data only.
import 'package:chrisma_chris/core/data/app_exception.dart';
import 'package:chrisma_chris/core/data/demo_game_repository.dart';
import 'package:chrisma_chris/core/providers.dart';
import 'package:chrisma_chris/features/guess/guess_screens.dart';
import 'package:chrisma_chris/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:chrisma_chris/core/router/app_router.dart';

import 'test_app.dart';

/// Demo backend that counts calls and can fail like a flaky network.
class FlakyRepo extends DemoGameRepository {
  FlakyRepo({super.latency, this.failFirst = false, this.commitThenFail = false});
  bool failFirst, commitThenFail;
  int calls = 0;
  @override
  Future<({int attemptNo, int attemptsLeft})> submitGuess(String rid, String guessedUserId, {int attempt = 1}) async {
    calls++;
    if (failFirst && calls == 1) {
      await Future<void>.delayed(const Duration(milliseconds: 300));
      throw const AppException('network');
    }
    final r = await super.submitGuess(rid, guessedUserId, attempt: attempt);
    if (commitThenFail && calls == 1) throw const AppException('network'); // the server committed, the reply was lost
    return r;
  }
}

Future<(GoRouter, FlakyRepo, List<String>)> boot(WidgetTester tester, FlakyRepo repo, {bool reduceMotion = false}) async {
  SharedPreferences.setMockInitialValues({
    'reduce_motion': reduceMotion,
    for (var i = 1; i <= 9; i++) 'seen_round_${DemoGameRepository.roundId(i)}': true,
  });
  final sp = await SharedPreferences.getInstance();
  tester.view.physicalSize = const Size(390, 844) * 3;
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final container = ProviderContainer(overrides: [
    repositoryProvider.overrideWithValue(repo),
    prefsProvider.overrideWithValue(sp),
    connectivityProvider.overrideWith((ref) => Stream.value(true)),
  ]);
  addTearDown(container.dispose);
  await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const ChrismaApp()));
  final router = container.read(routerProvider);
  final trail = <String>[];
  router.routerDelegate.addListener(() => trail.add(router.state.uri.toString()));
  await go(tester, router, '/g/$gid');
  return (router, repo, trail);
}

String path(GoRouter r) => r.state.uri.path;

Future<void> openConfirm(WidgetTester tester, GoRouter router) async {
  unawaited(router.push<void>('/g/$gid/guess'));
  await settle(tester, frames: 50);
  await tester.tap(find.text('Aarav Menon'));
  await tester.pump();
  await tester.tap(find.text('Continue'));
  await settle(tester, frames: 26);
  expect(find.text('Seal my guess'), findsOneWidget);
}

/// Pumps [seconds] more and returns how many navigations happened meanwhile (must be 0 once settled).
Future<int> navigationsDuring(WidgetTester tester, List<String> trail, {int seconds = 3}) async {
  final before = trail.length;
  for (var i = 0; i < seconds * 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  return trail.length - before;
}

void main() {
  testWidgets('seal: one request, one navigation, one result, one seal, no disclosure', (tester) async {
    final (router, repo, trail) = await boot(tester, FlakyRepo());
    await openConfirm(tester, router);
    final start = trail.length;
    await tester.tap(find.text('Seal my guess'));
    await settle(tester, frames: 20);
    expect(repo.calls, 1);
    expect(path(router), '/g/$gid/guess/result');
    final moves = <String>[];
    for (final u in trail.sublist(start)) {
      if (moves.isEmpty || moves.last != u) moves.add(u);
    }
    expect(moves.length, 1, reason: 'navigated to the result exactly once: $moves');
    expect(moves.single, contains('/guess/result'));
    expect(await navigationsDuring(tester, trail), 0, reason: 'no navigation loop after the result is shown');
    expect(find.byType(GuessResultScreen, skipOffstage: false), findsOneWidget);
    expect(find.text('SEALED', skipOffstage: false), findsOneWidget);
    expect(find.text('Guess sealed', skipOffstage: false), findsOneWidget);
    expect(find.text('Back', skipOffstage: false), findsOneWidget);
    expect(find.descendant(of: find.byType(GuessResultScreen), matching: find.byType(TweenAnimationBuilder<double>)), findsOneWidget,
        reason: 'one seal animation');
    for (final hidden in ['CORRECT', 'NOT QUITE', 'You guessed it!', 'Good try!']) {
      expect(find.text(hidden, skipOffstage: false), findsNothing);
    }
  });

  testWidgets('repeated taps and rebuilds during a slow submission send one request', (tester) async {
    final (router, repo, trail) = await boot(tester, FlakyRepo(latency: const Duration(seconds: 3)));
    await openConfirm(tester, router);
    await tester.tap(find.text('Seal my guess'));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 40));
      await tester.tap(find.byType(GuessConfirmScreen), warnIfMissed: false);
      final seal = find.text('Seal my guess');
      if (seal.evaluate().isNotEmpty) await tester.tap(seal, warnIfMissed: false);
    }
    // Still waiting for the server: no result yet, the button shows progress and the screen stays.
    expect(path(router), '/g/$gid/guess/confirm');
    expect(find.byType(CircularProgressIndicator), findsWidgets);
    await settle(tester, frames: 40);
    expect(repo.calls, 1);
    expect(path(router), '/g/$gid/guess/result');
    expect(find.byType(GuessResultScreen, skipOffstage: false), findsOneWidget);
    expect(await navigationsDuring(tester, trail), 0);
  });

  testWidgets('a lost reply after the server committed is confirmed by reading back, not resent', (tester) async {
    final (router, repo, _) = await boot(tester, FlakyRepo(commitThenFail: true));
    await openConfirm(tester, router);
    await tester.tap(find.text('Seal my guess'));
    await settle(tester, frames: 30);
    expect(repo.calls, 1);
    expect(path(router), '/g/$gid/guess/result');
    expect(find.text('SEALED', skipOffstage: false), findsOneWidget);
  });

  testWidgets('a failed submission stays on the confirmation with a retry, then seals once', (tester) async {
    final (router, repo, _) = await boot(tester, FlakyRepo(failFirst: true));
    await openConfirm(tester, router);
    await tester.tap(find.text('Seal my guess'));
    await settle(tester, frames: 20);
    expect(path(router), '/g/$gid/guess/confirm', reason: 'never shows success before the server confirms');
    expect(find.textContaining('Could not confirm your guess'), findsOneWidget);
    await tester.tap(find.text('Seal my guess'));
    await settle(tester, frames: 20);
    expect(repo.calls, 2);
    expect(path(router), '/g/$gid/guess/result');
    expect(find.byType(GuessResultScreen, skipOffstage: false), findsOneWidget);
  });

  testWidgets('system Back: confirmation returns to the picker, the result returns to the game', (tester) async {
    final (router, _, _) = await boot(tester, FlakyRepo());
    await openConfirm(tester, router);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(path(router), '/g/$gid/guess');
    await tester.tap(find.text('Aarav Menon'));
    await tester.pump();
    await tester.tap(find.text('Continue'));
    await settle(tester);
    await tester.tap(find.text('Seal my guess'));
    await settle(tester, frames: 20);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(path(router), '/g/$gid');
    expect(find.byType(GuessResultScreen, skipOffstage: false), findsNothing);
  });

  testWidgets('Back is ignored while a guess is being sealed', (tester) async {
    final (router, repo, _) = await boot(tester, FlakyRepo(latency: const Duration(seconds: 2)));
    await openConfirm(tester, router);
    await tester.tap(find.text('Seal my guess'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(milliseconds: 100));
    expect(path(router), '/g/$gid/guess/confirm');
    await settle(tester, frames: 30);
    expect(repo.calls, 1);
    expect(path(router), '/g/$gid/guess/result');
  });

  testWidgets('after a restart the sealed guess is shown without a new attempt or navigation', (tester) async {
    final repo = FlakyRepo();
    await tester.runAsync(() => repo.submitGuess(DemoGameRepository.roundId(4), 'p2'));
    final (router, _, trail) = await boot(tester, repo);
    unawaited(router.push<void>('/g/$gid/guess'));
    await settle(tester);
    final start = trail.length;
    expect(await navigationsDuring(tester, trail), 0);
    expect(trail.length, start);
    expect(find.byType(GuessResultScreen), findsOneWidget);
    expect(find.text('Result pending'), findsOneWidget);
    expect(find.text('Seal my guess'), findsNothing);
    expect(find.text('Continue'), findsNothing);
    expect(repo.calls, 1);
  });

  testWidgets('reduced motion: the seal appears without animating', (tester) async {
    final (router, _, _) = await boot(tester, FlakyRepo(), reduceMotion: true);
    await openConfirm(tester, router);
    await tester.tap(find.text('Seal my guess'));
    await settle(tester, frames: 20);
    expect(find.text('SEALED'), findsOneWidget);
    expect(find.descendant(of: find.byType(GuessResultScreen), matching: find.byType(TweenAnimationBuilder<double>)), findsNothing);
  });
}
