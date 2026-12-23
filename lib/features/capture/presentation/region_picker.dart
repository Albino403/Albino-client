import 'dart:math';

import 'package:albino_client/core/theme/app_colors.dart';
import 'package:albino_client/features/capture/domain/capture_target.dart';
import 'package:albino_client/features/capture/domain/captured_frame.dart';
import 'package:albino_client/shared/widgets/albino_logo.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// 미리보기 위에서 드래그한 사각형을 전체 프레임의 픽셀 영역으로 바꾼다.
///
/// 실수로 누른 정도의 작은 드래그는 null을 반환한다.
ScreenRect? regionFromDrag({
  required Offset start,
  required Offset end,
  required Size viewSize,
  required int frameWidth,
  required int frameHeight,
}) {
  const minimumSize = 8;
  final scaleX = frameWidth / viewSize.width;
  final scaleY = frameHeight / viewSize.height;
  final left = (min(start.dx, end.dx) * scaleX).round().clamp(0, frameWidth);
  final top = (min(start.dy, end.dy) * scaleY).round().clamp(0, frameHeight);
  final right = (max(start.dx, end.dx) * scaleX).round().clamp(0, frameWidth);
  final bottom = (max(start.dy, end.dy) * scaleY).round().clamp(0, frameHeight);
  if (right - left < minimumSize || bottom - top < minimumSize) {
    return null;
  }
  return ScreenRect(x: left, y: top, width: right - left, height: bottom - top);
}

class RegionPicker extends StatefulWidget {
  const RegionPicker({
    required this.preview,
    required this.onConfirmed,
    required this.onCancelled,
    super.key,
  });

  final CapturedFrame? preview;

  /// 영역을 지정하지 않으면 null을 전달하고 화면 전체를 번역한다.
  final ValueChanged<ScreenRect?> onConfirmed;
  final VoidCallback onCancelled;

  @override
  State<RegionPicker> createState() => _RegionPickerState();
}

class _RegionPickerState extends State<RegionPicker> {
  ScreenRect? _region;
  Offset? _dragStart;

  @override
  void didUpdateWidget(RegionPicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    final before = oldWidget.preview;
    final after = widget.preview;
    if (before != null &&
        after != null &&
        (before.frameWidth != after.frameWidth ||
            before.frameHeight != after.frameHeight)) {
      // 창 크기가 바뀌면 지정한 영역이 다른 내용을 가리킨다.
      _region = null;
      _dragStart = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): widget.onCancelled,
      },
      child: Focus(
        autofocus: true,
        child: ColoredBox(
          color: AppColors.textPrimary,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: _Toolbar(
                  hasRegion: _region != null,
                  onCancel: widget.onCancelled,
                  onReset: _region == null
                      ? null
                      : () => setState(() => _region = null),
                  onConfirm: widget.preview == null
                      ? null
                      : () => widget.onConfirmed(_region),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                  child: Center(child: _buildPreview(context)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPreview(BuildContext context) {
    final preview = widget.preview;
    if (preview == null) {
      return const Text(
        '화면을 불러오고 있어요.',
        style: TextStyle(color: AppColors.textInverse),
      );
    }
    return AspectRatio(
      aspectRatio: preview.frameWidth / preview.frameHeight,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final viewSize = constraints.biggest;
          return MouseRegion(
            cursor: SystemMouseCursors.precise,
            child: GestureDetector(
              key: const Key('region-preview'),
              onPanDown: (details) => _dragStart = details.localPosition,
              onPanUpdate: (details) {
                final start = _dragStart;
                if (start == null) {
                  return;
                }
                setState(() {
                  _region = regionFromDrag(
                    start: start,
                    end: details.localPosition,
                    viewSize: viewSize,
                    frameWidth: preview.frameWidth,
                    frameHeight: preview.frameHeight,
                  );
                });
              },
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Image.memory(
                    preview.imageBytes,
                    fit: BoxFit.fill,
                    gaplessPlayback: true,
                    semanticLabel: '선택한 화면 미리보기',
                  ),
                  CustomPaint(
                    painter: _RegionPainter(
                      region: _region,
                      frameSize: Size(
                        preview.frameWidth.toDouble(),
                        preview.frameHeight.toDouble(),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _Toolbar extends StatelessWidget {
  const _Toolbar({
    required this.hasRegion,
    required this.onCancel,
    required this.onReset,
    required this.onConfirm,
  });

  final bool hasRegion;
  final VoidCallback onCancel;
  final VoidCallback? onReset;
  final VoidCallback? onConfirm;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.backgroundSurface,
        borderRadius: BorderRadius.circular(12),
        boxShadow: const [
          BoxShadow(
            color: Color(0x33000000),
            offset: Offset(0, 6),
            blurRadius: 18,
          ),
        ],
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          const AlbinoLogo(),
          Text('드래그해서 번역할 영역을 지정하세요', style: textTheme.labelMedium),
          InkWell(
            onTap: onCancel,
            child: Text(
              'Esc 취소',
              style: textTheme.bodySmall?.copyWith(fontSize: 12),
            ),
          ),
          TextButton(onPressed: onReset, child: const Text('다시 그리기')),
          FilledButton(
            onPressed: onConfirm,
            child: Text(hasRegion ? '이 영역 번역' : '전체 화면 번역'),
          ),
        ],
      ),
    );
  }
}

class _RegionPainter extends CustomPainter {
  const _RegionPainter({required this.region, required this.frameSize});

  final ScreenRect? region;
  final Size frameSize;

  @override
  void paint(Canvas canvas, Size size) {
    final region = this.region;
    if (region == null) {
      return;
    }
    final scaleX = size.width / frameSize.width;
    final scaleY = size.height / frameSize.height;
    final rect = Rect.fromLTWH(
      region.x * scaleX,
      region.y * scaleY,
      region.width * scaleX,
      region.height * scaleY,
    );
    final selection = RRect.fromRectAndRadius(rect, const Radius.circular(6));

    canvas.drawPath(
      Path.combine(
        PathOperation.difference,
        Path()..addRect(Offset.zero & size),
        Path()..addRRect(selection),
      ),
      Paint()..color = const Color(0x8C0D1226),
    );
    _drawDashedBorder(canvas, selection);
    for (final corner in [
      rect.topLeft,
      rect.topRight,
      rect.bottomLeft,
      rect.bottomRight,
    ]) {
      final handle = Rect.fromCenter(center: corner, width: 10, height: 10);
      canvas
        ..drawRect(handle, Paint()..color = AppColors.brandPrimary)
        ..drawRect(handle.deflate(2), Paint()..color = Colors.white);
    }
    _drawSizeLabel(canvas, size, rect, '${region.width} × ${region.height}');
  }

  void _drawDashedBorder(Canvas canvas, RRect selection) {
    const dash = 8.0;
    const gap = 5.0;
    final paint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    for (final metric in (Path()..addRRect(selection)).computeMetrics()) {
      for (var at = 0.0; at < metric.length; at += dash + gap) {
        canvas.drawPath(metric.extractPath(at, at + dash), paint);
      }
    }
  }

  void _drawSizeLabel(Canvas canvas, Size size, Rect rect, String text) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w500,
          color: AppColors.textInverse,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    const padding = EdgeInsets.symmetric(horizontal: 8, vertical: 2);
    final labelSize = padding.inflateSize(painter.size);
    final origin = Offset(
      min(rect.left, max(0, size.width - labelSize.width)),
      max(0, rect.top - labelSize.height - 9),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(origin & labelSize, const Radius.circular(4)),
      Paint()..color = AppColors.brandPrimary,
    );
    painter
      ..paint(canvas, origin + padding.topLeft)
      ..dispose();
  }

  @override
  bool shouldRepaint(_RegionPainter oldDelegate) =>
      oldDelegate.region != region || oldDelegate.frameSize != frameSize;
}
