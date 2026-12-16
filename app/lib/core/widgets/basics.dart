import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:lottie/lottie.dart';

import '../theme/app_colors.dart';
import '../theme/app_durations.dart';
import '../theme/app_radius.dart';
import '../theme/app_shadows.dart';
import '../theme/app_spacing.dart';
import '../theme/app_theme_extensions.dart';
import '../theme/app_typography.dart';

/// Lucide icon from assets/icons (the Phase 1 icon set), tinted to any colour.
class AppIcon extends StatelessWidget {
  const AppIcon(this.name, {super.key, this.size = 20, this.color = AppColors.textPrimary, this.semanticLabel});
  final String name;
  final double size;
  final Color color;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) => SvgPicture.asset(
        'assets/icons/$name.svg',
        width: size,
        height: size,
        colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
        semanticsLabel: semanticLabel,
        excludeFromSemantics: semanticLabel == null,
      );
}

/// Illustration or brand mark from the Phase 1 SVG set.
class Illustration extends StatelessWidget {
  const Illustration(this.name, {super.key, this.size = 120, this.folder = 'illustrations', this.semanticLabel});
  final String name, folder;
  final double size;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) => SvgPicture.asset('assets/$folder/$name.svg',
      width: size, height: size, semanticsLabel: semanticLabel, excludeFromSemantics: semanticLabel == null);
}

/// One of the 20 Phase 1 Lottie animations. With reduced motion it shows a single still frame instead.
class AppLottie extends StatefulWidget {
  const AppLottie(this.name, {super.key, this.size, this.repeat = false, this.stillAt = 1.0, this.fit = BoxFit.contain, this.onDone,
      this.hide = const []});
  final String name;
  final double? size;
  final bool repeat;
  /// Progress (0..1) of the frame shown when motion is reduced.
  final double stillAt;
  final BoxFit fit;
  final VoidCallback? onDone;
  /// Layers of the Phase 1 composition that carry sample content (names, numerals) and are drawn live by the screen instead.
  final List<String> hide;

  @override
  State<AppLottie> createState() => _AppLottieState();
}

LottieDelegates _hidden(List<String> extra) =>
    LottieDelegates(values: [for (final l in ['Background', ...extra]) ValueDelegate.transformOpacity([l], value: 0)]);

class _AppLottieState extends State<AppLottie> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final still = context.reduceMotion;
    return ExcludeSemantics(
      child: Lottie.asset(
        'assets/lottie/${widget.name}.json',
        controller: _c,
        // Phase 1 motion files carry a solid "Background" layer for the design-review renders. In the app every
        // animation sits on its own screen backdrop, so that layer is hidden at runtime (the asset files stay unchanged).
        delegates: _hidden(widget.hide),
        width: widget.size,
        height: widget.size,
        fit: widget.fit,
        onLoaded: (comp) {
          _c.duration = comp.duration;
          if (still) {
            _c.value = widget.stillAt;
            widget.onDone?.call();
          } else if (widget.repeat) {
            _c.repeat();
          } else {
            _c.forward().whenComplete(() => widget.onDone?.call());
          }
        },
      ),
    );
  }
}

/// Small uppercase label (Label/Small token).
class Eyebrow extends StatelessWidget {
  const Eyebrow(this.text, {super.key, this.color = AppColors.textAccent});
  final String text;
  final Color color;
  @override
  Widget build(BuildContext context) => Text(text.toUpperCase(), style: AppTypography.labelS.copyWith(color: color));
}

enum CardTone { normal, elevated, paper, mystery, celebration, outline }

/// Card surface (Card/Default, Elevated, Paper, Mystery, Celebration).
class CcCard extends StatelessWidget {
  const CcCard({super.key, required this.child, this.tone = CardTone.normal, this.padding = const EdgeInsets.all(AppSpacing.s16),
      this.onTap, this.semanticLabel, this.glow = false, this.radius = AppRadius.card});
  final Widget child;
  final CardTone tone;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  final String? semanticLabel;
  final bool glow;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final t = ChrismaTheme.of(context);
    final (Color bg, Color border, List<BoxShadow> shadow) = switch (tone) {
      CardTone.normal => (AppColors.surfaceDefault, AppColors.borderDefault, AppShadows.card),
      CardTone.elevated => (AppColors.surfaceElevated, AppColors.borderDefault, AppShadows.elevated),
      CardTone.paper => (t.paper, t.paperBorder, AppShadows.paper),
      CardTone.mystery => (t.mystery, t.mysteryElevated, AppShadows.card),
      CardTone.celebration => (t.celebration, AppColors.accentMint.withValues(alpha: 0.35), AppShadows.glowMint),
      CardTone.outline => (Colors.transparent, AppColors.borderDefault, const <BoxShadow>[]),
    };
    final br = BorderRadius.circular(radius);
    Widget body = DecoratedBox(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: br,
        border: Border.all(color: border, width: 1),
        boxShadow: [...shadow, if (glow) ...AppShadows.glowGold],
      ),
      child: Padding(padding: padding, child: DefaultTextStyle.merge(
          style: TextStyle(color: tone == CardTone.paper ? t.onPaper : AppColors.textPrimary), child: child)),
    );
    if (onTap != null) {
      body = Material(
        color: Colors.transparent,
        borderRadius: br,
        child: InkWell(borderRadius: br, onTap: onTap, child: body),
      );
    }
    return Semantics(container: true, button: onTap != null, label: semanticLabel, child: body);
  }
}

enum BackdropTone { forest, mystery, aurora, paper }

/// Full-screen background with the brand gradient and optional ambient snowfall.
class CcBackdrop extends StatelessWidget {
  const CcBackdrop({super.key, required this.child, this.tone = BackdropTone.forest, this.ambient = false});
  final Widget child;
  final BackdropTone tone;
  final bool ambient;

  // Theme decorations follow the Phase 1 screen shell (shell.ts `decorate`): midnight = gold glow + faint snowflake,
  // mystery = mint vignette + faint fingerprint, aurora = aurora ribbon + particles, paper = warm seal glow.
  @override
  Widget build(BuildContext context) {
    final bg = switch (tone) {
      BackdropTone.forest => AppColors.backgroundDefault,
      BackdropTone.mystery => AppColors.backgroundMystery,
      BackdropTone.aurora => AppColors.backgroundAurora,
      BackdropTone.paper => AppColors.backgroundPaper,
    };
    return ColoredBox(
      color: bg,
      child: LayoutBuilder(builder: (context, box) {
        final w = box.maxWidth, h = box.maxHeight;
        Widget svg(String name, double size, double opacity) =>
            Opacity(opacity: opacity, child: SvgPicture.asset('assets/illustrations/$name.svg', width: size, fit: BoxFit.contain));
        Widget glow(double size, Color color, double alpha) => Container(
            width: size, height: size,
            decoration: BoxDecoration(shape: BoxShape.circle,
                gradient: RadialGradient(colors: [color.withValues(alpha: alpha), color.withValues(alpha: 0)])));
        final decor = <Widget>[
          if (tone == BackdropTone.forest) ...[
            Positioned(left: w - 260, top: -200, child: glow(420, AppColors.accentGold, 0.13)),
            Positioned(left: -40, top: h * 0.55, child: svg('snowflake', 120, 0.05)),
          ],
          if (tone == BackdropTone.mystery) ...[
            Positioned(left: -w * 0.3, top: -w * 0.6, child: glow(w * 1.6, AppColors.accentMint, 0.06)),
            Positioned(left: w - 180, top: h - 300, child: svg('fingerprint', 260, 0.05)),
          ],
          if (tone == BackdropTone.aurora) ...[
            Positioned(left: -w * 0.1, top: -20, child: svg('aurora', w * 1.2, 0.9)),
            Positioned(left: 0, top: h * 0.3, child: svg('particles', w < 600 ? w : 600, 0.8)),
          ],
          if (tone == BackdropTone.paper) Positioned(left: -160, top: h - 260, child: glow(380, AppColors.accentRed, 0.18)),
        ];
        return Stack(fit: StackFit.expand, children: [
          IgnorePointer(child: ExcludeSemantics(child: Stack(clipBehavior: Clip.hardEdge, children: decor))),
          if (ambient && !context.reduceMotion)
            const Positioned.fill(child: IgnorePointer(child: Opacity(opacity: 0.55, child: AppLottie('ambient-snowfall', repeat: true, fit: BoxFit.cover)))),
          child,
        ]);
      }),
    );
  }
}

/// Fade + small rise on first build (skipped with reduced motion).
class FadeIn extends StatelessWidget {
  const FadeIn({super.key, required this.child, this.delay = Duration.zero, this.offset = 12});
  final Widget child;
  final Duration delay;
  final double offset;

  @override
  Widget build(BuildContext context) {
    if (context.reduceMotion) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: AppDurations.slow + delay,
      curve: Interval(delay.inMilliseconds / (AppDurations.slow + delay).inMilliseconds, 1, curve: Curves.easeOutCubic),
      builder: (context, v, c) => Opacity(opacity: v, child: Transform.translate(offset: Offset(0, (1 - v) * offset), child: c)),
      child: child,
    );
  }
}

class Gap extends StatelessWidget {
  const Gap(this.size, {super.key});
  final double size;
  @override
  Widget build(BuildContext context) => SizedBox(width: size, height: size);
}

/// Section title with optional trailing action (Section Header component).
class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.action, this.onAction, this.eyebrow});
  final String title;
  final String? action, eyebrow;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: AppSpacing.s24, bottom: AppSpacing.s12),
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (eyebrow != null) ...[Eyebrow(eyebrow!), const Gap(4)],
              Semantics(header: true, child: Text(title, style: AppTypography.h3)),
            ]),
          ),
          if (action != null)
            TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(foregroundColor: AppColors.textAccent, minimumSize: const Size(48, 48)),
              child: Text(action!, style: AppTypography.labelM),
            ),
        ]),
      );
}
