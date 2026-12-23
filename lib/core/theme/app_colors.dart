import 'package:flutter/material.dart';

/// 피그마 "Albino MVP · Violet" 화면의 색상.
abstract final class AppColors {
  static const brandPrimary = Color(0xFF5B2EFF);
  static const brandDark = Color(0xFF4B2BD6);
  static const brandLight = Color(0xFF9267F7);
  static const brandSoft = Color(0xFFF1ECFF);
  static const lavender = Color(0xFFC9B8FF);
  static const night = Color(0xFF170A40);

  static const textPrimary = Color(0xFF1A1233);
  static const textSecondary = Color(0xFF6F6A8A);
  static const textTertiary = Color(0xFF9A94B3);
  static const textInverse = Color(0xFFFFFFFF);

  /// 어두운 배경 위의 보조 글자.
  static const textInverseMuted = Color(0xD9FFFFFF);

  static const backgroundApp = Color(0xFFF6F2FF);
  static const backgroundSurface = Color(0xFFFFFFFF);
  static const backgroundSubtle = Color(0xFFF1ECFF);
  static const disabled = Color(0xFFEBE7F6);

  static const borderDefault = Color(0xFFE4DEF5);
  static const borderStrong = Color(0xFFD9D3EE);

  static const success = Color(0xFF12A27A);
  static const successSoft = Color(0xFFE5F6F0);
  static const warning = Color(0xFFC27C0E);
  static const warningSoft = Color(0xFFFDF3E1);
  static const danger = Color(0xFFD93A3A);
  static const dangerDark = Color(0xFFA81F3A);
  static const dangerSoft = Color(0xFFFFF0F0);
}
