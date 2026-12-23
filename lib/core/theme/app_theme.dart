import 'package:albino_client/core/theme/app_buttons.dart';
import 'package:albino_client/core/theme/app_colors.dart';
import 'package:albino_client/core/theme/app_radius.dart';
import 'package:albino_client/core/theme/app_typography.dart';
import 'package:flutter/material.dart';

abstract final class AppTheme {
  static const _buttonPadding = EdgeInsets.symmetric(
    horizontal: 18,
    vertical: 10,
  );

  static ThemeData light() {
    return ThemeData(
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.brandPrimary,
        primary: AppColors.brandPrimary,
        onPrimary: AppColors.textInverse,
        surface: AppColors.backgroundSurface,
        onSurface: AppColors.textPrimary,
        error: AppColors.danger,
      ),
      scaffoldBackgroundColor: AppColors.backgroundApp,
      fontFamily: AppTypography.family,
      fontFamilyFallback: AppTypography.fallback,
      textTheme: AppTypography.textTheme,
      dialogTheme: const DialogThemeData(
        backgroundColor: AppColors.backgroundSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(AppRadius.card)),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: AppButtons.primary(padding: _buttonPadding),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: AppButtons.soft(padding: _buttonPadding),
      ),
      textButtonTheme: TextButtonThemeData(
        style: AppButtons.soft(padding: _buttonPadding),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          shape: const StadiumBorder(),
          backgroundColor: AppColors.backgroundSubtle,
          foregroundColor: AppColors.textSecondary,
          selectedBackgroundColor: AppColors.brandPrimary,
          selectedForegroundColor: AppColors.textInverse,
          side: const BorderSide(color: AppColors.borderStrong),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: const WidgetStatePropertyAll(AppColors.textInverse),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? AppColors.brandPrimary
              : AppColors.borderStrong,
        ),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      useMaterial3: true,
    );
  }
}
