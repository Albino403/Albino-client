import 'package:albino_client/core/platform/platform_text.dart';
import 'package:albino_client/core/theme/app_buttons.dart';
import 'package:albino_client/core/theme/app_colors.dart';
import 'package:albino_client/core/theme/app_gradients.dart';
import 'package:albino_client/core/theme/app_radius.dart';
import 'package:albino_client/features/translation/domain/translation_options.dart';
import 'package:albino_client/features/translation/presentation/server_connection_section.dart';
import 'package:albino_client/features/translator/desktop_panels.dart';
import 'package:albino_client/features/translator/overlay_style_section.dart';
import 'package:albino_client/features/translator/windows_panels.dart';
import 'package:flutter/material.dart';

const settingsDiagnostics = 'diagnostics';
const _accent = AppColors.brandPrimary;
const _ink = AppColors.textPrimary;
const _muted = AppColors.textSecondary;
const _border = AppColors.borderStrong;

/// Choices made in the settings dialog. [fontSize] only changes the preview in
/// the dialog; the others are used by the translation.
class TranslationSettings {
  const TranslationSettings({
    this.source = '자동 감지',
    this.target = '한국어',
    this.field = TranslationField.general,
    this.fontSize = 18,
    this.textColor = const Color(0xffffffff),
    this.backgroundColor = const Color(0xff171b27),
    this.opacity = 1,
    this.saveHistory = false,
    this.dualCaptions = false,
  });

  final String source;
  final String target;

  /// What the text is about, which sets the tone of the translation.
  final TranslationField field;
  final double fontSize;
  final Color textColor;
  final Color backgroundColor;
  final double opacity;

  /// Whether the user agreed to keep translated sentences on this PC.
  final bool saveHistory;

  /// Whether captions over a video also show the original sentence.
  final bool dualCaptions;

  TranslationSettings copyWith({
    String? source,
    String? target,
    TranslationField? field,
    double? fontSize,
    Color? textColor,
    Color? backgroundColor,
    double? opacity,
    bool? saveHistory,
    bool? dualCaptions,
  }) => TranslationSettings(
    source: source ?? this.source,
    target: target ?? this.target,
    field: field ?? this.field,
    fontSize: fontSize ?? this.fontSize,
    textColor: textColor ?? this.textColor,
    backgroundColor: backgroundColor ?? this.backgroundColor,
    opacity: opacity ?? this.opacity,
    saveHistory: saveHistory ?? this.saveHistory,
    dualCaptions: dualCaptions ?? this.dualCaptions,
  );
}

class TranslationSettingsDialog extends StatefulWidget {
  const TranslationSettingsDialog({
    required this.initial,
    required this.showDiagnostics,
    this.onOpenHistory,
    this.onOpenGlossary,
    super.key,
  });

  final TranslationSettings initial;
  final bool showDiagnostics;

  /// Opens the saved history. The history section is hidden when null.
  final VoidCallback? onOpenHistory;

  /// Opens the user's terms. The section is hidden when null.
  final VoidCallback? onOpenGlossary;

  @override
  State<TranslationSettingsDialog> createState() =>
      _TranslationSettingsDialogState();
}

class _TranslationSettingsDialogState extends State<TranslationSettingsDialog> {
  late TranslationSettings _draft;
  late final TextEditingController _textColor;
  late final TextEditingController _backgroundColor;
  bool _textValid = true;
  bool _backgroundValid = true;

  static String _hex(Color color) =>
      '#${(color.toARGB32() & 0xffffff).toRadixString(16).padLeft(6, '0').toUpperCase()}';

  @override
  void initState() {
    super.initState();
    _draft = widget.initial;
    _textColor = TextEditingController(text: _hex(_draft.textColor));
    _backgroundColor = TextEditingController(
      text: _hex(_draft.backgroundColor),
    );
  }

  @override
  void dispose() {
    _textColor.dispose();
    _backgroundColor.dispose();
    super.dispose();
  }

  void _colorChanged(String value, {required bool background}) {
    final valid = RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(value);
    setState(() {
      if (background) {
        _backgroundValid = valid;
      } else {
        _textValid = valid;
      }
      if (valid) {
        final color = Color(
          int.parse(value.substring(1), radix: 16) | 0xff000000,
        );
        _draft = background
            ? _draft.copyWith(backgroundColor: color)
            : _draft.copyWith(textColor: color);
      }
    });
  }

  void _reset() {
    const defaults = TranslationSettings();
    setState(() {
      _draft = defaults;
      _textColor.text = _hex(defaults.textColor);
      _backgroundColor.text = _hex(defaults.backgroundColor);
      _textValid = true;
      _backgroundValid = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final fieldBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.medium),
      borderSide: const BorderSide(color: _border),
      gapPadding: 0,
    );
    final theme = Theme.of(context).copyWith(
      textTheme: figmaTextTheme(context, color: _ink),
      colorScheme: Theme.of(context).colorScheme.copyWith(primary: _accent),
      inputDecorationTheme: InputDecorationTheme(
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        border: fieldBorder,
        enabledBorder: fieldBorder,
      ),
    );

    return Theme(
      data: theme,
      child: Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        child: SizedBox(
          width: 720,
          child: WindowsFrame(
            header: Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 14),
              child: Semantics(
                header: true,
                namesRoute: true,
                child: const Text('오버레이 설정', style: TextStyle(fontSize: 23)),
              ),
            ),
            body: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const OverlayStyleSection(),
                  const SizedBox(height: 24),
                  const Text('언어와 색상', style: TextStyle(fontSize: 15)),
                  const SizedBox(height: 4),
                  const Text(
                    '적용을 누르면 색상과 불투명도가 실제 번역 화면에 반영돼요. 고대비를 켜면 고대비 색으로 보여요. 언어와 번역 분야는 다음 번역부터 적용돼요. 일본어로 번역할 때는 음성 읽기와 용어 사전을 쓰지 않아요. 아래 글자 크기는 예시 미리보기에만 적용돼요.',
                    style: TextStyle(fontSize: 13, color: _muted),
                  ),
                  const SizedBox(height: 16),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final width = constraints.maxWidth >= 500
                          ? (constraints.maxWidth - 20) / 2
                          : constraints.maxWidth;
                      return Wrap(
                        spacing: 20,
                        runSpacing: 24,
                        children: [
                          _field(
                            width,
                            '원본 언어',
                            _select<String>(
                              label: '원본 언어',
                              key: const ValueKey('settings-source'),
                              width: width,
                              value: _draft.source,
                              options: {
                                for (final language in SourceLanguage.values)
                                  language.label: language.label,
                              },
                              onChanged: (value) => setState(
                                () => _draft = _draft.copyWith(
                                  source: value,
                                  // A language is not translated to itself.
                                  target: value == _draft.target
                                      ? TargetLanguage.values
                                            .firstWhere(
                                              (language) =>
                                                  language.label == value,
                                            )
                                            .other
                                            .label
                                      : null,
                                ),
                              ),
                            ),
                          ),
                          _field(
                            width,
                            '번역 언어',
                            _select<String>(
                              label: '번역 언어',
                              key: const ValueKey('settings-target'),
                              width: width,
                              value: _draft.target,
                              options: {
                                for (final language in TargetLanguage.values)
                                  language.label: language.label,
                              },
                              onChanged: (value) => setState(
                                () => _draft = _draft.copyWith(
                                  target: value,
                                  source: value == _draft.source
                                      ? SourceLanguage.automatic.label
                                      : null,
                                ),
                              ),
                            ),
                          ),
                          _field(
                            width,
                            '번역 분야',
                            _select<TranslationField>(
                              label: '번역 분야',
                              key: const ValueKey('settings-field'),
                              width: width,
                              value: _draft.field,
                              options: {
                                for (final field in TranslationField.values)
                                  field: field.label,
                              },
                              onChanged: (value) => setState(
                                () => _draft = _draft.copyWith(field: value),
                              ),
                            ),
                          ),
                          _field(
                            width,
                            '번역 글자 크기',
                            _select<double>(
                              label: '번역 글자 크기',
                              key: const ValueKey('settings-font-size'),
                              width: width,
                              value: _draft.fontSize,
                              options: {
                                for (final size in [
                                  12.0,
                                  14.0,
                                  16.0,
                                  18.0,
                                  20.0,
                                  24.0,
                                  28.0,
                                  32.0,
                                ])
                                  size: '${size.toInt()} px',
                              },
                              onChanged: (value) => setState(
                                () => _draft = _draft.copyWith(fontSize: value),
                              ),
                            ),
                          ),
                          _field(
                            width,
                            '글자 색상',
                            Semantics(
                              label: '글자 색상',
                              child: TextField(
                                key: const ValueKey('settings-text-color'),
                                controller: _textColor,
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: _ink,
                                ),
                                decoration: InputDecoration(
                                  suffixIconConstraints: const BoxConstraints(
                                    minWidth: 34,
                                    minHeight: 34,
                                  ),
                                  errorText: _textValid
                                      ? null
                                      : '#RRGGBB 형식으로 입력해 주세요',
                                  suffixIcon: _colorMenu(background: false),
                                ),
                                onChanged: (value) =>
                                    _colorChanged(value, background: false),
                              ),
                            ),
                          ),
                          _field(
                            width,
                            '배경색',
                            Semantics(
                              label: '배경색',
                              child: TextField(
                                key: const ValueKey(
                                  'settings-background-color',
                                ),
                                controller: _backgroundColor,
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: _ink,
                                ),
                                decoration: InputDecoration(
                                  suffixIconConstraints: const BoxConstraints(
                                    minWidth: 34,
                                    minHeight: 34,
                                  ),
                                  errorText: _backgroundValid
                                      ? null
                                      : '#RRGGBB 형식으로 입력해 주세요',
                                  suffixIcon: _colorMenu(background: true),
                                ),
                                onChanged: (value) =>
                                    _colorChanged(value, background: true),
                              ),
                            ),
                          ),
                          _field(
                            width,
                            '배경 불투명도',
                            _select<int>(
                              label: '배경 불투명도',
                              key: const ValueKey('settings-opacity'),
                              width: width,
                              value: (_draft.opacity * 100).round(),
                              options: {
                                for (final percent in [0, 25, 50, 75, 85, 100])
                                  percent: '$percent %',
                              },
                              onChanged: (value) => setState(
                                () => _draft = _draft.copyWith(
                                  opacity: value / 100,
                                ),
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 24),
                  Text(
                    '미리보기 · ${_draft.source} → ${_draft.target}',
                    key: const ValueKey('settings-preview-languages'),
                    style: const TextStyle(fontSize: 12, color: _muted),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    key: const ValueKey('settings-preview'),
                    height: 100,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      gradient: AppGradients.preview,
                      borderRadius: BorderRadius.circular(AppRadius.medium),
                    ),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 342),
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 22,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: _draft.backgroundColor.withValues(
                            alpha: _draft.opacity,
                          ),
                          borderRadius: BorderRadius.circular(AppRadius.small),
                        ),
                        child: Text(
                          _draft.target == TargetLanguage.japanese.label
                              ? 'ようこそ、冒険者さん！'
                              : '환영합니다, 모험가님!',
                          key: const ValueKey('settings-preview-text'),
                          textAlign: TextAlign.left,
                          style: TextStyle(
                            fontSize: _draft.fontSize,
                            color: _draft.textColor,
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (_contrastRatio < 3) ...[
                    const SizedBox(height: 8),
                    const Text(
                      '글자와 배경색이 비슷해 읽기 어려울 수 있어요.',
                      key: ValueKey('settings-contrast-warning'),
                      style: TextStyle(fontSize: 12, color: _muted),
                    ),
                  ],
                  const SizedBox(height: 24),
                  _switchRow(
                    key: 'settings-dual-captions',
                    title: '이중 자막',
                    description: '영상 자막에 영어 원문과 번역을 함께 보여줘요.',
                    value: _draft.dualCaptions,
                    onChanged: (value) => setState(
                      () => _draft = _draft.copyWith(dualCaptions: value),
                    ),
                  ),
                  const SizedBox(height: 24),
                  const Text('단축키', style: TextStyle(fontSize: 16)),
                  const SizedBox(height: 4),
                  const Text(
                    '번역하는 동안 다른 창에서도 쓸 수 있어요.',
                    style: TextStyle(fontSize: 12, color: _muted),
                  ),
                  const SizedBox(height: 8),
                  for (final item in [
                    ('일시정지 / 재개', PlatformText.shortcut('P')),
                    ('원본 보기', PlatformText.shortcut('O')),
                    ('오버레이 표시 / 숨김', PlatformText.shortcut('H')),
                    ('번역 종료', PlatformText.shortcut('Q')),
                  ])
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          Expanded(
                            flex: 2,
                            child: Text(
                              item.$1,
                              style: const TextStyle(
                                fontSize: 13,
                                color: _muted,
                              ),
                            ),
                          ),
                          Expanded(
                            child: Text(
                              item.$2,
                              style: const TextStyle(fontSize: 13),
                            ),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 24),
                  if (widget.onOpenGlossary case final onOpenGlossary?) ...[
                    _glossarySection(onOpenGlossary),
                    const SizedBox(height: 24),
                  ],
                  if (widget.onOpenHistory case final onOpenHistory?) ...[
                    _historySection(onOpenHistory),
                    const SizedBox(height: 24),
                  ],
                  const ServerConnectionSection(),
                  if (widget.showDiagnostics)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        onPressed: () =>
                            Navigator.pop(context, settingsDiagnostics),
                        child: const Text('개발 진단'),
                      ),
                    ),
                ],
              ),
            ),
            footer: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final buttonWidth = ((constraints.maxWidth - 16) / 3).clamp(
                    0.0,
                    110.0,
                  );
                  final secondary = AppButtons.soft(
                    minimumSize: const Size(0, 38),
                    padding: EdgeInsets.zero,
                    fontSize: 13,
                  );
                  return Row(
                    children: [
                      SizedBox(
                        width: buttonWidth,
                        child: OutlinedButton(
                          style: secondary,
                          onPressed: _reset,
                          child: const Text('초기화'),
                        ),
                      ),
                      const Spacer(),
                      SizedBox(
                        width: buttonWidth,
                        child: OutlinedButton(
                          style: secondary,
                          onPressed: () => Navigator.pop(context),
                          child: const Text('취소'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: buttonWidth,
                        child: FilledButton(
                          style: AppButtons.primary(
                            minimumSize: const Size(0, 38),
                            padding: EdgeInsets.zero,
                            fontSize: 13,
                          ),
                          onPressed: _textValid && _backgroundValid
                              ? () => Navigator.pop(context, _draft)
                              : null,
                          child: const Text('적용'),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _glossarySection(VoidCallback onOpenGlossary) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Text('용어 사전', style: TextStyle(fontSize: 15)),
      const SizedBox(height: 4),
      const Text(
        '이름이나 게임 용어를 원하는 말로 번역하게 해요. 화면 번역에만 적용돼요.',
        style: TextStyle(fontSize: 12, color: _muted),
      ),
      TextButton(onPressed: onOpenGlossary, child: const Text('용어 사전 열기')),
    ],
  );

  Widget _historySection(VoidCallback onOpenHistory) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _switchRow(
        key: 'settings-save-history',
        title: '번역 기록 저장',
        description: '켜 두면 원문과 번역문을 이 PC에만 저장해요. 화면 이미지는 저장하지 않아요.',
        value: _draft.saveHistory,
        onChanged: (value) =>
            setState(() => _draft = _draft.copyWith(saveHistory: value)),
      ),
      TextButton(onPressed: onOpenHistory, child: const Text('번역 기록 보기')),
    ],
  );

  Widget _switchRow({
    required String key,
    required String title,
    required String description,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) => MergeSemantics(
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontSize: 16)),
              const SizedBox(height: 4),
              Text(
                description,
                style: const TextStyle(fontSize: 12, color: _muted),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Switch(key: ValueKey(key), value: value, onChanged: onChanged),
      ],
    ),
  );

  double get _contrastRatio {
    final background = Color.alphaBlend(
      _draft.backgroundColor.withValues(alpha: _draft.opacity),
      AppColors.night,
    );
    final a = _draft.textColor.computeLuminance();
    final b = background.computeLuminance();
    return a > b ? (a + 0.05) / (b + 0.05) : (b + 0.05) / (a + 0.05);
  }

  Widget _select<T>({
    Key? key,
    required String label,
    required double width,
    required T value,
    required Map<T, String> options,
    required ValueChanged<T> onChanged,
  }) => MergeSemantics(
    child: Semantics(
      button: true,
      child: PopupMenuButton<T>(
        key: key,
        tooltip: '$label 선택',
        position: PopupMenuPosition.under,
        constraints: BoxConstraints(minWidth: width, maxWidth: width),
        color: Colors.white,
        elevation: 4,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.medium),
          side: const BorderSide(color: _border),
        ),
        onSelected: onChanged,
        itemBuilder: (context) => [
          for (final entry in options.entries)
            PopupMenuItem<T>(
              value: entry.key,
              height: 40,
              child: Text(
                entry.value,
                style: const TextStyle(fontSize: 13, color: _ink),
              ),
            ),
        ],
        child: Container(
          height: 34,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            border: Border.all(color: _border),
            borderRadius: BorderRadius.circular(AppRadius.medium),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  options[value]!,
                  style: const TextStyle(fontSize: 13, color: _ink),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const Icon(Icons.keyboard_arrow_down, size: 18, color: _muted),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _colorMenu({required bool background}) => PopupMenuButton<String>(
    tooltip: background ? '배경색 선택' : '글자 색상 선택',
    padding: EdgeInsets.zero,
    constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
    style: IconButton.styleFrom(
      minimumSize: const Size.square(34),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    ),
    icon: const Icon(Icons.palette_outlined, size: 18),
    onSelected: (value) {
      (background ? _backgroundColor : _textColor).text = value;
      _colorChanged(value, background: background);
    },
    itemBuilder: (context) => [
      for (final item in const [
        ('흰색', '#FFFFFF', Color(0xffffffff)),
        ('검정', '#171B27', Color(0xff171b27)),
        ('보라', '#5755E7', Color(0xff5755e7)),
        ('노랑', '#FFE082', Color(0xffffe082)),
      ])
        PopupMenuItem(
          value: item.$2,
          child: Row(
            children: [
              Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  color: item.$3,
                  border: Border.all(color: _border),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(width: 8),
              Text(item.$1),
            ],
          ),
        ),
    ],
  );

  Widget _field(double width, String label, Widget child) => SizedBox(
    width: width,
    child: ReadingGroup(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 12, color: _muted)),
          const SizedBox(height: 5),
          DefaultTextStyle.merge(
            style: const TextStyle(fontSize: 13),
            child: child,
          ),
        ],
      ),
    ),
  );
}
