import 'package:flutter/material.dart';

/// The simple game illustration shared by the Figma WD-C and WD-D frames.
class MockScene extends StatelessWidget {
  const MockScene({super.key});

  @override
  Widget build(BuildContext context) =>
      const CustomPaint(size: Size.infinite, painter: _ScenePainter());
}

class _ScenePainter extends CustomPainter {
  const _ScenePainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 800, size.height / 450);
    final paint = Paint();
    void rect(double x, double y, double w, double h, Color color) {
      canvas.drawRect(Rect.fromLTWH(x, y, w, h), paint..color = color);
    }

    void polygon(List<Offset> points, Color color) {
      final path = Path()..addPolygon(points, true);
      canvas.drawPath(path, paint..color = color);
    }

    rect(0, 0, 800, 450, const Color(0xff233953));
    canvas.drawCircle(
      const Offset(390, 75),
      29,
      paint..color = const Color(0xffd9d8b0),
    );
    polygon(const [
      Offset(0, 210),
      Offset(145, 70),
      Offset(260, 196),
      Offset(450, 105),
      Offset(650, 230),
      Offset(800, 140),
      Offset(800, 450),
      Offset(0, 450),
    ], const Color(0xff526a74));
    polygon(const [
      Offset(0, 270),
      Offset(180, 170),
      Offset(320, 260),
      Offset(545, 150),
      Offset(800, 270),
      Offset(800, 450),
      Offset(0, 450),
    ], const Color(0xff384e57));
    rect(0, 305, 800, 145, const Color(0xff34494a));
    polygon(const [
      Offset(385, 276),
      Offset(430, 276),
      Offset(490, 450),
      Offset(255, 450),
    ], const Color(0xff67716a));
    rect(78, 218, 254, 116, const Color(0xff685847));
    polygon(const [
      Offset(55, 218),
      Offset(205, 119),
      Offset(356, 218),
    ], const Color(0xff303543));
    rect(180, 272, 43, 62, const Color(0xff343334));
    rect(102, 244, 25, 31, const Color(0xffb99c6b));
    rect(276, 244, 25, 31, const Color(0xffb99c6b));
    polygon(const [
      Offset(520, 265),
      Offset(602, 198),
      Offset(684, 265),
    ], const Color(0xff283642));
    rect(538, 265, 128, 58, const Color(0xff4b5558));
    canvas.drawCircle(
      const Offset(470, 287),
      11,
      paint..color = const Color(0xffc0a28d),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(455, 298, 30, 43),
        const Radius.circular(12),
      ),
      paint..color = const Color(0xff655576),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _ScenePainter oldDelegate) => false;
}
