import 'package:albino_client/core/theme/app_buttons.dart';
import 'package:albino_client/core/theme/app_colors.dart';
import 'package:albino_client/core/theme/app_radius.dart';
import 'package:albino_client/core/theme/app_typography.dart';
import 'package:flutter/material.dart';

/// Colors of the Figma "Albino MVP · Violet" frames.
abstract final class DesktopColors {
  static const background = AppColors.backgroundApp;
  static const subtle = AppColors.backgroundSubtle;
  static const border = AppColors.borderDefault;
  static const borderStrong = AppColors.borderStrong;
  static const text = AppColors.textPrimary;
  static const textSecondary = AppColors.textSecondary;
  static const danger = AppColors.danger;
  static const dangerDark = AppColors.dangerDark;
  static const dangerSoft = AppColors.dangerSoft;

  static const personal = AppColors.brandPrimary;
  static const running = AppColors.success;
  static const runningSoft = AppColors.successSoft;
}

/// Figma text uses Jua with no tracking. Material adds up to 0.5px.
TextTheme figmaTextTheme(BuildContext context, {Color? color}) {
  final theme = Theme.of(context).textTheme.apply(
    fontFamily: AppTypography.family,
    fontFamilyFallback: AppTypography.fallback,
    letterSpacingFactor: 0,
    bodyColor: color,
    displayColor: color,
  );
  // Keeps the line height the screens were laid out with.
  return theme.copyWith(bodyMedium: theme.bodyMedium?.copyWith(height: 1.448));
}

/// Keeps a screen reader inside [child] until all of it is read. Without this,
/// side-by-side cards are read line by line across each other.
class ReadingGroup extends StatelessWidget {
  const ReadingGroup({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      Semantics(container: true, explicitChildNodes: true, child: child);
}

class DesktopCard extends StatelessWidget {
  const DesktopCard({
    required this.child,
    this.padding = const EdgeInsets.all(20),
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => ReadingGroup(
    child: Container(
      padding: padding,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      child: child,
    ),
  );
}

/// Title of a page, drawn on the dark top of the page background.
class DesktopPageHeader extends StatelessWidget {
  const DesktopPageHeader({
    required this.title,
    required this.subtitle,
    this.actions = const [],
    super.key,
  });

  final String title;
  final String subtitle;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              header: true,
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 22,
                  height: 31 / 22,
                  color: AppColors.textInverse,
                ),
              ),
            ),
            const SizedBox(height: 3),
            Text(
              subtitle,
              style: const TextStyle(
                fontSize: 12,
                height: 17 / 12,
                color: AppColors.textInverseMuted,
              ),
            ),
          ],
        ),
      ),
      for (final action in actions) ...[const SizedBox(width: 8), action],
    ],
  );
}

class DesktopBadge extends StatelessWidget {
  const DesktopBadge(
    this.label, {
    this.background = DesktopColors.subtle,
    this.dot = DesktopColors.textSecondary,
    this.foreground = DesktopColors.textSecondary,
    super.key,
  });

  final String label;
  final Color background;
  final Color dot;
  final Color foreground;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(999),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(label, style: TextStyle(fontSize: 12, color: foreground)),
      ],
    ),
  );
}

class DesktopSecondaryButton extends StatelessWidget {
  const DesktopSecondaryButton({
    required this.label,
    required this.onPressed,
    this.padding = 18,
    this.selected = false,
    this.danger = false,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final double padding;

  /// Whether this is the chosen one of several options.
  final bool selected;

  /// Whether pressing it ends something.
  final bool danger;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    // Windows reports an explicit false as selected, so leave it out instead.
    child: Semantics(selected: selected ? true : null, child: _button()),
  );

  Widget _button() {
    final insets = EdgeInsets.symmetric(horizontal: padding);
    return OutlinedButton(
      style: danger
          ? AppButtons.danger(padding: insets)
          : selected
          ? AppButtons.primary(padding: insets)
          : AppButtons.soft(padding: insets),
      onPressed: onPressed,
      child: Text(label),
    );
  }
}
