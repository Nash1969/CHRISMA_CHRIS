import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../providers.dart';
import '../theme/app_breakpoints.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';
import 'basics.dart';
import 'buttons.dart';
import 'feedback.dart';

/// Page scaffold used by every screen: brand backdrop, app bar, offline + demo banners, readable max width.
class CcScaffold extends ConsumerWidget {
  const CcScaffold({super.key, required this.body, this.title, this.subtitle, this.actions = const [], this.backdrop = BackdropTone.forest,
      this.ambient = false, this.bottom, this.showBack = true, this.maxWidth = 640, this.padBody = true, this.floating, this.titleWidget,
      this.onBack});
  final Widget body;
  final String? title, subtitle;
  final Widget? titleWidget;
  final List<Widget> actions;
  final BackdropTone backdrop;
  final bool ambient, showBack, padBody;
  final Widget? bottom, floating;
  final double maxWidth;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final online = ref.watch(connectivityProvider).valueOrNull ?? true;
    final demo = ref.watch(repositoryProvider).isDemo;
    // Back-type app bar whenever the screen is not a top-level tab. If there is nothing to pop (opened from a
    // notification or link), Back goes to the logical parent screen instead of disappearing.
    final router = GoRouter.of(context);
    final canPop = showBack;
    void back() {
      if (onBack != null) return onBack!();
      if (router.canPop()) return router.pop();
      router.go(parentLocation(router.routerDelegate.currentConfiguration.uri.path));
    }
    final gutter = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile ? AppSpacing.gutterCompact : AppSpacing.gutter;
    return Scaffold(
      backgroundColor: Colors.transparent,
      extendBodyBehindAppBar: false,
      floatingActionButton: floating,
      bottomNavigationBar: bottom,
      body: CcBackdrop(
        tone: backdrop,
        ambient: ambient,
        child: SafeArea(
          bottom: bottom == null,
          child: Column(children: [
            if (title != null || titleWidget != null || canPop || actions.isNotEmpty)
              // Navigation/Top App Bar: 60dp; Default = h2 title at the gutter, Back = 48dp round back button + titleL.
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 60),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(canPop ? 8 : gutter, 4, 8, 4),
                  child: Row(children: [
                    if (canPop) ...[CcBackButton(onPressed: back), const Gap(8)],
                    Expanded(
                      child: titleWidget ??
                          Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                            if (title != null)
                              Semantics(header: true,
                                  child: Text(title!, style: canPop ? AppTypography.titleL : AppTypography.h2, maxLines: 1, overflow: TextOverflow.ellipsis)),
                            if (subtitle != null)
                              Text(subtitle!, style: AppTypography.caption.copyWith(color: AppColors.textSecondary), maxLines: 1, overflow: TextOverflow.ellipsis),
                          ]),
                    ),
                    ...actions,
                  ]),
                ),
              ),
            if (demo)
              // Not part of the Figma frames: a slim one-line marker so demo data can never pass for real game data.
              Padding(
                padding: EdgeInsets.fromLTRB(gutter, 0, gutter, 4),
                child: Semantics(
                  label: 'Demo data. Fictional players, nothing is saved to a server.',
                  excludeSemantics: true,
                  child: Row(children: [
                    const AppIcon('sparkles', size: 12, color: AppColors.accentMint),
                    const Gap(6),
                    Expanded(child: Text('Demo data · fictional players · nothing is saved',
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTypography.caption.copyWith(color: AppColors.accentMint))),
                  ]),
                ),
              ),
            if (!online)
              Padding(
                padding: EdgeInsets.fromLTRB(gutter, 0, gutter, 6),
                child: const CcBanner(BannerKind.offline, "Offline · showing saved data. Actions will need a connection."),
              ),
            Expanded(
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: maxWidth),
                  child: padBody ? Padding(padding: EdgeInsets.symmetric(horizontal: gutter), child: body) : body,
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Sticky bottom action area (primary button dock).
class BottomDock extends StatelessWidget {
  const BottomDock({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(AppSpacing.s20, 14, AppSpacing.s20, 14),
          decoration: BoxDecoration(
            color: AppColors.backgroundDefault.withValues(alpha: 0.97),
            border: const Border(top: BorderSide(color: AppColors.borderDefault)),
          ),
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                for (var i = 0; i < children.length; i++) ...[if (i > 0) const Gap(10), children[i]],
              ]),
            ),
          ),
        ),
      );
}

/// Scrollable column with bottom padding that clears the nav bar.
class PageList extends StatelessWidget {
  const PageList({super.key, required this.children, this.onRefresh, this.padding = const EdgeInsets.only(top: 8, bottom: 32)});
  final List<Widget> children;
  final Future<void> Function()? onRefresh;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) {
    final list = ListView(padding: padding, physics: const AlwaysScrollableScrollPhysics(), children: children);
    if (onRefresh == null) return list;
    return RefreshIndicator(onRefresh: onRefresh!, color: AppColors.actionPrimary, backgroundColor: AppColors.surfaceDefault, child: list);
  }
}


/// Parent screen for a location, used by Back when there is no page to return to (deep links, notifications).
String parentLocation(String path) {
  if (path == '/login' || path == '/register') return '/welcome';
  final segs = Uri.parse(path).pathSegments.where((s) => s.isNotEmpty).toList();
  if (segs.length >= 3 && segs.first == 'g') return '/${segs.sublist(0, segs.length - 1).join('/')}';
  return '/groups';
}
