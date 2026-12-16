import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/app_exception.dart';
import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';
import 'basics.dart';
import 'buttons.dart';

/// Empty State component: illustration, title, body and an optional action.
class CcEmptyState extends StatelessWidget {
  const CcEmptyState({super.key, required this.illustration, required this.title, required this.body, this.action, this.onAction,
      this.secondary, this.onSecondary, this.compact = false});
  final String illustration, title, body;
  final String? action, secondary;
  final VoidCallback? onAction, onSecondary;
  final bool compact;

  @override
  Widget build(BuildContext context) => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.s24),
          child: FadeIn(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Illustration(illustration, size: compact ? 88 : 132),
              const Gap(AppSpacing.s20),
              Semantics(header: true, child: Text(title, style: AppTypography.h2, textAlign: TextAlign.center)),
              const Gap(AppSpacing.s8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 340),
                child: Text(body, style: AppTypography.bodyM.copyWith(color: AppColors.textSecondary), textAlign: TextAlign.center),
              ),
              if (action != null) ...[
                const Gap(AppSpacing.s24),
                ConstrainedBox(constraints: const BoxConstraints(maxWidth: 320), child: CcButton(action!, onPressed: onAction)),
              ],
              if (secondary != null) ...[
                const Gap(AppSpacing.s8),
                ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 320),
                    child: CcButton(secondary!, onPressed: onSecondary, variant: BtnVariant.ghost)),
              ],
            ]),
          ),
        ),
      );
}

/// Error states: Offline, Server error, Permission denied, or any coded failure, with Retry.
class CcErrorState extends StatelessWidget {
  const CcErrorState(this.error, {super.key, this.onRetry});
  final Object error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final e = error is AppException ? error as AppException : const AppException('server');
    final (String illus, String title) = switch (e.code) {
      'network' => ('snowflake', "You're offline"),
      'permission_denied' || 'not_organizer' || 'not_member' => ('classified', 'Permission denied'),
      'server' => ('clock', 'Something went wrong'),
      _ => ('envelopeSealed', "That didn't work"),
    };
    return CcEmptyState(illustration: illus, title: title, body: e.message, action: onRetry == null ? null : 'Try again', onAction: onRetry);
  }
}

/// Renders an AsyncValue with consistent loading (skeleton) and error (with retry) states.
class AsyncView<T> extends StatelessWidget {
  const AsyncView(this.value, {super.key, required this.builder, this.onRetry, this.loading});
  final AsyncValue<T> value;
  final Widget Function(T data) builder;
  final VoidCallback? onRetry;
  final Widget? loading;

  @override
  Widget build(BuildContext context) => value.when(
        skipLoadingOnRefresh: true,
        skipLoadingOnReload: true,
        data: builder,
        loading: () => loading ?? const SkeletonList(),
        error: (e, _) => CcErrorState(e, onRetry: onRetry),
      );
}

/// Shimmer-free skeleton (static placeholders keep reduced-motion users comfortable).
class SkeletonList extends StatelessWidget {
  const SkeletonList({super.key, this.count = 5});
  final int count;
  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Loading',
        child: ListView.separated(
          padding: const EdgeInsets.all(AppSpacing.s20),
          physics: const NeverScrollableScrollPhysics(),
          itemCount: count,
          separatorBuilder: (_, __) => const Gap(12),
          itemBuilder: (_, i) => Container(
            height: i == 0 ? 140 : 72,
            decoration: BoxDecoration(color: AppColors.surfaceDefault.withValues(alpha: 0.7), borderRadius: AppRadius.cardAll),
          ),
        ),
      );
}

enum BannerKind { offline, reconnecting, paused, info, warning, error, demo }

/// Inline banner (Offline, Reconnecting, Game paused, Demo data).
class CcBanner extends StatelessWidget {
  const CcBanner(this.kind, this.text, {super.key, this.action, this.onAction});
  final BannerKind kind;
  final String text;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final (String icon, Color c) = switch (kind) {
      BannerKind.offline => ('wifiOff', AppColors.statusWarning),
      BannerKind.reconnecting => ('refresh', AppColors.statusInfo),
      BannerKind.paused => ('pause', AppColors.statusWarning),
      BannerKind.info => ('info', AppColors.statusInfo),
      BannerKind.warning => ('alert', AppColors.statusWarning),
      BannerKind.error => ('alertCircle', AppColors.statusError),
      BannerKind.demo => ('sparkles', AppColors.accentMint),
    };
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: c.withValues(alpha: 0.12),
          borderRadius: AppRadius.mdAll,
          border: Border.all(color: c.withValues(alpha: 0.5)),
        ),
        child: Row(children: [
          AppIcon(icon, size: 18, color: c),
          const Gap(10),
          Expanded(child: Text(text, style: AppTypography.bodyS.copyWith(color: AppColors.textPrimary))),
          if (action != null)
            TextButton(onPressed: onAction, style: TextButton.styleFrom(foregroundColor: c, minimumSize: const Size(48, 40)),
                child: Text(action!, style: AppTypography.labelM)),
        ]),
      ),
    );
  }
}

void showSnack(BuildContext context, String text, {bool error = false, String? action, VoidCallback? onAction}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Row(children: [
        AppIcon(error ? 'alertCircle' : 'circleCheck', size: 18, color: error ? AppColors.statusError : AppColors.statusSuccess),
        const Gap(10),
        Expanded(child: Text(text)),
      ]),
      action: action == null ? null : SnackBarAction(label: action, onPressed: onAction ?? () {}),
    ));
}

/// Runs an action, shows a friendly message for coded failures, returns true on success.
Future<bool> runAction(BuildContext context, Future<void> Function() action, {String? success}) async {
  try {
    await action();
    if (success != null && context.mounted) showSnack(context, success);
    return true;
  } on AppException catch (e) {
    if (context.mounted) showSnack(context, e.message, error: true);
    return false;
  } catch (_) {
    if (context.mounted) showSnack(context, const AppException('server').message, error: true);
    return false;
  }
}

/// Destructive action confirmation (State · Destructive action confirmation).
Future<bool> confirmAction(BuildContext context, {required String title, required String body, required String confirm,
    bool destructive = true, String icon = 'alert'}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      icon: AppIcon(icon, size: 32, color: destructive ? AppColors.statusError : AppColors.accentGold),
      title: Text(title, textAlign: TextAlign.center),
      content: Text(body, textAlign: TextAlign.center, style: AppTypography.bodyM.copyWith(color: AppColors.textSecondary)),
      actionsAlignment: MainAxisAlignment.center,
      actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      actions: [
        Column(mainAxisSize: MainAxisSize.min, children: [
          CcButton(confirm, variant: destructive ? BtnVariant.destructive : BtnVariant.primary, onPressed: () => Navigator.pop(ctx, true)),
          const Gap(8),
          CcButton('Cancel', variant: BtnVariant.ghost, onPressed: () => Navigator.pop(ctx, false)),
        ]),
      ],
    ),
  );
  return ok == true;
}
