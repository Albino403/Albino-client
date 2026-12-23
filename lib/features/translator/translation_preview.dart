import 'dart:math' as math;

import 'package:albino_client/features/translator/desktop_panels.dart';
import 'package:albino_client/features/translator/mock_scene.dart';
import 'package:albino_client/features/translator/village_scene.dart';
import 'package:albino_client/features/translator/windows_panels.dart';
import 'package:flutter/material.dart';

/// A local illustration used only to preview placement. No screen is captured.
class TranslationPreview extends StatelessWidget {
  const TranslationPreview({
    required this.size,
    required this.showOriginal,
    this.region,
    super.key,
  });

  final Size size;
  final bool showOriginal;
  final Rect? region;

  @override
  Widget build(BuildContext context) {
    // The scene covers the box while the labels keep their Figma text size.
    const scene = VillageScene.size;
    final scale = math.max(
      size.width / scene.width,
      size.height / scene.height,
    );
    final origin = Offset(
      (size.width - scene.width * scale) / 2,
      (size.height - scene.height * scale) / 2,
    );
    final r = region;
    return SizedBox.fromSize(
      size: size,
      child: ClipRect(
        child: Stack(
          fit: StackFit.expand,
          children: [
            FittedBox(
              fit: BoxFit.cover,
              child: SizedBox.fromSize(
                size: scene,
                child: const VillageScene(),
              ),
            ),
            for (final (original, translated, center) in const [
              ('ITEM SHOP', '아이템 상점', Offset(180, 236)),
              ('Find the village', '마을 찾기', Offset(571, 47)),
              ('Welcome, adventurer!', '환영합니다, 모험가님!', Offset(488, 393)),
            ])
              CustomSingleChildLayout(
                delegate: _LabelLayout(origin + center * scale),
                child: _label(showOriginal ? original : translated),
              ),
            if (r != null)
              Positioned.fromRect(
                rect: Rect.fromLTRB(
                  origin.dx + r.left * scene.width * scale,
                  origin.dy + r.top * scene.height * scale,
                  origin.dx + r.right * scene.width * scale,
                  origin.dy + r.bottom * scene.height * scale,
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
        ),
      ),
    );
  }

  Widget _label(String text) => CustomPaint(
    foregroundPainter: showOriginal ? null : const _DashedBorder(),
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      decoration: BoxDecoration(
        color: const Color(0xf5111a2b),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 14,
          height: 20 / 14,
          color: Colors.white,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
  );
}

/// Centers a label on its scene position without leaving the preview.
class _LabelLayout extends SingleChildLayoutDelegate {
  const _LabelLayout(this.center);

  final Offset center;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      constraints.loosen();

  @override
  Offset getPositionForChild(Size size, Size childSize) => Offset(
    (center.dx - childSize.width / 2).clamp(
      0,
      math.max(0, size.width - childSize.width),
    ),
    (center.dy - childSize.height / 2).clamp(
      0,
      math.max(0, size.height - childSize.height),
    ),
  );

  @override
  bool shouldRelayout(covariant _LabelLayout oldDelegate) =>
      center != oldDelegate.center;
}

class _DashedBorder extends CustomPainter {
  const _DashedBorder();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = DesktopColors.personal
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final outline = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(1),
          const Radius.circular(4),
        ),
      );
    for (final metric in outline.computeMetrics()) {
      for (var at = 0.0; at < metric.length; at += 6) {
        canvas.drawPath(
          metric.extractPath(at, math.min(at + 4, metric.length)),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedBorder oldDelegate) => false;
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

  bool get _valid {
    final region = _region;
    return region != null && region.width >= .01 && region.height >= .01;
  }

  @override
  Widget build(BuildContext context) => WindowsTheme(
    child: Dialog(
      backgroundColor: Colors.white,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 960),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                '번역 영역 선택',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              const Text(
                '예시 화면에서 드래그해 영역을 지정하세요. 실제 화면 선택은 연결 전입니다.',
                style: TextStyle(fontSize: 13, color: WindowsColors.muted),
              ),
              const SizedBox(height: 24),
              Flexible(
                child: Center(
                  heightFactor: 1,
                  child: AspectRatio(aspectRatio: 912 / 420, child: _canvas()),
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                '예시 화면 · 1920 × 1080 기준',
                style: TextStyle(fontSize: 11, color: WindowsColors.faint),
              ),
              const SizedBox(height: 18),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 10,
                runSpacing: 10,
                children: [
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      WindowsButton(
                        '영역 초기화',
                        width: 130,
                        onPressed: () => setState(() => _region = null),
                      ),
                      WindowsButton(
                        '전체 영역',
                        width: 120,
                        onPressed: () => setState(
                          () => _region = const Rect.fromLTWH(0, 0, 1, 1),
                        ),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      WindowsButton(
                        '취소',
                        width: 104,
                        onPressed: () => Navigator.pop(context),
                      ),
                      WindowsButton(
                        '적용',
                        width: 114,
                        kind: WindowsButtonKind.primary,
                        onPressed: _valid
                            ? () => Navigator.pop(context, _region)
                            : null,
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _canvas() => LayoutBuilder(
    builder: (context, constraints) {
      final size = constraints.biggest;
      final region = _region;
      return GestureDetector(
        key: const ValueKey('region-canvas'),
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
        child: ClipRect(
          child: Stack(
            fit: StackFit.expand,
            children: [
              const MockScene(),
              CustomPaint(painter: _RegionPainter(region)),
              if (region != null)
                Positioned(
                  left: (region.left * size.width + 12).clamp(
                    0,
                    math.max(0, size.width - 190),
                  ),
                  top: math.max(4, region.top * size.height - 25),
                  child: IgnorePointer(
                    child: Text(
                      '선택 영역 · ${(region.width * 1920).round()} × '
                      '${(region.height * 1080).round()} px',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}

/// Dims everything outside the selection and marks its corners.
class _RegionPainter extends CustomPainter {
  const _RegionPainter(this.region);

  final Rect? region;

  @override
  void paint(Canvas canvas, Size size) {
    final dim = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size);
    final paint = Paint()..color = const Color(0x7a171b27);
    final r = region;
    if (r == null) {
      canvas.drawPath(dim, paint);
      return;
    }
    final rect = Rect.fromLTRB(
      r.left * size.width,
      r.top * size.height,
      r.right * size.width,
      r.bottom * size.height,
    );
    canvas
      ..drawPath(dim..addRect(rect), paint)
      ..drawRect(
        rect,
        Paint()
          ..color = WindowsColors.accent
          ..style = PaintingStyle.stroke,
      );
    final arm = math.min(16.0, rect.shortestSide / 2);
    final corners = Path();
    for (final (corner, dx, dy) in [
      (rect.topLeft, arm, arm),
      (rect.topRight, -arm, arm),
      (rect.bottomRight, -arm, -arm),
      (rect.bottomLeft, arm, -arm),
    ]) {
      corners
        ..moveTo(corner.dx, corner.dy + dy)
        ..lineTo(corner.dx, corner.dy)
        ..lineTo(corner.dx + dx, corner.dy);
    }
    canvas.drawPath(
      corners,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );
  }

  @override
  bool shouldRepaint(covariant _RegionPainter oldDelegate) =>
      region != oldDelegate.region;
}
