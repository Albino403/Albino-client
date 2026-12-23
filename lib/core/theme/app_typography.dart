import 'package:albino_client/core/theme/app_colors.dart';
import 'package:flutter/material.dart';

abstract final class AppTypography {
  // 글꼴 파일을 넣지 않아 Windows에서는 기본 한글 글꼴로 보인다.
  // 피그마의 글꼴은 Noto Sans KR이다.
  static const textTheme = TextTheme(
    titleMedium: TextStyle(
      fontSize: 15,
      height: 22 / 15,
      fontWeight: FontWeight.w700,
      color: AppColors.textPrimary,
    ),
    titleSmall: TextStyle(
      fontSize: 14,
      fontWeight: FontWeight.w700,
      color: AppColors.textPrimary,
    ),
    bodyMedium: TextStyle(
      fontSize: 13,
      height: 20 / 13,
      color: AppColors.textSecondary,
    ),
    bodySmall: TextStyle(fontSize: 11, color: AppColors.textTertiary),
    labelLarge: TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
    labelMedium: TextStyle(
      fontSize: 13,
      fontWeight: FontWeight.w500,
      color: AppColors.textPrimary,
    ),
    labelSmall: TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w500,
      color: AppColors.textSecondary,
    ),
  );
}
