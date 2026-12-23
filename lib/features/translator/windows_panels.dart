import 'package:albino_client/core/theme/app_buttons.dart';
import 'package:albino_client/core/theme/app_colors.dart';
import 'package:albino_client/core/theme/app_gradients.dart';
import 'package:albino_client/core/theme/app_radius.dart';
import 'package:albino_client/core/theme/app_typography.dart';
import 'package:albino_client/features/translator/desktop_panels.dart';
import 'package:flutter/material.dart';

/// Colors of the Figma "Windows Desktop · Violet" frames.
abstract final class WindowsColors {
  static const accent = AppColors.brandPrimary;
  static const accentSoft = AppColors.brandSoft;
  static const text = AppColors.textPrimary;
  static const muted = AppColors.textSecondary;
  static const surface = AppColors.backgroundApp;
  static const border = AppColors.borderDefault;
  static const fieldBorder = AppColors.borderStrong;
  static const danger = AppColors.danger;
  static const dangerSoft = AppColors.dangerSoft;
  static const running = AppColors.success;
  static const runningSoft = AppColors.successSoft;
  static const warning = AppColors.warning;
  static const warningSoft = AppColors.warningSoft;
}

/// Applies the frame's font and ink to a preview subtree.
class WindowsTheme extends StatelessWidget {
  const WindowsTheme({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) => Theme(
    data: Theme.of(context).copyWith(
      textTheme: figmaTextTheme(context, color: WindowsColors.text),
      colorScheme: Theme.of(
        context,
      ).colorScheme.copyWith(primary: WindowsColors.accent),
    ),
    child: child,
  );
}

class WindowsCard extends StatelessWidget {
  const WindowsCard({
    required this.child,
    this.padding = EdgeInsets.zero,
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    clipBehavior: Clip.antiAlias,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.card),
    ),
    child: Padding(padding: padding, child: child),
  );
}

/// A window or dialog: a title on the gradient, a white panel for the content
/// and the buttons below it.
class WindowsFrame extends StatelessWidget {
  const WindowsFrame({
    required this.header,
    required this.body,
    this.footer,
    this.fill = false,
    this.rounded = true,
    super.key,
  });

  final Widget header;
  final Widget body;
  final Widget? footer;

  /// Whether the panel takes all the height that is left.
  final bool fill;

  /// False when the frame covers a whole window.
  final bool rounded;

  @override
  Widget build(BuildContext context) => Container(
    clipBehavior: rounded ? Clip.antiAlias : Clip.none,
    decoration: BoxDecoration(
      gradient: AppGradients.background,
      borderRadius: rounded ? BorderRadius.circular(AppRadius.card) : null,
    ),
    child: Material(
      type: MaterialType.transparency,
      child: Column(
        mainAxisSize: fill ? MainAxisSize.max : MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DefaultTextStyle.merge(
            style: const TextStyle(color: AppColors.textInverse),
            child: header,
          ),
          Flexible(
            fit: fill ? FlexFit.tight : FlexFit.loose,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: WindowsCard(child: body),
            ),
          ),
          footer ?? const SizedBox(height: 8),
        ],
      ),
    ),
  );
}

enum WindowsButtonKind { primary, secondary, danger }

class WindowsButton extends StatelessWidget {
  const WindowsButton(
    this.label, {
    required this.onPressed,
    this.width,
    this.kind = WindowsButtonKind.secondary,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final double? width;
  final WindowsButtonKind kind;

  @override
  Widget build(BuildContext context) {
    const size = Size(0, 38);
    const padding = EdgeInsets.symmetric(horizontal: 8);
    return SizedBox(
      width: width,
      height: 38,
      child: TextButton(
        style: switch (kind) {
          WindowsButtonKind.primary => AppButtons.primary(
            minimumSize: size,
            padding: padding,
            fontSize: 13,
          ),
          WindowsButtonKind.secondary => AppButtons.soft(
            minimumSize: size,
            padding: padding,
            fontSize: 13,
          ),
          WindowsButtonKind.danger => AppButtons.danger(
            minimumSize: size,
            padding: padding,
            fontSize: 13,
          ),
        },
        onPressed: onPressed,
        child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
    );
  }
}

class WindowsBadge extends StatelessWidget {
  const WindowsBadge(
    this.label, {
    this.color = WindowsColors.accent,
    this.background = WindowsColors.accentSoft,
    super.key,
  });

  const WindowsBadge.running(String label, {Key? key})
    : this(
        label,
        color: WindowsColors.running,
        background: WindowsColors.runningSoft,
        key: key,
      );

  const WindowsBadge.warning(String label, {Key? key})
    : this(
        label,
        color: WindowsColors.warning,
        background: WindowsColors.warningSoft,
        key: key,
      );

  final String label;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) => Container(
    height: 24,
    padding: const EdgeInsets.symmetric(horizontal: 9),
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Center(
      widthFactor: 1,
      child: Text(
        '● $label',
        maxLines: 1,
        style: TextStyle(
          fontFamily: AppTypography.family,
          fontFamilyFallback: AppTypography.fallback,
          fontSize: 11,
          color: color,
        ),
      ),
    ),
  );
}

class WindowsToggle extends StatelessWidget {
  const WindowsToggle({
    required this.label,
    required this.value,
    required this.onChanged,
    super.key,
  });

  final String label;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => Semantics(
    label: label,
    toggled: value,
    child: InkWell(
      borderRadius: BorderRadius.circular(11),
      onTap: onChanged == null ? null : () => onChanged!(!value),
      child: Container(
        width: 40,
        height: 22,
        padding: const EdgeInsets.all(3),
        alignment: value ? Alignment.centerRight : Alignment.centerLeft,
        decoration: BoxDecoration(
          color: value ? null : AppColors.borderStrong,
          gradient: value ? AppGradients.primary : null,
          borderRadius: BorderRadius.circular(11),
        ),
        child: const SizedBox.square(
          dimension: 16,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
            ),
          ),
        ),
      ),
    ),
  );
}
