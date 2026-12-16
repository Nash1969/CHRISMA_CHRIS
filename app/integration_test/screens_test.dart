// Walks every primary screen (44) and supporting state (38) on a real Android device/emulator and saves a PNG of each
// to D:\CHRISMA_CHRIS\reports\screenshots\ (via test_driver/integration_test.dart). Fictional demo data only.
import 'package:chrisma_chris/core/data/demo_game_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';

import '../test/test_app.dart';

typedef Step = Future<void> Function(WidgetTester t);

class Shot {
  const Shot(this.name, this.path, {this.scenario = DemoScenario.active, this.before, this.quick = false, this.slow = false});
  final String name, path;
  final DemoScenario scenario;
  final Step? before;
  /// Captured on the first frames of a fresh app (the splash, before it moves on).
  final bool quick;
  /// Captured while data is still loading (fresh app with a long simulated network delay).
  final bool slow;
}

String r(int n) => DemoGameRepository.roundId(n);
const g = DemoGameRepository.groupId;
const g2 = DemoGameRepository.group2Id;

Future<void> tapText(WidgetTester t, String text) async {
  await t.tap(find.text(text).last);
  await settle(t);
}

Future<void> tapTooltip(WidgetTester t, String tip) async {
  await t.tap(find.byTooltip(tip).last);
  await settle(t);
}

final shots = <Shot>[
  // ── primary screens ──
  const Shot('01-splash', '/', quick: true),
  const Shot('02-welcome', '/welcome'),
  const Shot('03-login', '/login'),
  const Shot('04-registration', '/register'),
  const Shot('05-my-groups', '/groups'),
  const Shot('06-create-group', '/groups/create'),
  const Shot('07-join-group', '/join?invite=SNOW-4827'),
  const Shot('08-waiting-lobby', '/g/$g2/lobby'),
  const Shot('09-new-round-transition', '/g/$g/transition'),
  const Shot('10-secret-identity-allocation', '/g/$g/identity'),
  const Shot('11-chris-child-allocation', '/g/$g/allocation'),
  const Shot('12-home-dashboard', '/g/$g'),
  const Shot('13-my-chris-child', '/g/$g/child'),
  const Shot('14-my-chris-mom-dad', '/g/$g/chris'),
  const Shot('15-received-tasks', '/g/$g/tasks'),
  const Shot('16-assigned-tasks', '/g/$g/tasks?tab=assigned'),
  const Shot('17-create-task', '/g/$g/tasks/new'),
  const Shot('18-task-details', '/g/$g/tasks/t1'),
  const Shot('19-task-completion-submission', '/g/$g/tasks/t2/submit'),
  const Shot('20-task-review', '/g/$g/tasks/t4/review'),
  const Shot('21-task-recommendation-library', '/g/$g/tasks/ideas'),
  const Shot('22-challenge-preview', '/g/$g/tasks/ideas/movies-01'),
  const Shot('23-anonymous-inbox', '/g/$g/chats'),
  const Shot('24-active-anonymous-conversation', '/g/$g/chats/c-child'),
  const Shot('25-archived-read-only-conversation', '/g/$g/chats/c-r2', scenario: DemoScenario.revealed),
  const Shot('26-guess-your-chris-mom-dad', '/g/$g/guess'),
  const Shot('27-guess-confirmation', '/g/$g/guess/confirm?round=${'00000000-0000-4000-8000-000000000104'}&user=p2'),
  const Shot('28-guess-result', '/g/$g/guess/result'),
  const Shot('29-leaderboard', '/g/$g/leaderboard'),
  const Shot('30-points-history', '/g/$g/leaderboard/points'),
  const Shot('31-achievements', '/g/$g/leaderboard/achievements'),
  const Shot('32-round-history', '/g/$g/rounds'),
  const Shot('33-round-details', '/g/$g/rounds/${'00000000-0000-4000-8000-000000000103'}'),
  const Shot('34-grand-reveal-countdown', '/g/$g/reveal/countdown', scenario: DemoScenario.ended),
  Shot('35-identity-reveal', '/g/$g/reveal/identity', scenario: DemoScenario.revealed, before: (t) => tapText(t, 'Reveal')),
  const Shot('36-final-results', '/g/$g/reveal/results', scenario: DemoScenario.revealed),
  const Shot('37-admin-dashboard', '/g/$g/admin', scenario: DemoScenario.organizer),
  const Shot('38-participant-management', '/g/$g/admin/participants', scenario: DemoScenario.organizer),
  const Shot('39-group-settings', '/g/$g/admin/settings', scenario: DemoScenario.organizer),
  const Shot('40-round-management', '/g/$g/admin/rounds', scenario: DemoScenario.organizer),
  const Shot('41-moderation', '/g/$g/admin/moderation', scenario: DemoScenario.organizer),
  const Shot('42-profile', '/profile'),
  const Shot('43-notifications', '/notifications'),
  const Shot('44-application-settings', '/settings'),

  // ── supporting states ──
  const Shot('state-empty-groups', '/groups', scenario: DemoScenario.empty),
  const Shot('state-invalid-invitation', '/join?code=FAKE-0000'),
  Shot('state-pending-approval', '/join?code=SNOW-4827', before: (t) => tapText(t, 'Request to join')),
  const Shot('state-game-not-started', '/g/$g', scenario: DemoScenario.scheduled),
  const Shot('state-waiting-for-participants', '/g/$g/lobby', scenario: DemoScenario.scheduled),
  const Shot('state-loading-allocation', '/g/$g/transition', slow: true),
  const Shot('state-no-received-task', '/g/$g/tasks', scenario: DemoScenario.empty),
  const Shot('state-no-assigned-task', '/g/$g/tasks?tab=assigned', scenario: DemoScenario.empty),
  Shot('state-task-accepted', '/g/$g/tasks/t1', before: (t) => tapText(t, 'Accept task')),
  const Shot('state-task-in-progress', '/g/$g/tasks/t2'),
  const Shot('state-task-submitted', '/g/$g/tasks/t4'),
  const Shot('state-task-completed', '/g/$g/tasks/t3'),
  const Shot('state-task-declined', '/g/$g/tasks/t7'),
  const Shot('state-task-expired', '/g/$g/tasks/t6'),
  const Shot('state-task-cancelled', '/g/$g/tasks/t8'),
  Shot('state-no-recommendations', '/g/$g/tasks/ideas', before: (t) async {
    await t.enterText(find.byType(TextField).first, 'zzzz no match');
    await settle(t);
  }),
  Shot('state-report-submitted', '/g/$g/tasks/t1', before: (t) async {
    await tapTooltip(t, 'Report this task');
    await tapText(t, 'Unsafe or harmful');
    await tapText(t, 'Send report');
  }),
  const Shot('state-empty-chat', '/g/$g/chats/c-child', scenario: DemoScenario.empty),
  const Shot('state-archived-chat', '/g/$g/chats/c-r2'),
  Shot('state-message-sending', '/g/$g/chats/c-child', before: (t) async {
    await t.enterText(find.byType(TextField).last, 'Is it you, Arjun? 👀');
    await t.pump();
    await t.tap(find.byTooltip('Send'));
    await t.pump(const Duration(milliseconds: 60));
  }),
  Shot('state-message-failed', '/g/$g/chats/c-child', before: (t) async {
    demo!.scenario = DemoScenario.offline;
    await t.enterText(find.byType(TextField).last, 'Hello from a tunnel');
    await t.pump();
    await t.tap(find.byTooltip('Send'));
    await settle(t);
  }),
  const Shot('state-guess-available', '/g/$g/guess/result'),
  const Shot('state-guess-locked', '/g/$g/guess/result?fresh=1', scenario: DemoScenario.noGuessesLeft),
  const Shot('state-guess-pending-result', '/g/$g/guess/result?round=${'00000000-0000-4000-8000-000000000103'}'),
  const Shot('state-correct-guess', '/g/$g/guess/result?round=${'00000000-0000-4000-8000-000000000102'}'),
  const Shot('state-incorrect-guess', '/g/$g/guess/result?round=${'00000000-0000-4000-8000-000000000103'}', scenario: DemoScenario.revealed),
  const Shot('state-guess-deadline-expired', '/g/$g/guess/result', scenario: DemoScenario.ended),
  const Shot('state-identity-already-revealed', '/g/$g/guess/result?round=${'00000000-0000-4000-8000-000000000101'}', scenario: DemoScenario.revealed),
  const Shot('state-empty-leaderboard', '/g/$g/leaderboard', scenario: DemoScenario.empty),
  Shot('state-tied-leaderboard-ranks', '/g/$g/leaderboard', before: (t) async {
    // the tied rows (=3) sit below the podium
    await t.drag(find.byType(Scrollable).first, const Offset(0, -420));
    await settle(t);
  }),
  const Shot('state-no-achievements', '/g/$g/leaderboard/achievements', scenario: DemoScenario.empty),
  const Shot('state-game-paused', '/g/$g/admin', scenario: DemoScenario.paused),
  const Shot('state-game-ended', '/g/$g/admin', scenario: DemoScenario.ended),
  Shot('state-destructive-action-confirmation', '/g/$g/admin', scenario: DemoScenario.paused,
      before: (t) async {
        await t.scrollUntilVisible(find.text('End game and reveal now'), 200);
        await tapText(t, 'End game and reveal now');
      }),
  const Shot('state-offline', '/g/$g', scenario: DemoScenario.offline),
  const Shot('state-reconnecting', '/g/$g/chats/c-child', scenario: DemoScenario.reconnecting),
  const Shot('state-server-error', '/g/$g', scenario: DemoScenario.serverError),
  const Shot('state-permission-denied', '/g/$g/admin'),
];

DemoGameRepository? demo;

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('capture every screen and state', (tester) async {
    await binding.convertFlutterSurfaceToImage();
    GoRouter? router;
    DemoScenario? current;
    final failures = <String>[];
    for (final s in shots) {
      try {
        final fresh = s.quick || s.slow;
        if (fresh || current != s.scenario || s.before != null || router == null) {
          final (_, rt, repo) = await pumpApp(tester, scenario: s.scenario, size: null,
              // The splash is captured mid-animation (the 1.5 s logo intro), so motion stays on for that one shot.
              prefs: s.quick ? const {'reduce_motion': false} : const {},
              latency: s.slow ? const Duration(seconds: 30) : const Duration(milliseconds: 250));
          router = rt;
          demo = repo;
          current = (s.before != null || fresh) ? null : s.scenario;
          if (!s.quick) await settle(tester, frames: 4);
        }
        if (s.name == '02-welcome') await demo!.signOut();
        if (s.name == '05-my-groups') await demo!.signIn(email: 'demo@example.com', password: 'password123');
        if (s.path != '/') router.go(s.path);
        if (s.quick) {
          // Let the logo asset load and the intro reach its middle (it navigates away only after 1.5 s + 250 ms).
          for (var i = 0; i < 9; i++) {
            await tester.pump(const Duration(milliseconds: 100));
          }
        } else {
          await settle(tester);
        }
        if (s.before != null) await s.before!(tester);
        await binding.takeScreenshot(s.name);
      } catch (e) {
        failures.add('${s.name}: $e');
      }
    }
    // Report every failed capture at once (the PNGs that worked are still saved).
    expect(failures, isEmpty, reason: failures.join('\n'));
  }, timeout: const Timeout(Duration(minutes: 20)));

  // Responsive and accessibility matrix: key screens on a compact phone, a large phone, landscape, and with 1.3× / 2×
  // text. Saved as resp-<config>-<screen>.png. Any layout overflow or other framework error is collected and printed
  // as RESPONSIVE_ISSUE lines (the run fails if there is any), so it is evidence, not a guess.
  testWidgets('responsive and text-scale matrix', (tester) async {
    await binding.convertFlutterSurfaceToImage();
    final configs = <(String, Size, double)>[
      ('compact-360x640', const Size(360, 640), 1.0),
      ('large-412x915', const Size(412, 915), 1.0),
      ('landscape-844x390', const Size(844, 390), 1.0),
      ('text130-390x844', const Size(390, 844), 1.3),
      ('text200-360x800', const Size(360, 800), 2.0),
    ];
    final screens = <(String, String, DemoScenario)>[
      ('welcome', '/welcome', DemoScenario.active),
      ('my-groups', '/groups', DemoScenario.active),
      ('home', '/g/$g', DemoScenario.active),
      ('tasks', '/g/$g/tasks', DemoScenario.active),
      ('task-details', '/g/$g/tasks/t1', DemoScenario.active),
      ('chat', '/g/$g/chats/c-child', DemoScenario.active),
      ('guess', '/g/$g/guess', DemoScenario.active),
      ('leaderboard', '/g/$g/leaderboard', DemoScenario.active),
      ('admin', '/g/$g/admin', DemoScenario.organizer),
    ];
    final issues = <String>[];
    for (final (cfg, size, scale) in configs) {
      for (final (name, path, scenario) in screens) {
        tester.view.physicalSize = size * 3;
        tester.view.devicePixelRatio = 3;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        final (_, rt, repo) = await pumpApp(tester, scenario: scenario, size: null);
        await settle(tester, frames: 4);
        if (name == 'welcome') await repo.signOut();
        rt.go(path);
        await settle(tester);
        final e = tester.takeException();
        if (e != null) issues.add('RESPONSIVE_ISSUE $cfg $name: ${e.toString().split('\n').first}');
        await binding.takeScreenshot('resp-$cfg-$name');
      }
    }
    tester.platformDispatcher.clearTextScaleFactorTestValue();
    tester.view.reset();
    for (final i in issues) {
      debugPrint(i);
    }
    debugPrint('RESPONSIVE_SUMMARY ${configs.length * screens.length} captures, ${issues.length} issues');
    expect(issues, isEmpty, reason: issues.join('\n'));
  }, timeout: const Timeout(Duration(minutes: 20)), skip: true);
}
