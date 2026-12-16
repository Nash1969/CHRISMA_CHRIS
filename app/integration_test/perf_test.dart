// Profile-mode performance run on a device/emulator: startup-to-first-frame, scrolling the task library,
// and navigating the main tabs. Frame timings are written to ../reports/perf/ by test_driver/perf_driver.dart.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import '../test/test_app.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('performance', (tester) async {
    final sw = Stopwatch()..start();
    final (_, router, _) = await pumpApp(tester, size: null);
    await tester.pump();
    binding.reportData = {'first_frame_ms': sw.elapsedMilliseconds};

    await binding.traceAction(() async {
      for (final p in ['/g/$gid', '/g/$gid/tasks', '/g/$gid/chats', '/g/$gid/leaderboard', '/g/$gid/me', '/g/$gid']) {
        router.go(p);
        await settle(tester, frames: 8);
      }
    }, reportKey: 'tab_navigation');

    router.go('/g/$gid/tasks/ideas');
    await settle(tester);
    await binding.traceAction(() async {
      final list = find.byType(Scrollable).last;
      for (var i = 0; i < 6; i++) {
        await tester.fling(list, const Offset(0, -900), 2500);
        await settle(tester, frames: 6);
      }
    }, reportKey: 'ideas_scroll');
  });
}
