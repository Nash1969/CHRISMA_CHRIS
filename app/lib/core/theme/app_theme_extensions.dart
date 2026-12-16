import 'package:flutter/material.dart';

import 'app_colors.dart';

/// Surfaces the Material ColorScheme has no slot for (paper, mystery, celebration) plus motion preference.
@immutable
class ChrismaTheme extends ThemeExtension<ChrismaTheme> {
  const ChrismaTheme({
    required this.paper,
    required this.onPaper,
    required this.onPaperAccent,
    required this.paperBorder,
    required this.mystery,
    required this.mysteryElevated,
    required this.celebration,
    required this.reduceMotion,
  });

  final Color paper, onPaper, onPaperAccent, paperBorder, mystery, mysteryElevated, celebration;

  /// True when the user (in Settings) or the OS asked for reduced motion. Animations must then be skipped
  /// or replaced by a static frame (see AppLottie).
  final bool reduceMotion;

  static const base = ChrismaTheme(
    paper: AppColors.surfacePaper,
    onPaper: AppColors.textOnPaper,
    onPaperAccent: AppColors.textOnPaperAccent,
    paperBorder: AppColors.borderPaper,
    mystery: AppColors.surfaceMystery,
    mysteryElevated: AppColors.surfaceMysteryElevated,
    celebration: AppColors.surfaceCelebration,
    reduceMotion: false,
  );

  static ChrismaTheme of(BuildContext context) => Theme.of(context).extension<ChrismaTheme>() ?? base;

  @override
  ChrismaTheme copyWith({bool? reduceMotion}) => ChrismaTheme(
        paper: paper,
        onPaper: onPaper,
        onPaperAccent: onPaperAccent,
        paperBorder: paperBorder,
        mystery: mystery,
        mysteryElevated: mysteryElevated,
        celebration: celebration,
        reduceMotion: reduceMotion ?? this.reduceMotion,
      );

  @override
  ChrismaTheme lerp(ThemeExtension<ChrismaTheme>? other, double t) => other is ChrismaTheme && t >= 0.5 ? other : this;
}

extension ReduceMotionX on BuildContext {
  bool get reduceMotion => ChrismaTheme.of(this).reduceMotion || MediaQuery.maybeDisableAnimationsOf(this) == true;
}
