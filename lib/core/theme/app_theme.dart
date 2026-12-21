import 'package:albino_client/core/theme/app_colors.dart';
import 'package:albino_client/core/theme/app_radius.dart';
import 'package:albino_client/core/theme/app_typography.dart';
import 'package:flutter/material.dart';

abstract final class AppTheme {
  static const _buttonPadding = EdgeInsets.symmetric(
    horizontal: 18,
    vertical: 10,
  );
  static const _buttonShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(AppRadius.small)),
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
      textTheme: AppTypography.textTheme,
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          padding: _buttonPadding,
          shape: _buttonShape,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          padding: _buttonPadding,
          shape: _buttonShape,
          backgroundColor: AppColors.backgroundSurface,
          foregroundColor: AppColors.textPrimary,
          side: const BorderSide(color: AppColors.borderStrong),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          padding: _buttonPadding,
          shape: _buttonShape,
          backgroundColor: AppColors.backgroundSubtle,
          foregroundColor: AppColors.textSecondary,
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          shape: _buttonShape,
          backgroundColor: AppColors.backgroundSubtle,
          foregroundColor: AppColors.textSecondary,
          selectedBackgroundColor: AppColors.backgroundSurface,
          selectedForegroundColor: AppColors.textPrimary,
          side: const BorderSide(color: AppColors.borderStrong),
        ),
      ),
      useMaterial3: true,
    );
  }
}
