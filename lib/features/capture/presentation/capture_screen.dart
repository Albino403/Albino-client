import 'dart:async';

import 'package:albino_client/core/errors/app_exception.dart';
import 'package:albino_client/core/platform/native_platform_exception.dart';
import 'package:albino_client/core/theme/app_colors.dart';
import 'package:albino_client/core/theme/app_radius.dart';
import 'package:albino_client/features/captions/presentation/caption_controller.dart';
import 'package:albino_client/features/captions/presentation/caption_section.dart';
import 'package:albino_client/features/capture/data/capture_session.dart';
import 'package:albino_client/features/capture/domain/capture_target.dart';
import 'package:albino_client/features/capture/presentation/capture_controller.dart';
import 'package:albino_client/features/capture/presentation/capture_target_picker.dart';
import 'package:albino_client/features/capture/presentation/error_message.dart';
import 'package:albino_client/features/capture/presentation/region_picker.dart';
import 'package:albino_client/features/translation/domain/translation_options.dart';
import 'package:albino_client/features/translation/presentation/translation_controller.dart';
import 'package:albino_client/features/translation/presentation/translation_panel.dart';
import 'package:flutter/material.dart';

/// 화면 선택 → 영역 지정 → 번역 순서로 진행한다. (PAGE-02)
class CaptureScreen extends StatefulWidget {
  const CaptureScreen({
    required this.capture,
    required this.translation,
    required this.options,
    this.captions,
    super.key,
  });

  final CaptureController capture;
  final TranslationController translation;
  final TranslationOptions options;

  /// 화면과 함께 소리도 번역할 때만 전달한다.
  final CaptionController? captions;

  @override
  State<CaptureScreen> createState() => _CaptureScreenState();
}

class _CaptureScreenState extends State<CaptureScreen> {
  CaptureController get _capture => widget.capture;
  TranslationController get _translation => widget.translation;
  CaptionController? get _captions => widget.captions;

  @override
  void initState() {
    super.initState();
    _translation.addListener(_handleCaptureFailure);
    unawaited(_capture.loadTargets());
  }

  @override
  void dispose() {
    _translation.removeListener(_handleCaptureFailure);
    super.dispose();
  }

  /// 번역 중 캡처가 끊기면 선택 단계로 되돌린다. 서버 오류는 번역 화면에서 다시
  /// 시도할 수 있게 둔다.
  void _handleCaptureFailure() {
    final error = _translation.error;
    if (_translation.status != TranslationStatus.failed ||
        error is! NativePlatformException) {
      return;
    }
    // 알림을 보내는 중에 상태를 다시 바꾸지 않도록 미룬다.
    scheduleMicrotask(() {
      _stopAll();
      if (error.code == CaptureErrorCode.regionOutside) {
        _capture.resumePreview(error: error);
      } else {
        unawaited(_returnToTargets(error));
      }
    });
  }

  Future<void> _returnToTargets([AppException? error]) async {
    await _capture.close(error: error);
    await _capture.loadTargets();
  }

  void _stopAll() {
    _translation.stop();
    _captions?.stop();
  }

  void _startTranslation(ScreenRect? region) {
    _capture.suspendPreview();
    _translation.start(region: region, options: widget.options);
    _captions?.start(target: widget.options.target);
  }

  /// 캡처 세션은 하나만 열 수 있으므로 이전 대상을 끝낸 뒤 고르게 한다. (CAP-05)
  void _changeTarget() {
    _stopAll();
    unawaited(_returnToTargets());
  }

  void _stopTranslation() {
    _stopAll();
    _capture.resumePreview();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) {
          _stopAll();
          unawaited(_capture.close());
        }
      },
      child: Scaffold(
        body: ListenableBuilder(
          listenable: Listenable.merge([_capture, _translation]),
          builder: (context, _) {
            final target = _capture.target;
            final error = _capture.error;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (error != null)
                  _ErrorBanner(message: errorMessageFor(error)),
                Expanded(
                  child: target == null
                      ? _buildTargetPicker(context)
                      : _translation.status == TranslationStatus.idle
                      ? RegionPicker(
                          preview: _capture.preview,
                          onConfirmed: _startTranslation,
                          onCancelled: _returnToTargets,
                        )
                      : _buildTranslationPanel(target),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildTargetPicker(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('처음으로'),
                ),
              ),
              const SizedBox(height: 14),
              Expanded(
                child: CaptureTargetPicker(
                  targets: _capture.targets,
                  isLoading: _capture.isLoading,
                  onSelected: _capture.select,
                  onRefresh: _capture.loadTargets,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTranslationPanel(CaptureTarget target) {
    final error = _translation.error;
    final captions = _captions;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: TranslationPanel(
          controller: _translation,
          targetTitle: target.kind == CaptureTargetKind.window
              ? target.title
              : '화면 전체',
          errorMessage: error == null ? null : errorMessageFor(error),
          onPause: () {
            _translation.pause();
            captions?.pause();
          },
          onResume: () {
            _translation.resume();
            captions?.resume();
          },
          onChangeTarget: _changeTarget,
          onStop: _stopTranslation,
          captionSection: captions == null
              ? null
              : CaptionSection(captions: captions),
        ),
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.warningSoft,
        borderRadius: BorderRadius.circular(AppRadius.medium),
      ),
      child: Text(
        message,
        style: Theme.of(
          context,
        ).textTheme.labelMedium?.copyWith(color: AppColors.warning),
      ),
    );
  }
}
