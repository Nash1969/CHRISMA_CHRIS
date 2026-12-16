import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_typography.dart';
import 'basics.dart';

/// Phase 1 Button types: Primary (gold fill), Secondary (elevated fill + line), Outline (gold border), Ghost (gold text
/// only), Destructive (red fill). `paper` is the seal-red button used on paper cards.
enum BtnVariant { primary, secondary, outline, ghost, destructive, paper }

enum BtnSize { large, medium, small }

/// Button/Primary, Secondary, Ghost, Destructive. Minimum touch target 48dp; shows a spinner while [loading].
class CcButton extends StatelessWidget {
  const CcButton(this.label, {super.key, this.onPressed, this.variant = BtnVariant.primary, this.size = BtnSize.large,
      this.icon, this.trailingIcon, this.loading = false, this.expand = true, this.semanticLabel});
  final String label;
  final VoidCallback? onPressed;
  final BtnVariant variant;
  final BtnSize size;
  final String? icon, trailingIcon;
  final bool loading, expand;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final disabled = onPressed == null || loading;
    final (Color bg, Color fg, Color border) = switch (variant) {
      BtnVariant.primary => (AppColors.actionPrimary, AppColors.textOnAction, AppColors.actionPrimary),
      BtnVariant.secondary => (AppColors.actionSecondary, AppColors.textPrimary, AppColors.borderDefault),
      BtnVariant.outline => (Colors.transparent, AppColors.textAccent, AppColors.accentGold),
      BtnVariant.ghost => (Colors.transparent, AppColors.textAccent, Colors.transparent),
      BtnVariant.destructive => (AppColors.actionDestructive, AppColors.textPrimary, AppColors.actionDestructive),
      BtnVariant.paper => (AppColors.textOnPaperAccent, AppColors.surfacePaper, AppColors.textOnPaperAccent),
    };
    // Large 58 / Medium 52 / Small 48 (touch target), radius 14, Large label 16 SemiBold.
    final h = switch (size) { BtnSize.large => 58.0, BtnSize.medium => 52.0, BtnSize.small => 48.0 };
    final style = size == BtnSize.small
        ? AppTypography.labelM
        : size == BtnSize.large
            ? AppTypography.labelL.copyWith(fontSize: 16, fontWeight: FontWeight.w600)
            : AppTypography.labelL;
    final transparent = variant == BtnVariant.ghost || variant == BtnVariant.outline;
    final content = Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
      if (loading)
        SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2, color: fg))
      else if (icon != null)
        AppIcon(icon!, size: 18, color: disabled ? AppColors.textDisabled : fg),
      if (loading || icon != null) const SizedBox(width: 8),
      Flexible(child: Text(label, style: style.copyWith(color: disabled && !loading ? AppColors.textDisabled : fg),
          overflow: TextOverflow.ellipsis, maxLines: 1)),
      if (trailingIcon != null && !loading) ...[const SizedBox(width: 8), AppIcon(trailingIcon!, size: 18, color: fg)],
    ]);
    return Semantics(
      button: true,
      enabled: !disabled,
      label: semanticLabel ?? label,
      excludeSemantics: true,
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: h < 48 ? 48 : h, minWidth: expand ? double.infinity : 48),
        child: Center(
          heightFactor: 1,
          child: SizedBox(
            height: h,
            width: expand ? double.infinity : null,
            child: DecoratedBox(
              decoration: const BoxDecoration(borderRadius: AppRadius.buttonAll),
              child: Material(
                color: disabled && !loading ? (transparent ? Colors.transparent : AppColors.actionDisabled) : bg,
                shape: RoundedRectangleBorder(borderRadius: AppRadius.buttonAll,
                    side: variant == BtnVariant.ghost
                        ? BorderSide.none
                        : BorderSide(color: disabled && !loading ? AppColors.borderDefault : border, width: 1.5)),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: disabled ? null : onPressed,
                  child: Padding(padding: EdgeInsets.symmetric(horizontal: switch (size) { BtnSize.small => 16, BtnSize.medium => 20, BtnSize.large => 28 }), child: content),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Round icon button with a 48dp target and required tooltip/label.
class CcIconButton extends StatelessWidget {
  const CcIconButton(this.icon, {super.key, required this.tooltip, this.onPressed, this.color = AppColors.textPrimary,
      this.filled = false, this.badge = 0});
  final String icon, tooltip;
  final VoidCallback? onPressed;
  final Color color;
  final bool filled;
  final int badge;

  @override
  Widget build(BuildContext context) {
    final btn = IconButton(
      onPressed: onPressed,
      tooltip: tooltip,
      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
      style: filled ? IconButton.styleFrom(backgroundColor: AppColors.surfaceElevated, side: const BorderSide(color: AppColors.borderDefault)) : null,
      icon: AppIcon(icon, size: 22, color: onPressed == null ? AppColors.textDisabled : color, semanticLabel: tooltip),
    );
    if (badge <= 0) return btn;
    return Badge(
      label: Text(badge > 9 ? '9+' : '$badge', style: AppTypography.caption.copyWith(color: AppColors.textPrimary)),
      backgroundColor: AppColors.accentRed,
      offset: const Offset(-6, 6),
      child: btn,
    );
  }
}


/// Navigation/Back Button: 48×48 circle, ivory 6% fill (12% pressed), 22dp back icon.
class CcBackButton extends StatelessWidget {
  const CcBackButton({super.key, required this.onPressed});
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: 'Back',
        excludeSemantics: true,
        child: Material(
          color: AppColors.textPrimary.withValues(alpha: 0.06),
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            splashColor: AppColors.textPrimary.withValues(alpha: 0.12),
            child: const SizedBox(width: 48, height: 48, child: Center(child: AppIcon('back', size: 22, color: AppColors.textPrimary))),
          ),
        ),
      );
}
