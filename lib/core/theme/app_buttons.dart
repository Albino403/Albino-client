import 'package:albino_client/core/theme/app_colors.dart';
import 'package:albino_client/core/theme/app_gradients.dart';
import 'package:albino_client/core/theme/app_typography.dart';
import 'package:flutter/material.dart';

/// 그라데이션을 채운 알약 모양 버튼.
abstract final class AppButtons {
  static ButtonStyle primary({
    Size minimumSize = const Size(0, 40),
    EdgeInsetsGeometry padding = _padding,
    double fontSize = 14,
  }) => _style(
    AppGradients.primary,
    AppColors.textInverse,
    minimumSize,
    padding,
    fontSize,
  );

  static ButtonStyle soft({
    Size minimumSize = const Size(0, 40),
    EdgeInsetsGeometry padding = _padding,
    double fontSize = 14,
  }) => _style(
    AppGradients.soft,
    AppColors.brandDark,
    minimumSize,
    padding,
    fontSize,
  );

  static ButtonStyle danger({
    Size minimumSize = const Size(0, 40),
    EdgeInsetsGeometry padding = _padding,
    double fontSize = 14,
  }) => _style(
    AppGradients.danger,
    AppColors.textInverse,
    minimumSize,
    padding,
    fontSize,
  );

  static const _padding = EdgeInsets.symmetric(horizontal: 18);

  static ButtonStyle _style(
    Gradient gradient,
    Color foreground,
    Size minimumSize,
    EdgeInsetsGeometry padding,
    double fontSize,
  ) => ButtonStyle(
    minimumSize: WidgetStatePropertyAll(minimumSize),
    padding: WidgetStatePropertyAll(padding),
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    shape: const WidgetStatePropertyAll(StadiumBorder()),
    side: const WidgetStatePropertyAll(BorderSide.none),
    elevation: const WidgetStatePropertyAll(0),
    backgroundColor: const WidgetStatePropertyAll(Colors.transparent),
    overlayColor: const WidgetStatePropertyAll(Colors.transparent),
    foregroundColor: WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.disabled)
          ? AppColors.textSecondary
          : foreground,
    ),
    textStyle: WidgetStatePropertyAll(
      AppTypography.base.copyWith(fontSize: fontSize),
    ),
    backgroundBuilder: (context, states, child) =>
        _background(gradient, foreground, states, child),
  );

  /// 배경이 잉크 효과를 덮으므로 누름, 가리킴, 초점 상태를 직접 그린다.
  static Widget _background(
    Gradient gradient,
    Color foreground,
    Set<WidgetState> states,
    Widget? child,
  ) {
    if (states.contains(WidgetState.disabled)) {
      return DecoratedBox(
        decoration: const ShapeDecoration(
          color: AppColors.disabled,
          shape: StadiumBorder(),
        ),
        child: child,
      );
    }
    final shade = states.contains(WidgetState.pressed)
        ? 0.16
        : states.contains(WidgetState.hovered)
        ? 0.08
        : 0.0;
    return DecoratedBox(
      decoration: ShapeDecoration(
        gradient: gradient,
        shape: const StadiumBorder(),
      ),
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: AppColors.night.withValues(alpha: shade),
          shape: StadiumBorder(
            side: states.contains(WidgetState.focused)
                ? BorderSide(color: foreground, width: 2)
                : BorderSide.none,
          ),
        ),
        child: child,
      ),
    );
  }
}
