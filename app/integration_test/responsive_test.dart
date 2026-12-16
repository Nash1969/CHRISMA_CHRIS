import 'dart:async';

import 'package:chrisma_chris/core/data/demo_game_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import '../test/test_app.dart';

const _smoke = bool.fromEnvironment('CHRISMA_RESPONSIVE_SMOKE');

typedef _Config = ({String name, Size logicalSize, double textScale});
typedef _Screen = ({String name, String path, DemoScenario scenario});

final _configs = <_Config>[
  (name: 'compact-360x640', logicalSize: const Size(360, 640), textScale: 1.0),
  (name: 'standard-390x844', logicalSize: const Size(390, 844), textScale: 1.0),
  (name: 'large-412x915', logicalSize: const Size(412, 915), textScale: 1.0),
  (name: 'landscape-844x390', logicalSize: const Size(844, 390), textScale: 1.0),
  (name: 'text130-390x844', logicalSize: const Size(390, 844), textScale: 1.3),
  // The app deliberately caps rendering at 1.6x; this checks that 2x OS scaling stays usable.
  (name: 'text200-360x800', logicalSize: const Size(360, 800), textScale: 2.0),
];

final _screens = <_Screen>[
  (name: 'welcome', path: '/welcome', scenario: DemoScenario.active),
  (name: 'my-groups', path: '/groups', scenario: DemoScenario.active),
  (name: 'home', path: '/g/${DemoGameRepository.groupId}', scenario: DemoScenario.active),
  (name: 'tasks', path: '/g/${DemoGameRepository.groupId}/tasks', scenario: DemoScenario.active),
  (name: 'task-details', path: '/g/${DemoGameRepository.groupId}/tasks/t1', scenario: DemoScenario.active),
  (name: 'chat', path: '/g/${DemoGameRepository.groupId}/chats/c-child', scenario: DemoScenario.active),
  (name: 'guess', path: '/g/${DemoGameRepository.groupId}/guess', scenario: DemoScenario.active),
  (name: 'leaderboard', path: '/g/${DemoGameRepository.groupId}/leaderboard', scenario: DemoScenario.active),
  (name: 'admin', path: '/g/${DemoGameRepository.groupId}/admin', scenario: DemoScenario.organizer),
];

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  for (final config in (_smoke ? _configs.take(1) : _configs)) {
    testWidgets('responsive ${config.name}', (tester) async {
      await binding.convertFlutterSurfaceToImage();
      tester.view.physicalSize = config.logicalSize * 3;
      tester.view.devicePixelRatio = 3;
      tester.platformDispatcher.textScaleFactorTestValue = config.textScale;

      // One repository/container per configuration; reusing it avoids accumulating providers and
      // stream subscriptions from repeatedly booting the app for each capture.
      final (_, router, repo) = await pumpApp(
        tester,
        scenario: DemoScenario.active,
        size: null,
        latency: Duration.zero,
      );
      final issues = <String>[];
      final screens = _smoke ? _screens.take(1) : _screens;
      var signedOut = false;

      for (final screen in screens) {
        debugPrint('RESPONSIVE_STAGE ${config.name}/${screen.name}: navigate');
        repo.scenario = screen.scenario;
        if (screen.name == 'welcome') {
          await repo.signOut();
          signedOut = true;
        } else if (signedOut) {
          await repo.signIn(email: 'demo@example.com', password: 'password123');
          signedOut = false;
        }

        router.go(screen.path);
        await settle(tester, frames: 4);
        final actualPath = router.routeInformationProvider.value.uri.path;
        if (actualPath != screen.path) {
          issues.add('RESPONSIVE_ISSUE ${config.name}/${screen.name}: route $actualPath != ${screen.path}');
        }
        final exception = tester.takeException();
        if (exception != null) {
          issues.add('RESPONSIVE_ISSUE ${config.name}/${screen.name}: ${exception.toString().split('\n').first}');
        }

        final shotName = 'resp-${config.name}-${screen.name}';
        debugPrint('RESPONSIVE_STAGE ${config.name}/${screen.name}: screenshot start');
        try {
          await binding.takeScreenshot(shotName).timeout(const Duration(seconds: 30));
          debugPrint('RESPONSIVE_STAGE ${config.name}/${screen.name}: screenshot complete');
        } on TimeoutException {
          issues.add('RESPONSIVE_ISSUE $config/${screen.name}: screenshot handshake exceeded 30 seconds');
          break;
        }
      }

      tester.platformDispatcher.clearTextScaleFactorTestValue();
      tester.view.reset();
      debugPrint('RESPONSIVE_SUMMARY ${config.name}: ${issues.length} issues');
      expect(issues, isEmpty, reason: issues.join('\n'));
    }, timeout: const Timeout(Duration(minutes: 5)));
  }
}
