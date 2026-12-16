import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers.dart';
import '../../core/theme/app_breakpoints.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/basics.dart';

/// In-game shell: bottom navigation on phones, navigation rail on tablets (Navigation/Bottom component).
class GroupShell extends ConsumerWidget {
  const GroupShell({super.key, required this.child, required this.groupId, required this.location});
  final Widget child;
  final String groupId;
  final String location;

  static const _tabs = [('Home', 'home'), ('Tasks', 'tasks'), ('Chat', 'chat'), ('Ranks', 'ranks'), ('Profile', 'profile')];
  static const _paths = ['', '/tasks', '/chats', '/leaderboard', '/me'];

  int get _index {
    final rest = location.replaceFirst('/g/$groupId', '');
    for (var i = _paths.length - 1; i > 0; i--) {
      if (rest.startsWith(_paths[i])) return i;
    }
    return 0;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = ref.watch(roundViewProvider((groupId: groupId, roundId: null))).valueOrNull;
    final convs = ref.watch(conversationsProvider(groupId)).valueOrNull ?? const [];
    final taskBadge = (view?.receivedTasks.where((t) => t.status.name == 'sent').length ?? 0) +
        (view?.sentTasks.where((t) => t.status.name == 'submitted').length ?? 0);
    final chatBadge = convs.fold<int>(0, (a, c) => a + c.unread);
    final badges = [0, taskBadge, chatBadge, 0, 0];
    final current = _index;
    void go(int i) => context.go('/g/$groupId${_paths[i]}');

    if (MediaQuery.sizeOf(context).width >= AppBreakpoints.twoColumn) {
      return Scaffold(
        backgroundColor: AppColors.backgroundDefault,
        body: Row(children: [
          NavigationRail(
            backgroundColor: AppColors.backgroundDefault,
            selectedIndex: current,
            onDestinationSelected: go,
            labelType: NavigationRailLabelType.all,
            indicatorColor: AppColors.actionPrimary.withValues(alpha: 0.18),
            selectedLabelTextStyle: AppTypography.labelM.copyWith(color: AppColors.textAccent),
            unselectedLabelTextStyle: AppTypography.labelM.copyWith(color: AppColors.textSecondary),
            leading: const Padding(padding: EdgeInsets.symmetric(vertical: 16), child: Illustration('emblem', folder: 'branding', size: 44)),
            destinations: [
              for (var i = 0; i < _tabs.length; i++)
                NavigationRailDestination(
                  icon: _NavIcon(_tabs[i].$2, active: false, badge: badges[i]),
                  selectedIcon: _NavIcon(_tabs[i].$2, active: true, badge: badges[i]),
                  label: Text(_tabs[i].$1),
                ),
            ],
          ),
          const VerticalDivider(width: 1),
          Expanded(child: child),
        ]),
      );
    }

    return Scaffold(
      backgroundColor: AppColors.backgroundDefault,
      body: child,
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          color: AppColors.backgroundDefault.withValues(alpha: 0.96),
          border: const Border(top: BorderSide(color: AppColors.borderDefault)),
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 68,
            child: Row(children: [
              for (var i = 0; i < _tabs.length; i++)
                Expanded(
                  child: Semantics(
                    selected: i == current,
                    button: true,
                    label: '${_tabs[i].$1}${badges[i] > 0 ? ', ${badges[i]} new' : ''}',
                    excludeSemantics: true,
                    child: InkWell(
                      onTap: () => go(i),
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        _NavIcon(_tabs[i].$2, active: i == current, badge: badges[i]),
                        const Gap(4),
                        Text(_tabs[i].$1,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3),
                            style: AppTypography.caption.copyWith(
                                color: i == current ? AppColors.textAccent : AppColors.textSecondary,
                                fontWeight: i == current ? FontWeight.w700 : FontWeight.w500)),
                      ]),
                    ),
                  ),
                ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _NavIcon extends StatelessWidget {
  const _NavIcon(this.icon, {required this.active, required this.badge});
  final String icon;
  final bool active;
  final int badge;
  @override
  Widget build(BuildContext context) {
    final pill = AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      width: 56,
      height: 30,
      decoration: BoxDecoration(color: active ? AppColors.actionPrimary.withValues(alpha: 0.18) : Colors.transparent, borderRadius: AppRadius.pillAll),
      child: Center(child: AppIcon(icon, size: 22, color: active ? AppColors.textAccent : AppColors.textSecondary)),
    );
    if (badge <= 0) return pill;
    return Badge(
      label: Text(badge > 9 ? '9+' : '$badge', style: AppTypography.caption.copyWith(color: AppColors.textPrimary, fontSize: 10)),
      backgroundColor: AppColors.accentRed,
      offset: const Offset(-8, 0),
      child: pill,
    );
  }
}
