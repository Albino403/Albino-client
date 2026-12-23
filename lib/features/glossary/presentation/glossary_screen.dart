import 'package:albino_client/core/theme/app_colors.dart';
import 'package:albino_client/core/theme/app_radius.dart';
import 'package:albino_client/features/glossary/domain/glossary_term.dart';
import 'package:albino_client/features/glossary/presentation/glossary_controller.dart';
import 'package:flutter/material.dart';

class GlossaryScreen extends StatelessWidget {
  const GlossaryScreen({required this.glossary, super.key});

  final GlossaryController glossary;

  Future<void> _edit(BuildContext context, [GlossaryTerm? term]) =>
      showDialog<void>(
        context: context,
        builder: (_) => _TermDialog(glossary: glossary, term: term),
      );

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: ListenableBuilder(
              listenable: glossary,
              builder: (context, _) {
                final terms = glossary.terms;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 14,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text('돌아가기'),
                        ),
                        OutlinedButton(
                          onPressed: () => _edit(context),
                          child: const Text('용어 추가'),
                        ),
                      ],
                    ),
                    Text(
                      '용어 사전 (${terms.length}/${GlossaryController.maxTerms})',
                      style: textTheme.titleMedium,
                    ),
                    Text(
                      '화면 번역을 다음에 시작할 때부터 적용돼요. 영어 대문자와 소문자를 구분해요. '
                      '등록한 용어는 번역할 때 번역 서버와 번역 업체로 전송되니 개인 정보는 넣지 마세요.',
                      style: textTheme.bodySmall,
                    ),
                    if (glossary.hasStorageError)
                      Text(
                        '용어를 저장하지 못했어요. 앱을 다시 켜면 바꾼 내용이 사라질 수 있어요.',
                        style: textTheme.bodyMedium?.copyWith(
                          color: AppColors.danger,
                        ),
                      ),
                    Expanded(
                      child: terms.isEmpty
                          ? Center(
                              child: Text(
                                '등록한 용어가 없어요.',
                                style: textTheme.bodyMedium,
                              ),
                            )
                          : ListView.separated(
                              itemCount: terms.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 6),
                              itemBuilder: (context, index) =>
                                  _row(context, terms[index]),
                            ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _row(BuildContext context, GlossaryTerm term) {
    final textTheme = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.only(left: 14, right: 6, top: 6, bottom: 6),
      decoration: BoxDecoration(
        color: AppColors.backgroundSurface,
        border: Border.all(color: AppColors.borderDefault),
        borderRadius: BorderRadius.circular(AppRadius.medium),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(term.source, style: textTheme.bodySmall),
                Text(term.target, style: textTheme.labelMedium),
              ],
            ),
          ),
          IconButton(
            tooltip: '${term.source} 수정',
            onPressed: () => _edit(context, term),
            icon: const Icon(Icons.edit_outlined, size: 18),
          ),
          IconButton(
            tooltip: '${term.source} 삭제',
            onPressed: () => glossary.remove(term),
            icon: const Icon(Icons.delete_outline, size: 18),
          ),
        ],
      ),
    );
  }
}

class _TermDialog extends StatefulWidget {
  const _TermDialog({required this.glossary, this.term});

  final GlossaryController glossary;

  /// 고칠 용어. 새로 추가하면 null이다.
  final GlossaryTerm? term;

  @override
  State<_TermDialog> createState() => _TermDialogState();
}

class _TermDialogState extends State<_TermDialog> {
  late final _source = TextEditingController(text: widget.term?.source);
  late final _target = TextEditingController(text: widget.term?.target);
  GlossaryProblem? _problem;

  @override
  void dispose() {
    _source.dispose();
    _target.dispose();
    super.dispose();
  }

  void _save() {
    final problem = widget.glossary.save(
      _source.text,
      _target.text,
      replaced: widget.term,
    );
    if (problem == null) {
      Navigator.pop(context);
    } else {
      setState(() => _problem = problem);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.term == null ? '용어 추가' : '용어 수정'),
    content: SizedBox(
      width: 320,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          TextField(
            key: const ValueKey('glossary-source'),
            controller: _source,
            autofocus: true,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(labelText: '원문'),
          ),
          TextField(
            key: const ValueKey('glossary-target'),
            controller: _target,
            decoration: const InputDecoration(labelText: '번역'),
            onSubmitted: (_) => _save(),
          ),
          if (_problem case final problem?)
            Semantics(
              liveRegion: true,
              child: Text(
                problem.message,
                style: const TextStyle(fontSize: 12, color: AppColors.danger),
              ),
            ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('취소'),
      ),
      FilledButton(onPressed: _save, child: const Text('저장')),
    ],
  );
}
