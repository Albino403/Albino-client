import 'package:albino_client/core/theme/app_colors.dart';
import 'package:albino_client/core/theme/app_radius.dart';
import 'package:albino_client/features/translator/mock_scene.dart';
import 'package:albino_client/features/translator/windows_panels.dart';
import 'package:flutter/material.dart';

enum OverlayExampleKind {
  game(
    '게임 화면',
    '게임 화면 오버레이 · 간판 / 메뉴 / NPC',
    '배치를 확인하기 위한 예시 장면입니다. 실제 게임 화면이 아닙니다.',
    '선택된 영역만 가리는 배치 예시입니다. 실제 오버레이는 연결 전입니다.',
  ),
  longText(
    '긴 번역문',
    '긴 번역문 · 줄바꿈과 원본 보기',
    '번역문은 박스 안에서 줄바꿈하고, 최소 글자 크기 이하로 줄이지 않습니다.',
    '원본 보기를 켜면 번역 박스와 가림 배경을 함께 숨깁니다.',
  ),
  subtitle(
    '영상 자막',
    '영상에 표시된 영어 자막 번역',
    '화면에 그려진 자막 문자를 번역하는 예시입니다. 음성 인식은 사용하지 않습니다.',
    '가림 배경과 번역문은 원래 자막 영역에 함께 배치됩니다.',
  );

  const OverlayExampleKind(this.tab, this.title, this.description, this.note);

  final String tab;
  final String title;
  final String description;
  final String note;
}

/// The 912×450 overlay placements of the Figma WD-D frames, drawn over a
/// local illustration. Nothing is captured, recognized or translated.
class OverlayExample extends StatelessWidget {
  const OverlayExample({
    required this.kind,
    required this.showOriginal,
    this.onToggleOriginal,
    this.region,
    super.key,
  });

  final OverlayExampleKind kind;
  final bool showOriginal;
  final VoidCallback? onToggleOriginal;
  final Rect? region;

  static const _size = Size(912, 450);

  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: _size.width / _size.height,
    child: FittedBox(
      child: SizedBox.fromSize(
        size: _size,
        child: Stack(
          children: [
            const Positioned.fill(child: MockScene()),
            ...switch (kind) {
              OverlayExampleKind.game => _game(),
              OverlayExampleKind.longText => _longText(),
              OverlayExampleKind.subtitle => _subtitle(),
            },
            if (region case final r?)
              Positioned.fromRect(
                rect: Rect.fromLTRB(
                  r.left * _size.width,
                  r.top * _size.height,
                  r.right * _size.width,
                  r.bottom * _size.height,
                ),
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border.all(color: Colors.white, width: 2),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );

  List<Widget> _game() => showOriginal
      ? const []
      : [
          _box(const Rect.fromLTWH(102, 212, 160, 38), [_line('아이템 상점')]),
          _box(const Rect.fromLTWH(706, 22, 160, 38), [_line('마을 찾기')]),
          _box(const Rect.fromLTWH(214, 372, 410, 60), [_line('환영합니다, 모험가님!')]),
          _box(
            const Rect.fromLTWH(676, 204, 210, 188),
            outlined: false,
            padding: const EdgeInsets.fromLTRB(16, 11, 16, 11),
            [
              _line('아이템', size: 16),
              for (final item in const ['회복 물약', '강철 장검', '여행자의 망토'])
                Padding(
                  padding: const EdgeInsets.only(top: 13),
                  child: _line(item),
                ),
            ],
          ),
        ];

  List<Widget> _longText() => [
    if (!showOriginal)
      _box(
        const Rect.fromLTWH(130, 284, 650, 132),
        padding: const EdgeInsets.fromLTRB(22, 13, 22, 11),
        [
          const Expanded(
            child: Text(
              '모험가여, 오래된 마을을 지나 북쪽 숲으로 향하세요.\n'
              '성문 앞에서 기다리는 수호자에게 이 편지를 전해 주세요.',
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 18,
                height: 32 / 18,
                color: Colors.white,
              ),
            ),
          ),
          const Text(
            '최대 3줄 이후 말줄임',
            style: TextStyle(fontSize: 12, color: AppColors.lavender),
          ),
        ],
      ),
    Positioned(
      left: 4,
      top: 16,
      child: InkWell(
        onTap: onToggleOriginal,
        child: WindowsBadge(showOriginal ? '번역 보기로 돌아가기' : '원본 보기로 비교'),
      ),
    ),
  ];

  List<Widget> _subtitle() => [
    Positioned.fromRect(
      rect: const Rect.fromLTWH(118, 334, 676, 64),
      child: Container(
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: 24),
        decoration: BoxDecoration(
          color: AppColors.night,
          borderRadius: BorderRadius.circular(AppRadius.medium),
        ),
        child: Text(
          showOriginal
              ? 'This village has been quiet for a long time.'
              : '이 마을에 손님이 온 건 오랜만이라네.',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 20, color: Colors.white),
        ),
      ),
    ),
    Positioned(
      left: 754,
      top: 14,
      child: WindowsButton(
        showOriginal ? '번역 보기' : '원본 보기',
        width: 142,
        onPressed: onToggleOriginal,
      ),
    ),
  ];

  static Widget _box(
    Rect rect,
    List<Widget> children, {
    bool outlined = true,
    EdgeInsets padding = const EdgeInsets.fromLTRB(11, 7, 11, 0),
  }) => Positioned.fromRect(
    rect: rect,
    child: Container(
      padding: padding,
      decoration: BoxDecoration(
        color: AppColors.night,
        border: outlined ? Border.all(color: AppColors.lavender) : null,
        borderRadius: BorderRadius.circular(AppRadius.small),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      ),
    ),
  );

  static Widget _line(String text, {double size = 15}) => Text(
    text,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: TextStyle(fontSize: size, height: 22 / size, color: Colors.white),
  );
}

class OverlayExamplesDialog extends StatefulWidget {
  const OverlayExamplesDialog({super.key});

  @override
  State<OverlayExamplesDialog> createState() => _OverlayExamplesDialogState();
}

class _OverlayExamplesDialogState extends State<OverlayExamplesDialog> {
  OverlayExampleKind _kind = OverlayExampleKind.game;
  bool _original = false;

  @override
  Widget build(BuildContext context) => WindowsTheme(
    child: Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 960),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ExampleTabs(
                labels: [
                  for (final kind in OverlayExampleKind.values) kind.tab,
                ],
                selected: _kind.index,
                onSelected: (index) => setState(() {
                  _kind = OverlayExampleKind.values[index];
                  _original = false;
                }),
              ),
              const SizedBox(height: 10),
              WindowsFrame(
                header: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 16, 24, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        _kind == OverlayExampleKind.subtitle && _original
                            ? '영상 자막 · 원본 보기'
                            : _kind.title,
                        style: const TextStyle(fontSize: 21),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _kind.description,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textInverseMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                body: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      OverlayExample(
                        kind: _kind,
                        showOriginal: _original,
                        onToggleOriginal: () =>
                            setState(() => _original = !_original),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        _kind.note,
                        style: const TextStyle(
                          fontSize: 12,
                          color: WindowsColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Development-only switcher, kept outside the frames it switches between.
class ExampleTabs extends StatelessWidget {
  const ExampleTabs({
    required this.labels,
    required this.selected,
    required this.onSelected,
    super.key,
  });

  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 6,
    runSpacing: 6,
    children: [
      for (final (index, label) in labels.indexed)
        WindowsButton(
          label,
          kind: index == selected
              ? WindowsButtonKind.primary
              : WindowsButtonKind.secondary,
          onPressed: () => onSelected(index),
        ),
    ],
  );
}
