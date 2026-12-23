import 'dart:async';
import 'dart:math' as math;

import 'package:albino_client/core/errors/app_exception.dart';
import 'package:albino_client/core/theme/app_colors.dart';
import 'package:albino_client/core/theme/app_radius.dart';
import 'package:albino_client/features/capture/domain/captured_frame.dart';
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
                      border: Border.all(color: AppColors.lavender, width: 2),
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
        color: AppColors.night.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(AppRadius.small),
      ),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 14,
          height: 20 / 14,
          color: Colors.white,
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
      ..color = AppColors.lavender
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final outline = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(1),
          const Radius.circular(AppRadius.small - 1),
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

/// Returns a selection normalized to the frame, or to the illustration when
/// there is no [readFrame].
class RegionPreviewDialog extends StatefulWidget {
  const RegionPreviewDialog({this.initialRegion, this.readFrame, super.key});

  final Rect? initialRegion;

  /// Returns the newest frame of the chosen window, or null when nothing
  /// changed. The dialog closes when it throws an [AppException].
  final Future<CapturedFrame?> Function()? readFrame;

  @override
  State<RegionPreviewDialog> createState() => _RegionPreviewDialogState();
}

class _RegionPreviewDialogState extends State<RegionPreviewDialog> {
  Rect? _region;
  Offset? _start;
  CapturedFrame? _frame;
  Timer? _timer;
  bool _reading = false;

  @override
  void initState() {
    super.initState();
    _region = widget.initialRegion;
    if (widget.readFrame != null) {
      _timer = Timer.periodic(const Duration(milliseconds: 250), (_) {
        // The dialog stays mounted while it closes.
        if (_isOpen) _readFrame();
      });
      _readFrame();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  bool get _isOpen => ModalRoute.of(context)?.isCurrent ?? false;

  Future<void> _readFrame() async {
    if (_reading) return;
    _reading = true;
    try {
      final frame = await widget.readFrame!();
      if (!mounted || frame == null) return;
      final before = _frame;
      setState(() {
        _frame = frame;
        if (before != null &&
            (before.frameWidth != frame.frameWidth ||
                before.frameHeight != frame.frameHeight)) {
          // The selection would point at different content after a resize.
          _region = null;
          _start = null;
        }
      });
    } on AppException {
      _timer?.cancel();
      if (mounted && _isOpen) Navigator.pop(context);
    } finally {
      _reading = false;
    }
  }

  Size get _frameSize => widget.readFrame == null
      ? const Size(1920, 1080)
      : Size(
          (_frame?.frameWidth ?? 0).toDouble(),
          (_frame?.frameHeight ?? 0).toDouble(),
        );

  Offset _normalized(Offset p, Size size) => Offset(
    (p.dx / math.max(size.width, 1)).clamp(0.0, 1.0).toDouble(),
    (p.dy / math.max(size.height, 1)).clamp(0.0, 1.0).toDouble(),
  );

  bool get _valid {
    final region = _region;
    return region != null &&
        region.width >= .01 &&
        region.height >= .01 &&
        region.width * _frameSize.width >= 8 &&
        region.height * _frameSize.height >= 8;
  }

  @override
  Widget build(BuildContext context) => WindowsTheme(
    child: Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 960),
        child: WindowsFrame(
          header: Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('번역 영역 선택', style: TextStyle(fontSize: 22)),
                const SizedBox(height: 4),
                Text(
                  widget.readFrame == null
                      ? '예시 화면에서 드래그해 영역을 지정하세요.'
                      : '선택한 창에서 번역할 부분을 드래그하세요.',
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.textInverseMuted,
                  ),
                ),
              ],
            ),
          ),
          body: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Flexible(
                  child: Center(
                    heightFactor: 1,
                    child: AspectRatio(
                      aspectRatio: _frame == null
                          ? 912 / 420
                          : _frame!.frameWidth / _frame!.frameHeight,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(AppRadius.medium),
                        child: _canvas(),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  widget.readFrame == null
                      ? '예시 화면 · 1920 × 1080 기준'
                      : _frame == null
                      ? '화면을 불러오고 있어요.'
                      : '${_frame!.frameWidth} × ${_frame!.frameHeight}',
                  style: const TextStyle(
                    fontSize: 11,
                    color: WindowsColors.muted,
                  ),
                ),
              ],
            ),
          ),
          footer: Padding(
            padding: const EdgeInsets.fromLTRB(24, 14, 24, 18),
            child: Wrap(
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
              if (widget.readFrame == null)
                const MockScene()
              else if (_frame case final frame?)
                Image.memory(
                  frame.imageBytes,
                  fit: BoxFit.fill,
                  gaplessPlayback: true,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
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
                      '선택 영역 · ${(region.width * _frameSize.width).round()} × '
                      '${(region.height * _frameSize.height).round()} px',
                      style: const TextStyle(fontSize: 12, color: Colors.white),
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
    final paint = Paint()..color = const Color(0x8C170A40);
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
          ..color = AppColors.lavender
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
