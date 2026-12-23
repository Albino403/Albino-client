import 'package:albino_client/core/theme/app_colors.dart';
import 'package:flutter/material.dart';

/// 피그마의 `Violet/…` 그라데이션 스타일.
abstract final class AppGradients {
  /// 창과 대화상자의 바탕. 위가 어둡고 아래로 갈수록 밝다.
  static const background = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [AppColors.night, AppColors.brandDark, AppColors.backgroundApp],
    stops: [0, 0.5, 0.92],
  );

  static const primary = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [AppColors.brandLight, AppColors.brandPrimary],
    stops: [0, 0.75],
  );

  static const soft = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [AppColors.brandSoft, AppColors.lavender],
    stops: [0, 0.75],
  );

  static const danger = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFE0445A), AppColors.dangerDark],
    stops: [0, 0.75],
  );

  static const icon = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [AppColors.lavender, AppColors.brandPrimary],
    stops: [0, 0.8],
  );

  static const preview = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [AppColors.brandDark, AppColors.night],
    stops: [0, 0.65],
  );
}
