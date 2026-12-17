import 'package:chrisma_chris/core/data/demo_game_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_app.dart';

void main() {
  for (final mode in [DemoScenario.organizer, DemoScenario.paused]) {
    testWidgets('organizer can invite for next round in $mode', (t) async {
      final (_, router, _) = await pumpApp(t, scenario: mode);
      await go(t, router, '/g/$gid/admin/participants');
      expect(find.textContaining('approve now join next round'), findsOneWidget);
      expect(find.text('SNOW-4827'), findsOneWidget);
      expect(find.byTooltip('Copy code'), findsOneWidget);
    });
  }
}
