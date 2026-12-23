import 'package:flutter/material.dart';

/// Colors read from the Figma "Albino · MVP 화면" frames.
abstract final class DesktopColors {
  static const background = Color(0xfff5f6fa);
  static const subtle = Color(0xfff0f2f7);
  static const border = Color(0xffe3e6ee);
  static const borderStrong = Color(0xffc9cedb);
  static const text = Color(0xff141824);
  static const textSecondary = Color(0xff5f6676);
  static const danger = Color(0xffd64545);

  static const personal = Color(0xff4f5be8);
  static const personalDark = Color(0xff3e49d1);
  static const personalSoft = Color(0xffeef0fe);
  static const broadcast = Color(0xffe5484d);
  static const broadcastDark = Color(0xffa3242c);
  static const broadcastSoft = Color(0xfffdedee);
  static const accessibility = Color(0xff12a27a);
  static const accessibilityDark = Color(0xff087155);
  static const accessibilitySoft = Color(0xffe5f6f0);
}

/// Figma text uses Noto Sans KR with no tracking. Material adds up to 0.5px.
TextTheme figmaTextTheme(BuildContext context, {Color? color}) {
  final theme = Theme.of(context).textTheme.apply(
    fontFamily: 'Noto Sans KR',
    letterSpacingFactor: 0,
    bodyColor: color,
    displayColor: color,
  );
  // 1.448 is the font's own line height, which Figma calls "normal".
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
        border: Border.all(color: DesktopColors.border),
        borderRadius: BorderRadius.circular(14),
      ),
      child: child,
    ),
  );
}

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
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: 3),
            Text(
              subtitle,
              style: const TextStyle(
                fontSize: 12,
                height: 17 / 12,
                color: DesktopColors.textSecondary,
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
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: foreground,
          ),
        ),
      ],
    ),
  );
}

class DesktopSecondaryButton extends StatelessWidget {
  const DesktopSecondaryButton({
    required this.label,
    required this.onPressed,
    this.borderColor = DesktopColors.borderStrong,
    this.background = Colors.white,
    this.foreground = DesktopColors.text,
    this.padding = 18,
    this.selected = false,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final Color borderColor;
  final Color background;
  final Color foreground;
  final double padding;

  /// Whether this is the chosen one of several options.
  final bool selected;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    // Windows reports an explicit false as selected, so leave it out instead.
    child: Semantics(selected: selected ? true : null, child: _button()),
  );

  Widget _button() => OutlinedButton(
    style: OutlinedButton.styleFrom(
      backgroundColor: background,
      foregroundColor: foreground,
      minimumSize: const Size(0, 40),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      padding: EdgeInsets.symmetric(horizontal: padding),
      side: BorderSide(color: borderColor),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    ),
    onPressed: onPressed,
    child: Text(label),
  );
}
