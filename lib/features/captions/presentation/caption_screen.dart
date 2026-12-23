import 'package:albino_client/features/captions/presentation/caption_controller.dart';
import 'package:albino_client/features/captions/presentation/caption_section.dart';
import 'package:albino_client/shared/widgets/popup_card.dart';
import 'package:flutter/material.dart';

/// 영상 자막만 번역하는 화면. 소리는 PC 전체에서 가져오므로 대상을 고르지 않는다.
class CaptionScreen extends StatefulWidget {
  const CaptionScreen({required this.captions, super.key});

  final CaptionController captions;

  @override
  State<CaptionScreen> createState() => _CaptionScreenState();
}

class _CaptionScreenState extends State<CaptionScreen> {
  CaptionController get _captions => widget.captions;

  @override
  void initState() {
    super.initState();
    _captions.start();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) {
          _captions.stop();
        }
      },
      child: Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: PopupCard(
              body: [CaptionSection(captions: _captions)],
              footer: [
                Expanded(
                  child: ListenableBuilder(
                    listenable: _captions,
                    builder: (context, _) {
                      final isRunning =
                          _captions.status == CaptionStatus.running;
                      return OutlinedButton(
                        onPressed: isRunning
                            ? _captions.pause
                            : _captions.resume,
                        child: Text(isRunning ? '일시정지' : '번역 재개'),
                      );
                    },
                  ),
                ),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('번역 끄기'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
