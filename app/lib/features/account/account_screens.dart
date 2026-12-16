import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/config/env.dart';
import '../onboarding/onboarding_screens.dart';
import '../../core/data/demo_game_repository.dart';
import '../../core/data/models.dart';
import '../../core/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/basics.dart';
import '../../core/widgets/buttons.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/forms.dart';
import '../../core/widgets/people.dart';
import '../../core/widgets/scaffold.dart';

/// 42 Profile (also the "Profile" tab inside a group, with game shortcuts).
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key, this.groupId});
  final String? groupId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(profileProvider);
    final gid = groupId;
    final isOrg = gid == null ? false : ref.watch(roundViewProvider((groupId: gid, roundId: null))).valueOrNull?.group.isOrganizer ?? false;
    return CcScaffold(
      title: 'Profile',
      showBack: gid == null,
      body: AsyncView(profile, onRetry: () => ref.invalidate(profileProvider), builder: (p) => PageList(children: [
        const Gap(8),
        Center(child: CcAvatar(Person(id: p.id, displayName: p.displayName), size: 96, ring: AppColors.accentGold)),
        const Gap(10),
        Center(child: Text(p.displayName, style: AppTypography.h1)),
        Center(
          child: TextButton.icon(
            onPressed: () => _editName(context, ref, p.displayName),
            icon: const AppIcon('edit', size: 16, color: AppColors.textAccent),
            label: Text('Edit name', style: AppTypography.labelM.copyWith(color: AppColors.textAccent)),
          ),
        ),
        if (gid == null)
          ...ref.watch(groupsProvider).maybeWhen(data: (groups) => <Widget>[
            SectionHeader('Games (${groups.length})'),
            for (final group in groups)
              SettingRow(title: group.name, subtitle: 'Game stats and achievements', icon: 'award',
                  onTap: () => context.push('/g/${group.id}/me')),
          ], orElse: () => <Widget>[]),
        if (gid != null) ...[
          const SectionHeader('This game'),
          if (ref.watch(roundViewProvider((groupId: gid, roundId: null))).valueOrNull case final view?)
            SettingRow(title: '${view.myPoints} points', icon: 'star',
                subtitle: view.round == null ? 'Waiting for the first round' : 'Round ${view.round!.roundNo} of ${view.group.roundCount}'),
          if (ref.watch(achievementsProvider(gid)).valueOrNull case final awards?)
            SettingRow(title: '${awards.where((a) => a.unlocked).length} achievements earned', icon: 'award',
                subtitle: awards.where((a) => a.unlocked).map((a) => a.name).join(', ')),
          CcCard(padding: EdgeInsets.zero, child: Column(children: [
            SettingRow(title: 'Guess Who', icon: 'fingerprint', onTap: () => context.push('/g/$gid/guess')),
            SettingRow(title: 'Round history', icon: 'history', onTap: () => context.push('/g/$gid/rounds')),
            SettingRow(title: 'Achievements', icon: 'award', onTap: () => context.push('/g/$gid/leaderboard/achievements')),
            SettingRow(title: 'Points history', icon: 'star', onTap: () => context.push('/g/$gid/leaderboard/points')),
            if (isOrg) SettingRow(title: 'Admin dashboard', icon: 'dashboard', onTap: () => context.push('/g/$gid/admin')),
          ])),
        ],
        const SectionHeader('Account'),
        CcCard(padding: EdgeInsets.zero, child: Column(children: [
          SettingRow(title: 'My groups', icon: 'users', onTap: () => context.go('/groups')),
          SettingRow(title: 'Notifications', icon: 'bell', onTap: () => context.push('/notifications')),
          SettingRow(title: 'Settings', icon: 'settings', onTap: () => context.push('/settings')),
          SettingRow(title: 'Reset local identity', subtitle: identityWarning, icon: 'logout',
              destructive: true, onTap: () => resetPlayer(context, ref)),
        ])),
      ])),
    );
  }

  Future<void> _editName(BuildContext context, WidgetRef ref, String current) async {
    final c = TextEditingController(text: current);
    final name = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.viewInsetsOf(ctx).bottom + 20),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          CcTextField(label: 'Display name', controller: c, maxLength: 40, capitalization: TextCapitalization.words),
          const Gap(12),
          CcButton('Save', onPressed: () => Navigator.pop(ctx, c.text.trim())),
        ]),
      ),
    );
    c.dispose();
    if (name == null || name.length < 2 || !context.mounted) return;
    if (await runAction(context, () => ref.read(repositoryProvider).updateProfile(displayName: name), success: 'Name updated')) {
      ref.invalidate(profileProvider);
    }
  }
}

/// 43 Notifications.
class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(notificationsProvider);
    return CcScaffold(
      title: 'Notifications',
      actions: [
        TextButton(
          onPressed: () => ref.read(repositoryProvider).markNotificationsRead(),
          child: Text('Mark all read', style: AppTypography.labelM.copyWith(color: AppColors.textAccent)),
        ),
      ],
      body: AsyncView(list, onRetry: () => ref.invalidate(notificationsProvider), builder: (items) {
        if (items.isEmpty) {
          return const CcEmptyState(illustration: 'snowflake', title: 'All caught up', body: 'Round starts, new tasks and messages will show up here.');
        }
        return ListView.separated(
          padding: const EdgeInsets.only(bottom: 24),
          itemCount: items.length,
          separatorBuilder: (_, __) => const Divider(),
          itemBuilder: (_, i) {
            final n = items[i];
            final icon = switch (n.kind) {
              'task_received' || 'task_updated' || 'task_reviewed' => 'tasks',
              'message' => 'chat',
              'round_started' || 'round_ending' || 'reminder' => 'timer',
              'grand_reveal' || 'identity_revealed' => 'sparkles',
              'moderation' => 'shield',
              'game_paused' => 'pause',
              'game_resumed' => 'play',
              'join_request' || 'join_decided' => 'userPlus',
              _ => 'bell',
            };
            return Semantics(
              button: n.route != null,
              label: '${n.unread ? 'Unread. ' : ''}${n.title}. ${n.body}. ${Fmt.ago(n.createdAt)}',
              excludeSemantics: true,
              child: InkWell(
                onTap: () {
                  ref.read(repositoryProvider).markNotificationsRead([n.id]).ignore();
                  if (n.route != null) context.push(n.route!);
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(shape: BoxShape.circle, color: n.unread ? AppColors.actionPrimary.withValues(alpha: 0.18) : AppColors.surfaceDefault),
                      child: Center(child: AppIcon(icon, size: 18, color: n.unread ? AppColors.accentGold : AppColors.textMuted)),
                    ),
                    const Gap(12),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(n.title, style: AppTypography.titleS.copyWith(fontWeight: n.unread ? FontWeight.w700 : FontWeight.w600)),
                      Text(n.body, style: AppTypography.bodyS.copyWith(color: AppColors.textSecondary)),
                      const Gap(2),
                      Text(Fmt.ago(n.createdAt), style: AppTypography.caption.copyWith(color: AppColors.textMuted)),
                    ])),
                    if (n.unread) Container(width: 8, height: 8, margin: const EdgeInsets.only(top: 6), decoration: const BoxDecoration(color: AppColors.accentRed, shape: BoxShape.circle)),
                  ]),
                ),
              ),
            );
          },
        );
      }),
    );
  }
}

/// 44 Application Settings (+ debug-only demo scenario switcher).
class AppSettingsScreen extends ConsumerWidget {
  const AppSettingsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reduce = ref.watch(reduceMotionProvider);
    final profile = ref.watch(profileProvider).valueOrNull;
    final repo = ref.watch(repositoryProvider);
    Future<void> setPref(String k, bool v) async {
      final prefs = {...?profile?.prefs, k: v};
      if (await runAction(context, () => repo.updateProfile(prefs: prefs))) ref.invalidate(profileProvider);
    }

    bool pref(String k) => profile?.prefs[k] ?? true;
    return CcScaffold(
      title: 'Settings',
      body: PageList(children: [
        const SectionHeader('Notifications', eyebrow: 'Push'),
        CcCard(padding: EdgeInsets.zero, child: Column(children: [
          SettingRow(title: 'Rounds and reminders', icon: 'timer', value: pref('round'), onChanged: (v) => setPref('round', v)),
          SettingRow(title: 'Tasks', icon: 'tasks', value: pref('task'), onChanged: (v) => setPref('task', v)),
          SettingRow(title: 'Messages', icon: 'chat', value: pref('message'), onChanged: (v) => setPref('message', v)),
          SettingRow(title: 'Reveals', icon: 'sparkles', value: pref('reveal'), onChanged: (v) => setPref('reveal', v)),
        ])),
        const Gap(6),
        Text('Notifications never contain secret names or who anyone’s Chris is.', style: AppTypography.caption.copyWith(color: AppColors.textMuted)),
        const SectionHeader('Accessibility'),
        CcCard(padding: EdgeInsets.zero, child: SettingRow(
          title: 'Reduce motion',
          subtitle: 'Replace animations with still images',
          icon: 'accessibility',
          value: reduce,
          onChanged: (v) {
            ref.read(reduceMotionProvider.notifier).set(v);
            repo.updateProfile(reduceMotion: v).ignore();
          },
        )),
        const SectionHeader('Privacy & account'),
        CcCard(padding: EdgeInsets.zero, child: Column(children: [
          const SettingRow(title: 'What we store', subtitle: 'Your name, game activity and the proof you upload. No location, no contacts.', icon: 'shieldCheck'),
          SettingRow(title: 'Delete my account', icon: 'trash', destructive: true, onTap: () async {
            final ok = await confirmAction(context, title: 'Delete your account?', confirm: 'Delete account',
                body: 'Your name and devices are removed. Finished games keep an anonymous “Former player” so others’ results stay correct. This cannot be undone.');
            if (ok && context.mounted && await runAction(context, repo.deleteAccount)) {
              if (context.mounted) context.go('/welcome');
            }
          }),
        ])),
        const SectionHeader('About'),
        CcCard(padding: EdgeInsets.zero, child: Column(children: [
          const SettingRow(title: 'Version', trailingText: Env.appVersion, icon: 'info'),
          SettingRow(title: 'Open-source licences', icon: 'book', onTap: () => showLicensePage(context: context, applicationName: 'CHRISMA CHRIS')),
        ])),
        if (!kReleaseMode && repo is DemoGameRepository) ...[
          const SectionHeader('Demo scenario', eyebrow: 'Debug build only'),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final s in DemoScenario.values)
              CcChip(s.name, selected: repo.scenario == s, onTap: () {
                repo.scenario = s;
                ref.invalidate(groupsProvider);
                context.go('/groups');
              }),
          ]),
        ],
        const Gap(24),
      ]),
    );
  }
}
