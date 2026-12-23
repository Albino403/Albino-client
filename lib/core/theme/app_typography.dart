import 'package:albino_client/core/theme/app_colors.dart';
import 'package:flutter/material.dart';

abstract final class AppTypography {
  static const family = 'Jua';

  /// Jua에 없는 기호를 표시한다.
  static const fallback = ['Noto Sans KR'];

  /// Jua는 굵기가 하나뿐이다. 굵기를 지정하면 글자가 번져 보인다.
  static const base = TextStyle(
    fontFamily: family,
    fontFamilyFallback: fallback,
    fontWeight: FontWeight.w400,
    letterSpacing: 0,
  );

  static const textTheme = TextTheme(
    titleMedium: TextStyle(
      fontSize: 15,
      height: 22 / 15,
      fontWeight: FontWeight.w400,
      color: AppColors.textPrimary,
    ),
    titleSmall: TextStyle(
      fontSize: 14,
      fontWeight: FontWeight.w400,
      color: AppColors.textPrimary,
    ),
    bodyMedium: TextStyle(
      fontSize: 13,
      height: 20 / 13,
      color: AppColors.textSecondary,
    ),
    bodySmall: TextStyle(fontSize: 11, color: AppColors.textSecondary),
    labelLarge: TextStyle(fontSize: 14, fontWeight: FontWeight.w400),
    labelMedium: TextStyle(
      fontSize: 13,
      fontWeight: FontWeight.w400,
      color: AppColors.textPrimary,
    ),
    labelSmall: TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w400,
      color: AppColors.textSecondary,
    ),
  );
}
