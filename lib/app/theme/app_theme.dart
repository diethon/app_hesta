import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_colors.dart';
import 'app_radius.dart';
import 'app_typography.dart';

abstract final class AppTheme {
  static ThemeData light() {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: AppColors.primaryFill,
      brightness: Brightness.light,
      primary: AppColors.primary,
      onPrimary: Colors.white,
      primaryContainer: AppColors.primaryContainer,
      onPrimaryContainer: AppColors.primary,
      secondary: AppColors.auroraMintOnLight,
      secondaryContainer: AppColors.successSoft,
      onSecondaryContainer: AppColors.auroraMintOnLight,
      surface: AppColors.surface,
      surfaceContainerLowest: AppColors.surfaceContainerLowest,
      surfaceContainerLow: AppColors.surfaceContainerLow,
      surfaceContainer: AppColors.surfaceContainer,
      surfaceContainerHigh: AppColors.surfaceContainerHigh,
      surfaceContainerHighest: AppColors.surfaceContainerHighest,
      onSurface: AppColors.ink,
      onSurfaceVariant: AppColors.onSurfaceVariant,
      outline: AppColors.outline,
      outlineVariant: AppColors.outlineVariant,
      error: AppColors.error,
      errorContainer: AppColors.errorSoft,
      onErrorContainer: AppColors.error,
      inverseSurface: AppColors.ink,
      onInverseSurface: Colors.white,
    );

    return _base(
      colorScheme: colorScheme,
      textColor: AppColors.ink,
      scaffold: AppColors.background,
      cardColor: AppColors.surface,
      inputFill: AppColors.surface,
      inputBorder: AppColors.outlineVariant,
      sheetColor: AppColors.surface,
    );
  }

  static ThemeData dark() {
    const darkPrimary = Color(0xFF1B1B1F);
    final colorScheme = ColorScheme.fromSeed(
      seedColor: darkPrimary,
      brightness: Brightness.dark,
      primary: darkPrimary,
      onPrimary: Colors.white,
      secondary: const Color(0xFF2FB463),
      surface: AppColors.auroraCanvasMid,
      error: const Color(0xFFE5484D),
    );

    return _base(
      colorScheme: colorScheme,
      textColor: AppColors.onDark,
      scaffold: AppColors.auroraCanvasTop,
      cardColor: AppColors.auroraCanvasMid,
      inputFill: Colors.white.withValues(alpha: 0.06),
      inputBorder: Colors.white.withValues(alpha: 0.14),
      sheetColor: AppColors.darkSurface,
    );
  }

  static ThemeData _base({
    required ColorScheme colorScheme,
    required Color textColor,
    required Color scaffold,
    required Color cardColor,
    required Color inputFill,
    required Color inputBorder,
    required Color sheetColor,
  }) {
    final isLight = colorScheme.brightness == Brightness.light;
    final buttonFill = isLight ? AppColors.primaryFill : colorScheme.primary;
    final buttonText = isLight
        ? AppColors.onPrimaryFill
        : colorScheme.onPrimary;
    final textTheme = AppTypography.textTheme(textColor);
    final rounded = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.lg),
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: scaffold,
      textTheme: textTheme,
      splashFactory: NoSplash.splashFactory,
      dividerColor: isLight
          ? AppColors.outlineVariant
          : textColor.withValues(alpha: 0.08),
      textSelectionTheme: isLight
          ? const TextSelectionThemeData(
              cursorColor: AppColors.primary,
              selectionColor: AppColors.primarySoft,
              selectionHandleColor: AppColors.primary,
            )
          : null,
      appBarTheme: AppBarTheme(
        elevation: 0,
        centerTitle: false,
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        foregroundColor: textColor,
        systemOverlayStyle: isLight ? SystemUiOverlayStyle.dark : null,
        titleTextStyle: textTheme.titleLarge,
      ),
      cardTheme: CardThemeData(
        color: cardColor,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: buttonFill,
          foregroundColor: buttonText,
          shape: rounded,
          textStyle: textTheme.labelLarge,
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          elevation: 0,
          backgroundColor: buttonFill,
          foregroundColor: buttonText,
          shape: rounded,
          textStyle: textTheme.labelLarge,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: textColor,
          side: BorderSide(color: textColor.withValues(alpha: 0.16)),
          shape: rounded,
          textStyle: textTheme.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: colorScheme.primary,
          textStyle: textTheme.labelLarge,
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: sheetColor,
        surfaceTintColor: Colors.transparent,
        showDragHandle: false,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: sheetColor,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isLight ? AppColors.ink : colorScheme.primary,
        contentTextStyle: textTheme.bodyMedium?.copyWith(color: Colors.white),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
        ),
      ),
      chipTheme: ChipThemeData(
        shape: const StadiumBorder(),
        side: BorderSide(color: textColor.withValues(alpha: 0.08)),
        labelStyle: textTheme.labelMedium,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: const WidgetStatePropertyAll(Colors.white),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? colorScheme.primary
              : textColor.withValues(alpha: 0.14),
        ),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: colorScheme.primary,
        thumbColor: Colors.white,
        inactiveTrackColor: textColor.withValues(alpha: 0.1),
        overlayColor: colorScheme.primary.withValues(alpha: 0.12),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: colorScheme.primary,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: inputFill,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          borderSide: BorderSide(color: inputBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          borderSide: BorderSide(color: inputBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          borderSide: BorderSide(color: colorScheme.primary, width: 1.4),
        ),
      ),
    );
  }
}
