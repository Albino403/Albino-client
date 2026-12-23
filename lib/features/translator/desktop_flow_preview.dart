import 'package:albino_client/core/theme/app_colors.dart';
import 'package:albino_client/core/theme/app_gradients.dart';
import 'package:albino_client/core/theme/app_radius.dart';
import 'package:albino_client/features/capture/domain/capture_target.dart';
import 'package:albino_client/features/translator/example_dialogs.dart';
import 'package:albino_client/features/translator/floating_control_panel.dart';
import 'package:albino_client/features/translator/overlay_examples.dart';
import 'package:albino_client/features/translator/status_card.dart';
import 'package:albino_client/features/translator/target_dialog.dart';
import 'package:albino_client/features/translator/translation_preview.dart';
import 'package:albino_client/features/translator/translation_settings.dart';
import 'package:albino_client/features/translator/windows_panels.dart';
import 'package:flutter/material.dart';

/// An isolated presentation preview. It never enumerates or captures windows.
class DesktopFlowPreview extends StatefulWidget {
  const DesktopFlowPreview({super.key});

  @override
  State<DesktopFlowPreview> createState() => _DesktopFlowPreviewState();
}

class _DesktopFlowPreviewState extends State<DesktopFlowPreview> {
  CaptureTarget? _target;
  Rect? _region;
  bool _running = false;
  bool _paused = false;
  bool _original = false;
  bool _speech = false;
  bool _collapsed = false;
  TranslationSettings _settings = const TranslationSettings();

  Future<void> _chooseTarget() async {
    final target = await showDialog<CaptureTarget>(
      context: context,
      builder: (_) => TargetDialog(initialTarget: _target, showStates: true),
    );
    if (!mounted || target == null) return;
    setState(() {
      if (target.handle != _target?.handle) _region = null;
      _target = target;
      _running = true;
      _paused = false;
      _original = false;
    });
  }

  Future<void> _chooseRegion() async {
    final region = await showDialog<Rect>(
      context: context,
      builder: (_) => RegionPreviewDialog(initialRegion: _region),
    );
    if (mounted && region != null) setState(() => _region = region);
  }

  Future<void> _openSettings() async {
    final value = await showDialog<Object>(
      context: context,
      builder: (_) =>
          TranslationSettingsDialog(initial: _settings, showDiagnostics: false),
    );
    if (mounted && value is TranslationSettings) {
      setState(() => _settings = value);
    }
  }

  Future<void> _showOverlays() => showDialog<void>(
    context: context,
    builder: (_) => const OverlayExamplesDialog(),
  );

  Future<void> _showStatuses() async {
    final action = await showDialog<StatusAction>(
      context: context,
      builder: (_) => const StatusExamplesDialog(),
    );
    if (!mounted) return;
    switch (action) {
      case StatusAction.chooseTarget:
        await _chooseTarget();
      case StatusAction.chooseRegion:
        await _chooseRegion();
      case StatusAction.openSettings ||
          StatusAction.retry ||
          StatusAction.none ||
          null:
        break;
    }
  }

  void _togglePaused() => setState(() => _paused = !_paused);

  void _toggleOriginal() => setState(() => _original = !_original);

  void _stop() => setState(() {
    _running = false;
    _paused = false;
    _original = false;
    _collapsed = false;
  });

  @override
  Widget build(BuildContext context) => WindowsTheme(
    child: Scaffold(
      backgroundColor: WindowsColors.surface,
      appBar: AppBar(
        backgroundColor: AppColors.night,
        foregroundColor: AppColors.textInverse,
        title: const Text('개발 진단 · UI 미리보기', style: TextStyle(fontSize: 15)),
        actions: [
          PopupMenuButton<VoidCallback>(
            tooltip: '예시 화면 열기',
            icon: const Icon(Icons.view_carousel_outlined),
            onSelected: (open) => open(),
            itemBuilder: (_) => [
              PopupMenuItem(
                value: _showOverlays,
                child: const Text('오버레이·자막 예시'),
              ),
              PopupMenuItem(
                value: _showStatuses,
                child: const Text('오류·안내 예시'),
              ),
            ],
          ),
          IconButton(
            tooltip: '오버레이 설정',
            onPressed: _openSettings,
            icon: const Icon(Icons.settings_outlined),
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          child: Container(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            decoration: const BoxDecoration(gradient: AppGradients.background),
            padding: EdgeInsets.all(constraints.maxWidth < 600 ? 16 : 32),
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1016),
              child: _content(),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _content() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Text(
        '예시 화면입니다. 실제 창 선택, 캡처, 번역이나 외부 오버레이가 실행되지 않습니다.',
        style: TextStyle(color: AppColors.textInverseMuted, fontSize: 12),
      ),
      const SizedBox(height: 14),
      const Text(
        '개인 번역',
        style: TextStyle(fontSize: 24, color: AppColors.textInverse),
      ),
      const SizedBox(height: 8),
      Align(
        alignment: Alignment.centerLeft,
        child: _running
            ? FloatingStatusBadge(paused: _paused, note: '화면 예시')
            : const WindowsBadge('대기'),
      ),
      const SizedBox(height: 20),
      _targetCard(),
      const SizedBox(height: 22),
      LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth < 760) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _previewCard(),
                const SizedBox(height: 20),
                _settingsCard(),
              ],
            );
          }
          return IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: _previewCard()),
                const SizedBox(width: 20),
                SizedBox(width: 336, child: _settingsCard()),
              ],
            ),
          );
        },
      ),
      if (_running) ...[
        const SizedBox(height: 24),
        const Align(
          alignment: Alignment.centerLeft,
          child: WindowsCard(
            padding: EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Text('작은 제어 창 · 화면 예시', style: TextStyle(fontSize: 16)),
          ),
        ),
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerLeft,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: _controls(),
          ),
        ),
      ],
    ],
  );

  Widget _targetCard() => WindowsCard(
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 17),
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 16,
      runSpacing: 12,
      children: [
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _target == null ? '번역할 대상 창을 선택해 주세요' : '선택한 대상 · 예시',
              style: const TextStyle(fontSize: 17),
            ),
            const SizedBox(height: 7),
            Text(
              _target?.title ?? '창을 선택한 뒤 번역을 시작할 수 있어요.',
              style: const TextStyle(fontSize: 13, color: WindowsColors.muted),
            ),
          ],
        ),
        WindowsButton(
          _target == null ? '대상 창 선택' : '대상 변경',
          width: 144,
          kind: WindowsButtonKind.primary,
          onPressed: _chooseTarget,
        ),
      ],
    ),
  );

  Widget _previewCard() => WindowsCard(
    padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('화면 미리보기', style: TextStyle(fontSize: 15)),
        const SizedBox(height: 14),
        if (_target == null)
          Container(
            constraints: const BoxConstraints(minHeight: 340),
            alignment: Alignment.center,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: WindowsColors.surface,
              borderRadius: BorderRadius.circular(AppRadius.medium),
            ),
            child: const Text(
              '대상 창을 선택하면 화면이 여기에 표시됩니다.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, color: WindowsColors.muted),
            ),
          )
        else ...[
          OverlayExample(
            kind: OverlayExampleKind.game,
            showOriginal: !_running || _original,
            region: _region,
          ),
          const SizedBox(height: 10),
          const Text(
            '예시 이미지 · 실제 화면이 아닙니다',
            style: TextStyle(fontSize: 11, color: WindowsColors.muted),
          ),
        ],
      ],
    ),
  );

  Widget _settingsCard() => WindowsCard(
    padding: const EdgeInsets.fromLTRB(20, 13, 20, 20),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('번역 설정', style: TextStyle(fontSize: 16)),
            const SizedBox(height: 19),
            _field('원본 언어', _settings.source),
            const SizedBox(height: 20),
            _field('번역 언어', _settings.target),
            const SizedBox(height: 28),
            WindowsButton(
              '영역 지정',
              onPressed: _target == null ? null : _chooseRegion,
            ),
            const SizedBox(height: 16),
            Text(
              _target == null
                  ? '먼저 대상 창을 선택해 주세요.'
                  : _region == null
                  ? '전체 영역 · 예시'
                  : '선택한 영역 · 예시',
              style: const TextStyle(fontSize: 12, color: WindowsColors.muted),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(top: 28),
          child: WindowsButton(
            '번역 시작 · 예시',
            kind: WindowsButtonKind.primary,
            onPressed: _target == null || _running
                ? null
                : () => setState(() => _running = true),
          ),
        ),
      ],
    ),
  );

  Widget _field(String label, String value) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        label,
        style: const TextStyle(fontSize: 12, color: WindowsColors.muted),
      ),
      const SizedBox(height: 5),
      Material(
        color: Colors.white,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.medium),
          side: const BorderSide(color: WindowsColors.fieldBorder),
        ),
        child: InkWell(
          onTap: _openSettings,
          child: Container(
            height: 35,
            alignment: Alignment.centerLeft,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text(value, style: const TextStyle(fontSize: 13)),
          ),
        ),
      ),
    ],
  );

  Widget _controls() => WindowsCard(
    child: _collapsed
        ? FloatingControlBar(
            paused: _paused,
            original: _original,
            note: '예시',
            target: _target?.title ?? '예시 대상',
            onOriginal: _toggleOriginal,
            onPauseToggle: _togglePaused,
            onExpand: () => setState(() => _collapsed = false),
          )
        : SizedBox(
            height: 464,
            child: FloatingControlPanel(
              paused: _paused,
              original: _original,
              note: '예시',
              target: _target?.title ?? '예시 대상',
              languages: '영어 → ${_settings.target}',
              sentences: const [
                ('ITEM SHOP', '아이템 상점'),
                ('Find the village', '마을 찾기'),
                ('Welcome, adventurer!', '환영합니다, 모험가님!'),
              ],
              onSettings: _openSettings,
              onOriginal: _toggleOriginal,
              speech: _speech,
              onSpeech: () => setState(() => _speech = !_speech),
              onPauseToggle: _togglePaused,
              onStop: _stop,
              onCollapse: () => setState(() => _collapsed = true),
            ),
          ),
  );
}
