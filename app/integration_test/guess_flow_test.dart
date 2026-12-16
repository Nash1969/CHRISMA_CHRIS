import 'dart:async';

import 'package:chrisma_chris/features/guess/guess_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import '../test/test_app.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Seal once, one result and back to the game', (tester) async {
    final (_, router, _) = await pumpApp(tester, size: null, prefs: {'reduce_motion': false});
    await go(tester, router, '/g/$gid');
    var changes = 0;
    router.routerDelegate.addListener(() {
      changes++;
      if (changes < 15) debugPrint('TRACE $changes ${router.state.uri.path} ${router.state.uri.queryParameters.containsKey("fresh")}');
    });
    unawaited(router.push<void>('/g/$gid/guess'));
    await settle(tester);
    await tester.tap(find.text('Aarav Menon'));
    await tester.pump();
    await tester.tap(find.text('Continue'));
    await settle(tester);
    await tester.tap(find.text('Seal my guess'));
    for (var i = 0; i < 28; i++) {
      await tester.pump(const Duration(milliseconds: 120));
      if (i % 4 == 0) {
        debugPrint('FRAME $i results=${find.byType(GuessResultScreen, skipOffstage: false).evaluate().length} stamps=${find.text("SEALED", skipOffstage: false).evaluate().length} routes=$changes');
      }
    }
    expect(find.text('SEALED'), findsOneWidget);
    expect(find.text('CORRECT'), findsNothing);
    expect(find.byType(GuessResultScreen, skipOffstage: false), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(router.state.uri.path, '/g/$gid');
  }, timeout: const Timeout(Duration(minutes: 2)));
}
