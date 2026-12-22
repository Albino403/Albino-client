import 'dart:math' as math;

import 'package:albino_client/features/translator/desktop_style.dart';
import 'package:flutter/material.dart';

/// A local illustration used only to preview placement. No screen is captured.
class TranslationPreview extends StatelessWidget {
  const TranslationPreview({
    required this.showOriginal,
    required this.showScreenText,
    required this.showCaptions,
    this.region,
    super.key,
  });

  final bool showOriginal;
  final bool showScreenText;
  final bool showCaptions;
  final Rect? region;

  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: 16 / 9,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = constraints.biggest;
          Widget label(String text, double x, double y, double w, double h) =>
              Positioned(
                left: size.width * x,
                top: size.height * y,
                width: size.width * w,
                height: size.height * h,
                child: Container(
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xe51a2434),
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(color: DesktopStyle.accent),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      text,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              );
          final r = region;
          return Stack(
            fit: StackFit.expand,
            children: [
              const CustomPaint(painter: _ScenePainter()),
              if (showScreenText) ...[
                label(
                  showOriginal ? 'ITEM SHOP' : '아이템 상점',
                  .16,
                  .49,
                  .23,
                  .09,
                ),
                label(
                  showOriginal ? 'Find the village' : '마을 찾기',
                  .75,
                  .08,
                  .21,
                  .10,
                ),
                label(
                  showOriginal ? 'Welcome, adventurer!' : '환영합니다, 모험가님!',
                  .54,
                  .71,
                  .38,
                  .10,
                ),
              ],
              if (showCaptions)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: Container(
                    color: const Color(0xe5192435),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 7,
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        showOriginal
                            ? 'This village has been quiet for a long time.'
                            : '이 마을에 손님이 온 건 오랜만이라네.',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ),
                ),
              if (r != null)
                Positioned.fromRect(
                  rect: Rect.fromLTRB(
                    r.left * size.width,
                    r.top * size.height,
                    r.right * size.width,
                    r.bottom * size.height,
                  ),
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        border: Border.all(
                          color: const Color(0xff8e9aff),
                          width: 2,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    ),
  );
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

    paint.shader = const LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [Color(0xff233953), Color(0xff657b81)],
    ).createShader(const Rect.fromLTWH(0, 0, 800, 450));
    canvas.drawRect(const Rect.fromLTWH(0, 0, 800, 450), paint);
    paint.shader = null;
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

/// Selection is normalized to the illustration, never to the desktop.
class RegionPreviewDialog extends StatefulWidget {
  const RegionPreviewDialog({this.initialRegion, super.key});

  final Rect? initialRegion;

  @override
  State<RegionPreviewDialog> createState() => _RegionPreviewDialogState();
}

class _RegionPreviewDialogState extends State<RegionPreviewDialog> {
  Rect? _region;
  Offset? _start;

  @override
  void initState() {
    super.initState();
    _region = widget.initialRegion;
  }

  Offset _normalized(Offset p, Size size) => Offset(
    (p.dx / math.max(size.width, 1)).clamp(0.0, 1.0).toDouble(),
    (p.dy / math.max(size.height, 1)).clamp(0.0, 1.0).toDouble(),
  );

  @override
  Widget build(BuildContext context) => Dialog(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 668),
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('선택 영역 미리보기', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 16),
              const Text('예시 화면에서 드래그해 영역을 지정하세요. 실제 화면 선택은 연결 전입니다.'),
              const SizedBox(height: 14),
              LayoutBuilder(
                builder: (context, constraints) {
                  final size = Size(
                    constraints.maxWidth,
                    constraints.maxWidth * 9 / 16,
                  );
                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onPanStart: (details) => setState(() {
                      _start = _normalized(details.localPosition, size);
                      _region = null;
                    }),
                    onPanUpdate: (details) {
                      final start = _start;
                      if (start == null) return;
                      setState(
                        () => _region = Rect.fromPoints(
                          start,
                          _normalized(details.localPosition, size),
                        ),
                      );
                    },
                    onPanEnd: (_) => _start = null,
                    onPanCancel: () => setState(() {
                      _start = null;
                      _region = null;
                    }),
                    child: TranslationPreview(
                      showOriginal: true,
                      showScreenText: true,
                      showCaptions: true,
                      region: _region,
                    ),
                  );
                },
              ),
              const SizedBox(height: 16),
              OverflowBar(
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('취소'),
                  ),
                  TextButton(
                    onPressed: () => setState(() => _region = null),
                    child: const Text('다시 선택'),
                  ),
                  FilledButton(
                    onPressed:
                        _region == null ||
                            _region!.width < .01 ||
                            _region!.height < .01
                        ? null
                        : () => Navigator.pop(context, _region),
                    child: const Text('확인'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
