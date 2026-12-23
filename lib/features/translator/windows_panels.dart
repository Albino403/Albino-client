import 'package:albino_client/features/translator/desktop_panels.dart';
import 'package:flutter/material.dart';

/// Values read from the Figma "WD" window, dialog and floating frames.
abstract final class WindowsColors {
  static const accent = Color(0xff5755e7);
  static const accentSoft = Color(0xffefeeff);
  static const text = Color(0xff171b27);
  static const muted = Color(0xff5f6676);
  static const faint = Color(0xff9ca3b4);
  static const surface = Color(0xfff5f6fa);
  static const border = Color(0xffe3e6ee);
  static const fieldBorder = Color(0xffcdd1de);
  static const disabled = Color(0xffeceef4);
  static const thumbnail = Color(0xff273847);
  static const danger = Color(0xffe74851);
  static const running = Color(0xff159b7b);
  static const runningSoft = Color(0xffe7f6f0);
  static const warning = Color(0xffb97a12);
  static const warningSoft = Color(0xfffff5df);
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
      borderRadius: BorderRadius.circular(12),
      side: const BorderSide(color: WindowsColors.border),
    ),
    child: Padding(padding: padding, child: child),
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
    final primary = kind == WindowsButtonKind.primary;
    return SizedBox(
      width: width,
      height: 38,
      child: TextButton(
        style: TextButton.styleFrom(
          backgroundColor: primary ? WindowsColors.accent : Colors.white,
          foregroundColor: switch (kind) {
            WindowsButtonKind.primary => Colors.white,
            WindowsButtonKind.secondary => WindowsColors.text,
            WindowsButtonKind.danger => WindowsColors.danger,
          },
          disabledBackgroundColor: WindowsColors.disabled,
          disabledForegroundColor: WindowsColors.faint,
          minimumSize: const Size(0, 38),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          side: primary && onPressed != null
              ? BorderSide.none
              : const BorderSide(color: WindowsColors.border),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          textStyle: const TextStyle(
            fontFamily: 'Noto Sans KR',
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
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
          fontFamily: 'Noto Sans KR',
          fontSize: 11,
          fontWeight: FontWeight.w700,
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
    this.color = WindowsColors.accent,
    super.key,
  });

  final String label;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final Color color;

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
          color: value ? color : const Color(0xffcdd1da),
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
