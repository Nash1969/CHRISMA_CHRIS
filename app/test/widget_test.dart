import 'package:chrisma_chris/core/data/demo_game_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_app.dart';

void main() {
  testWidgets('My Groups lists the demo groups with a demo-data banner', (tester) async {
    final (_, router, _) = await pumpApp(tester);
    await go(tester, router, '/groups');
    expect(find.text('My Groups'), findsOneWidget);
    expect(find.text('CSE Final Year Winter Mystery'), findsOneWidget);
    expect(find.textContaining('Demo data'), findsOneWidget);
  });

  testWidgets('Empty groups state offers join and create', (tester) async {
    final (_, router, _) = await pumpApp(tester, scenario: DemoScenario.empty);
    await go(tester, router, '/groups');
    expect(find.text('No groups yet'), findsOneWidget);
    expect(find.text('Join with a code'), findsOneWidget);
  });

  testWidgets('Home shows the Chris only by secret name', (tester) async {
    final (_, router, _) = await pumpApp(tester);
    await go(tester, router, '/g/$gid');
    expect(find.text('Frosted Raven'), findsWidgets);
    expect(find.text('Arjun Prakash'), findsNothing, reason: 'the current Chris must stay hidden');
    expect(find.text('Karthik Subramanian'), findsOneWidget, reason: 'your own child is known to you');
  });

  testWidgets('Accepting a task moves it to In progress', (tester) async {
    final (_, router, _) = await pumpApp(tester);
    await go(tester, router, '/g/$gid/tasks/t1');
    expect(find.text('Accept task'), findsOneWidget);
    await tester.tap(find.text('Accept task'));
    await settle(tester);
    expect(find.text('In progress'), findsWidgets);
  });

  testWidgets('Guess result stays sealed before the reveal', (tester) async {
    final (_, router, _) = await pumpApp(tester, scenario: DemoScenario.noGuessesLeft);
    await go(tester, router, '/g/$gid/guess/result');
    expect(find.text('SEALED'), findsOneWidget);
    expect(find.text('CORRECT'), findsNothing);
  });

  testWidgets('Non-organizers get Permission denied on admin', (tester) async {
    final (_, router, _) = await pumpApp(tester);
    await go(tester, router, '/g/$gid/admin');
    expect(find.text('Permission denied'), findsOneWidget);
  });

  testWidgets('Offline scenario shows the offline banner and error state', (tester) async {
    final (_, router, _) = await pumpApp(tester, scenario: DemoScenario.offline);
    await go(tester, router, '/groups');
    expect(find.textContaining("You're offline"), findsWidgets);
  });

  testWidgets('Signed-out users are sent to Welcome', (tester) async {
    final (_, router, repo) = await pumpApp(tester);
    await repo.signOut();
    await go(tester, router, '/g/$gid');
    expect(find.text("Let's Play"), findsOneWidget);
    expect(find.text('Create account'), findsNothing);
    expect(find.byType(TextField), findsOneWidget);
  });

  testWidgets('Name only starts play and returns to My Groups', (tester) async {
    final (_, router, repo) = await pumpApp(tester);
    await repo.signOut();
    await go(tester, router, '/welcome');
    await tester.enterText(find.byType(TextField), '  Winter Player  ');
    await tester.pump();
    await tester.tap(find.text("Let's Play"));
    await settle(tester);
    expect(repo.currentUserId, isNotNull);
    expect(find.text('My Groups'), findsOneWidget);
    await tester.tap(find.byTooltip('Profile'));
    await settle(tester);
    expect(find.text('Winter Player'), findsOneWidget);
    await tester.ensureVisible(find.text('Reset local identity'));
    await tester.tap(find.text('Reset local identity'));
    await settle(tester);
    expect(find.text('Forget this player?'), findsOneWidget);
    expect(repo.currentUserId, isNotNull);
    await tester.tap(find.text('Forget player'));
    await settle(tester);
    expect(repo.currentUserId, isNull);
    expect(find.text("Let's Play"), findsOneWidget);
  });

  testWidgets('Tablet layout uses a navigation rail', (tester) async {
    final (_, router, _) = await pumpApp(tester, size: const Size(1024, 768));
    await go(tester, router, '/g/$gid');
    expect(find.byType(NavigationRail), findsOneWidget);
  });

  testWidgets('Large text (1.6x) keeps the home screen usable', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final (_, router, _) = await pumpApp(tester, size: const Size(360, 800));
    await go(tester, router, '/g/$gid');
    expect(tester.takeException(), isNull);
  });
}
