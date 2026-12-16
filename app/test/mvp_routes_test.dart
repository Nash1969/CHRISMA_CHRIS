import 'package:chrisma_chris/core/data/app_exception.dart';
import 'package:chrisma_chris/core/data/demo_game_repository.dart';
import 'package:chrisma_chris/core/data/models.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_app.dart';

void main() {
  test('Demo tasks can be assigned, submitted and reviewed', () async {
    final repo = DemoGameRepository(latency: Duration.zero);
    final id = await repo.createTask(groupId: gid, title: 'Riddle', instructions: 'Write a riddle',
        category: 'Puzzles', evidence: EvidenceType.text);
    await repo.submitTask(groupId: gid, taskId: 't2', note: 'Done');
    await repo.reviewTask('t4', approve: true);
    final view = await repo.roundView(gid);
    expect(view.asChris!.tasks.singleWhere((t) => t.id == id).status, TaskStatus.sent);
    expect(view.asChild!.tasks.singleWhere((t) => t.id == 't2').status, TaskStatus.submitted);
    expect(view.asChris!.tasks.singleWhere((t) => t.id == 't4').status, TaskStatus.approved);
  });

  test('Demo pair message hides sender and second guess is rejected', () async {
    final repo = DemoGameRepository(latency: Duration.zero);
    final view = await repo.roundView(gid);
    expect(view.asChild!.chris, isNull);
    final message = await repo.sendMessage(conversationId: 'c-child', body: 'Hello', clientId: 'sample');
    expect(message.senderId, isNull);
    final round = DemoGameRepository.roundId(4);
    expect((await repo.submitGuess(round, 'p2')).attemptsLeft, 0);
    await expectLater(repo.submitGuess(round, 'p3'), throwsA(isA<AppException>()));
    expect((await repo.roundView(gid)).asChild!.chris, isNull);
  });

  test('Confirmed new group scoring defaults', () {
    const s = GroupSettings.defaults;
    expect([s.leaderboardEnabled, s.guessingEnabled, s.pointsTask, s.pointsGuess, s.guessAttempts],
        [true, true, 10, 5, 1]);
  });

  const group = '/g/$gid';
  for (final (path, screen, scenario) in [
    ('/login', 'LoginScreen', DemoScenario.active),
    ('/register', 'RegisterScreen', DemoScenario.active),
    ('/groups/create', 'CreateGroupScreen', DemoScenario.active),
    ('/join?invite=SNOW-4827', 'JoinGroupScreen', DemoScenario.active),
    ('$group/identity', 'SecretIdentityScreen', DemoScenario.active),
    ('$group/allocation', 'ChildAllocationScreen', DemoScenario.active),
    ('$group/tasks/new', 'CreateTaskScreen', DemoScenario.active),
    ('$group/tasks/t2/submit', 'SubmitTaskScreen', DemoScenario.active),
    ('$group/tasks/t4/review', 'ReviewTaskScreen', DemoScenario.active),
    ('$group/chats/c-child', 'ConversationScreen', DemoScenario.active),
    ('$group/chats/c-r2', 'ConversationScreen', DemoScenario.revealed),
    ('$group/leaderboard', 'LeaderboardScreen', DemoScenario.active),
    ('$group/reveal/results', 'FinalResultsScreen', DemoScenario.revealed),
    ('$group/admin', 'AdminDashboardScreen', DemoScenario.organizer),
    ('$group/admin/rounds', 'RoundManagementScreen', DemoScenario.organizer),
  ]) {
    testWidgets('Open $path', (tester) async {
      final (_, router, repo) = await pumpApp(tester, scenario: scenario);
      if (path == '/login' || path == '/register') await repo.signOut();
      await go(tester, router, path);
      if (path.endsWith('/c-r2')) {
        expect(find.textContaining('read-only'), findsOneWidget);
      }
      expect(find.byWidgetPredicate((w) => w.runtimeType.toString() == screen), findsOneWidget);
    });
  }
}
