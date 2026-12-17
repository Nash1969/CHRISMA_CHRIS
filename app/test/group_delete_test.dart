import 'package:chrisma_chris/core/data/cache_store.dart';
import 'package:chrisma_chris/core/data/demo_game_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_app.dart';

void main() {
  testWidgets('owner can delete a scheduled group from the waiting lobby', (t) async {
    final (_, router, repo) = await pumpApp(t);
    const id = DemoGameRepository.group2Id;
    await go(t, router, '/g/$id/lobby');
    await t.tap(find.text('Group settings'));
    await settle(t);
    await t.scrollUntilVisible(find.text('Delete Group'), 250, scrollable: find.byType(Scrollable).first);
    await settle(t);
    await t.tap(find.text('Delete Group'));
    await settle(t);
    await t.enterText(find.descendant(of: find.byType(AlertDialog), matching: find.byType(EditableText)), 'DELETE');
    await t.pump();
    await t.tap(find.text('Delete Group').last);
    await settle(t);
    expect(router.state.uri.path, '/groups');
    expect(await repo.groupAccessible(id), isFalse);
    expect(await repo.groupAccessible(gid), isTrue);
  });

  testWidgets('waiting participants cannot open group settings', (t) async {
    final (_, router, _) = await pumpApp(t, scenario: DemoScenario.scheduled);
    await go(t, router, '/g/$gid/lobby');
    expect(find.text('Waiting lobby'), findsOneWidget);
    expect(find.text('Group settings'), findsNothing);
  });

  testWidgets('owner must confirm exact DELETE and can cancel', (t) async {
    final (_, router, repo) = await pumpApp(t, scenario: DemoScenario.organizer);
    await go(t, router, '/g/$gid/admin/settings');
    await t.scrollUntilVisible(find.text('Delete Group'), 250, scrollable: find.byType(Scrollable).first);
    await settle(t);
    await t.tap(find.text('Delete Group'));
    await settle(t);
    final field = find.descendant(of: find.byType(AlertDialog), matching: find.byType(EditableText));
    await t.enterText(field, 'delete');
    await t.pump();
    await t.tap(find.text('Delete Group').last);
    await settle(t);
    expect(find.byType(AlertDialog), findsOneWidget);
    await t.tap(find.text('Cancel'));
    await settle(t);
    await t.tap(find.text('Delete Group'));
    await settle(t);
    await t.enterText(field, 'DELETE');
    await t.pump();
    await t.tap(find.text('Delete Group').last);
    await settle(t);
    expect(router.state.uri.path, '/groups');
    expect(find.text('Group deleted'), findsOneWidget);
    final check = repo.groupAccessible(gid);
    await settle(t);
    expect(await check, isFalse);
  });
  testWidgets('participant cannot access deletion', (t) async {
    final (_, router, _) = await pumpApp(t);
    await go(t, router, '/g/$gid/admin/settings');
    expect(find.text('Delete Group'), findsNothing);
  });
  testWidgets('access loss returns the player to groups', (t) async {
    final (_, router, repo) = await pumpApp(t, scenario: DemoScenario.organizer, latency: Duration.zero);
    await go(t, router, '/g/$gid');
    final deletion = repo.deleteGroup(gid);
    await settle(t);
    await deletion;
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pump(const Duration(seconds: 21));
    await settle(t);
    expect(router.state.uri.path, '/groups');
  });
  test('eviction is limited to the affected group and user', () async {
    final cache = CacheStore.memory();
    const removed = ['a:groups','a:board:g','a:convs:g','a:round:g:1'];
    const kept = ['b:groups','a:round:g2:1','b:board:g'];
    for (final key in [...removed,...kept]) { await cache.put(key, 1); }
    await cache.forgetGroup('a','g');
    for (final key in removed) { expect(await cache.get(key), isNull); }
    for (final key in kept) { expect(await cache.get(key), isNotNull); }
  });
}
