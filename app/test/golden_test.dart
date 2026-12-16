@Tags(['golden'])
library;

import 'package:chrisma_chris/core/data/models.dart';
import 'package:chrisma_chris/core/theme/app_spacing.dart';
import 'package:chrisma_chris/core/theme/app_theme.dart';
import 'package:chrisma_chris/core/widgets/basics.dart';
import 'package:chrisma_chris/core/widgets/buttons.dart';
import 'package:chrisma_chris/core/widgets/game.dart';
import 'package:chrisma_chris/core/widgets/people.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Golden snapshots of core components with the real bundled fonts.
/// Generate/refresh: flutter test --update-goldens --tags golden
Future<void> _loadFonts() async {
  const fonts = {
    'Playfair Display': ['PlayfairDisplay_600SemiBold', 'PlayfairDisplay_700Bold'],
    'Plus Jakarta Sans': ['PlusJakartaSans_400Regular', 'PlusJakartaSans_500Medium', 'PlusJakartaSans_600SemiBold', 'PlusJakartaSans_700Bold'],
    'Cinzel': ['Cinzel_600SemiBold', 'Cinzel_700Bold'],
    'JetBrains Mono': ['JetBrainsMono_400Regular', 'JetBrainsMono_700Bold'],
  };
  for (final e in fonts.entries) {
    final loader = FontLoader(e.key);
    for (final f in e.value) {
      loader.addFont(rootBundle.load('assets/fonts/$f.ttf'));
    }
    await loader.load();
  }
}

Widget _sheet(List<Widget> children) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.build(reduceMotion: true),
      home: Scaffold(
        body: CcBackdrop(
          child: ListView(padding: const EdgeInsets.all(AppSpacing.s20), children: [
            for (final c in children) ...[c, const Gap(16)],
          ]),
        ),
      ),
    );

void main() {
  setUpAll(_loadFonts);

  final task = TaskItem(id: 't', roundId: 'r', title: 'Canteen chai portrait', instructions: 'Take an artistic photo of your chai.',
      category: 'Photography', evidenceType: EvidenceType.photo, status: TaskStatus.accepted, revealsIdentity: true,
      createdAt: DateTime(2026, 12, 18, 9), hidden: false, sent: false);
  const p = Person(id: 'p1', displayName: 'Divya Raghavan');

  testWidgets('buttons', (tester) async {
    tester.view.physicalSize = const Size(390 * 2, 700 * 2);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_sheet([
      CcButton('Primary', onPressed: () {}),
      CcButton('Secondary', variant: BtnVariant.secondary, icon: 'plus', onPressed: () {}),
      CcButton('Ghost', variant: BtnVariant.ghost, onPressed: () {}),
      CcButton('Destructive', variant: BtnVariant.destructive, onPressed: () {}),
      const CcButton('Disabled'),
      CcButton('Loading', loading: true, onPressed: () {}),
    ]));
    await tester.pump(const Duration(milliseconds: 300));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/buttons.png'));
  });

  testWidgets('game components', (tester) async {
    tester.view.physicalSize = const Size(390 * 2, 1100 * 2);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_sheet([
      const SecretNameCard(alias: 'Midnight Star', caption: 'Round 4 secret name'),
      TaskCard(task: task, fromLabel: 'From Frosted Raven'),
      const TaskTimeline(status: TaskStatus.submitted),
      Row(children: [StatusChip.task(TaskStatus.approved), const Gap(8), StatusChip.group(GroupStatus.paused)]),
      const LeaderboardTile(row: LeaderboardRow(person: p, points: 45, rank: 3, tasksDone: 4, isMe: true), tied: true),
      const Row(children: [CcAvatar(p), Gap(12), CcMysteryAvatar(), Gap(12), Stamp('Sealed', color: Color(0xFFE7C68B))]),
    ]));
    await tester.pump(const Duration(milliseconds: 300));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/game_components.png'));
  });
}
