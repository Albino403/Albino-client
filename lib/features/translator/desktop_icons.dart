import 'package:albino_client/features/translator/svg_path.dart';
import 'package:flutter/material.dart';

/// Figma sidebar and mode icons, stored as their original 18×18 path data.
enum DesktopIconShape {
  home([
    'M6.75 15.75V10.5H11.25V15.75M2.25 7.5L9 2.25L15.75 7.5V15'
        'C15.75 15.1989 15.671 15.3897 15.5303 15.5303'
        'C15.3897 15.671 15.1989 15.75 15 15.75H3'
        'C2.80109 15.75 2.61032 15.671 2.46967 15.5303'
        'C2.32902 15.3897 2.25 15.1989 2.25 15V7.5Z',
  ]),
  translate([
    'M2.25 4.5H11.25M6.75 2.25V4.5M3.75 6.75C5.25 9.75 6.75 11.25 9 12'
        'M9 4.5C8.25 8.25 6 10.5 2.25 12.75'
        'M9.75 15.75L12.75 8.25L15.75 15.75M10.875 13.5H14.625',
  ]),
  broadcast([
    'M10.125 9C10.125 9.62132 9.62132 10.125 9 10.125'
        'C8.37868 10.125 7.875 9.62132 7.875 9'
        'C7.875 8.37868 8.37868 7.875 9 7.875'
        'C9.62132 7.875 10.125 8.37868 10.125 9Z',
    'M6 6C5.21219 6.79979 4.77059 7.87737 4.77059 9'
        'C4.77059 10.1226 5.21219 11.2002 6 12'
        'M12 6C12.7878 6.79979 13.2294 7.87737 13.2294 9'
        'C13.2294 10.1226 12.7878 11.2002 12 12'
        'M3.75 3.75C2.3758 5.15197 1.60607 7.03685 1.60607 9'
        'C1.60607 10.9631 2.3758 12.848 3.75 14.25'
        'M14.25 3.75C15.6242 5.15197 16.3939 7.03685 16.3939 9'
        'C16.3939 10.9631 15.6242 12.848 14.25 14.25',
  ]),
  accessibility([
    'M10.125 3C10.125 3.62132 9.62132 4.125 9 4.125'
        'C8.37868 4.125 7.875 3.62132 7.875 3'
        'C7.875 2.37868 8.37868 1.875 9 1.875'
        'C9.62132 1.875 10.125 2.37868 10.125 3Z',
    'M8.25 5.25L9 9.75H12.75L15 13.5H16.5M9 7.5H12.75M6.75 8.25'
        'C6.19722 8.52696 5.7215 8.93629 5.36518 9.44157'
        'C5.00887 9.94685 4.78301 10.5324 4.70772 11.1461'
        'C4.63243 11.7597 4.71004 12.3825 4.93365 12.9589'
        'C5.15725 13.5354 5.51991 14.0476 5.98934 14.4499'
        'C6.45877 14.8523 7.02041 15.1324 7.62426 15.2652'
        'C8.2281 15.398 8.85541 15.3794 9.45036 15.2112'
        'C10.0453 15.0429 10.5894 14.7302 11.0342 14.3008'
        'C11.4791 13.8714 11.8108 13.3386 12 12.75',
  ]),
  settings([
    'M11.25 9C11.25 10.2426 10.2426 11.25 9 11.25'
        'C7.75736 11.25 6.75 10.2426 6.75 9'
        'C6.75 7.75736 7.75736 6.75 9 6.75'
        'C10.2426 6.75 11.25 7.75736 11.25 9Z',
    'M7.5 2.25H10.5L11.025 4.125L12.525 4.8L14.25 4.125L15.75 6.75'
        'L14.4 8.1V9.9L15.75 11.25L14.25 13.875L12.525 13.2L11.025 13.875'
        'L10.5 15.75H7.5L6.975 13.875L5.475 13.2L3.75 13.875L2.25 11.25'
        'L3.6 9.9V8.1L2.25 6.75L3.75 4.125L5.475 4.8L6.975 4.125L7.5 2.25Z',
  ]);

  const DesktopIconShape(this.paths);

  final List<String> paths;
}

class DesktopIcon extends StatelessWidget {
  const DesktopIcon(
    this.shape, {
    required this.color,
    this.size = 18,
    this.strokeWidth = 1.7,
    super.key,
  });

  final DesktopIconShape shape;
  final Color color;
  final double size;
  final double strokeWidth;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _DesktopIconPainter(shape, color, strokeWidth),
  );
}

class _DesktopIconPainter extends CustomPainter {
  const _DesktopIconPainter(this.shape, this.color, this.strokeWidth);

  final DesktopIconShape shape;
  final Color color;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 18;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth / scale
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.scale(scale);
    for (final data in shape.paths) {
      canvas.drawPath(parseSvgPath(data), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _DesktopIconPainter oldDelegate) =>
      shape != oldDelegate.shape ||
      color != oldDelegate.color ||
      strokeWidth != oldDelegate.strokeWidth;
}
