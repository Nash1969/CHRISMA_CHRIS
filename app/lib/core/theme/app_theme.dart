import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_colors.dart';
import 'app_radius.dart';
import 'app_theme_extensions.dart';
import 'app_typography.dart';

/// The single CHRISMA CHRIS theme (dark, festive). Built only from generated tokens.
abstract final class AppTheme {
  static ThemeData build({bool reduceMotion = false}) {
    const scheme = ColorScheme(
      brightness: Brightness.dark,
      primary: AppColors.actionPrimary,
      onPrimary: AppColors.textOnAction,
      secondary: AppColors.accentMint,
      onSecondary: AppColors.textOnAction,
      tertiary: AppColors.accentRed,
      onTertiary: AppColors.textPrimary,
      error: AppColors.statusError,
      onError: AppColors.textOnAction,
      surface: AppColors.surfaceDefault,
      onSurface: AppColors.textPrimary,
      surfaceContainerHighest: AppColors.surfaceElevated,
      onSurfaceVariant: AppColors.textSecondary,
      outline: AppColors.borderDefault,
      outlineVariant: AppColors.borderDefault,
    );
    final text = const TextTheme(
      displayLarge: AppTypography.displayL,
      displayMedium: AppTypography.displayM,
      displaySmall: AppTypography.displayS,
      headlineLarge: AppTypography.h1,
      headlineMedium: AppTypography.h2,
      headlineSmall: AppTypography.h3,
      titleLarge: AppTypography.titleL,
      titleMedium: AppTypography.titleM,
      titleSmall: AppTypography.titleS,
      bodyLarge: AppTypography.bodyL,
      bodyMedium: AppTypography.bodyM,
      bodySmall: AppTypography.bodyS,
      labelLarge: AppTypography.labelL,
      labelMedium: AppTypography.labelM,
      labelSmall: AppTypography.caption,
    ).apply(bodyColor: AppColors.textPrimary, displayColor: AppColors.textPrimary);

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,
      scaffoldBackgroundColor: AppColors.backgroundDefault,
      canvasColor: AppColors.backgroundDefault,
      textTheme: text,
      fontFamily: AppFonts.body,
      splashFactory: InkSparkle.splashFactory,
      extensions: [ChrismaTheme.base.copyWith(reduceMotion: reduceMotion)],
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        foregroundColor: AppColors.textPrimary,
        titleTextStyle: AppTypography.h3,
        systemOverlayStyle: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.light,
          systemNavigationBarColor: AppColors.backgroundDefault,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surfaceDefault,
        hintStyle: AppTypography.bodyL.copyWith(color: AppColors.textMuted),
        labelStyle: AppTypography.labelM.copyWith(color: AppColors.textSecondary),
        floatingLabelStyle: AppTypography.labelM.copyWith(color: AppColors.textAccent),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: const OutlineInputBorder(borderRadius: AppRadius.inputAll, borderSide: BorderSide(color: AppColors.borderDefault)),
        enabledBorder: const OutlineInputBorder(borderRadius: AppRadius.inputAll, borderSide: BorderSide(color: AppColors.borderDefault)),
        focusedBorder: const OutlineInputBorder(borderRadius: AppRadius.inputAll, borderSide: BorderSide(color: AppColors.focusRing, width: 2)),
        errorBorder: const OutlineInputBorder(borderRadius: AppRadius.inputAll, borderSide: BorderSide(color: AppColors.statusError, width: 2)),
        focusedErrorBorder: const OutlineInputBorder(borderRadius: AppRadius.inputAll, borderSide: BorderSide(color: AppColors.statusError, width: 2)),
        errorStyle: AppTypography.bodyS.copyWith(color: AppColors.statusError),
      ),
      dividerTheme: const DividerThemeData(color: AppColors.borderDefault, thickness: 1, space: 1),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.surfaceElevated,
        contentTextStyle: AppTypography.bodyM.copyWith(color: AppColors.textPrimary),
        actionTextColor: AppColors.textAccent,
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.mdAll),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.surfaceDefault,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        dragHandleColor: AppColors.textMuted,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.sheet))),
      ),
      dialogTheme: const DialogThemeData(
        backgroundColor: AppColors.surfaceDefault,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: AppRadius.cardLgAll),
        titleTextStyle: AppTypography.h3,
        contentTextStyle: AppTypography.bodyM,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? AppColors.textOnAction : AppColors.textMuted),
        trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? AppColors.actionPrimary : AppColors.surfaceElevated),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(color: AppColors.actionPrimary, linearTrackColor: AppColors.surfaceElevated),
      textSelectionTheme: const TextSelectionThemeData(cursorColor: AppColors.focusRing, selectionHandleColor: AppColors.focusRing),
      pageTransitionsTheme: PageTransitionsTheme(builders: {
        TargetPlatform.android: reduceMotion ? const _NoTransition() : const FadeForwardsPageTransitionsBuilder(),
      }),
    );
  }
}

class _NoTransition extends PageTransitionsBuilder {
  const _NoTransition();
  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) =>
      child;
}
