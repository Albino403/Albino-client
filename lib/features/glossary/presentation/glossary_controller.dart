import 'dart:io';

import 'package:albino_client/core/storage/json_file.dart';
import 'package:albino_client/features/glossary/domain/glossary_term.dart';
import 'package:flutter/foundation.dart';

/// 용어를 저장하지 않은 이유.
enum GlossaryProblem {
  empty('원문과 번역을 모두 입력해 주세요.'),
  tooLong('원문과 번역은 각각 100자까지 쓸 수 있어요.'),
  duplicate('이미 등록한 원문이에요.'),
  full('용어는 200개까지 등록할 수 있어요.');

  const GlossaryProblem(this.message);

  final String message;
}

/// 사용자가 등록한 용어를 최신순으로 관리한다.
final class GlossaryController extends ChangeNotifier {
  /// [directory]가 null이면 실행 중에만 용어를 유지한다.
  GlossaryController(Directory? directory)
    : _file = directory == null
          ? null
          : JsonFile(
              File('${directory.path}${Platform.pathSeparator}glossary.json'),
            );

  /// 서버가 요청 하나에서 받는 용어 수.
  static const maxTerms = 200;

  final JsonFile? _file;
  List<GlossaryTerm> _terms = const [];
  bool _hasStorageError = false;
  bool _isDisposed = false;

  List<GlossaryTerm> get terms => _terms;

  /// 마지막 저장이 실패했는지 여부.
  bool get hasStorageError => _hasStorageError;

  /// 잘못된 용어 하나 때문에 서버가 번역 요청을 거절하지 않도록 걸러 낸다.
  Future<void> load() async {
    final json = await _file?.read();
    if (json is! List<Object?>) return;
    final terms = <GlossaryTerm>[];
    for (final term in json.map(GlossaryTerm.tryParse).nonNulls) {
      if (_problemOf(term, terms) == null) terms.add(term);
    }
    _terms = terms;
    _notify();
  }

  /// [replaced]를 주면 그 용어를 고치고, 없으면 새로 추가한다.
  GlossaryProblem? save(
    String source,
    String target, {
    GlossaryTerm? replaced,
  }) {
    final term = GlossaryTerm(source: source.trim(), target: target.trim());
    final index = replaced == null ? -1 : _terms.indexOf(replaced);
    final others = [..._terms];
    if (index >= 0) others.removeAt(index);
    final problem = _problemOf(term, others);
    if (problem != null) return problem;
    _change(others..insert(index < 0 ? 0 : index, term));
    return null;
  }

  void remove(GlossaryTerm term) => _change([..._terms]..remove(term));

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }

  static GlossaryProblem? _problemOf(
    GlossaryTerm term,
    List<GlossaryTerm> others,
  ) {
    if (term.source.trim().isEmpty || term.target.trim().isEmpty) {
      return GlossaryProblem.empty;
    }
    if (term.source.length > GlossaryTerm.maxLength ||
        term.target.length > GlossaryTerm.maxLength) {
      return GlossaryProblem.tooLong;
    }
    if (others.any((other) => other.source == term.source)) {
      return GlossaryProblem.duplicate;
    }
    return others.length >= maxTerms ? GlossaryProblem.full : null;
  }

  Future<void> _change(List<GlossaryTerm> terms) async {
    _terms = terms;
    _notify();
    try {
      await _file?.write([for (final term in terms) term.toJson()]);
      _hasStorageError = false;
    } on FileSystemException {
      _hasStorageError = true;
    }
    _notify();
  }

  void _notify() {
    if (!_isDisposed) notifyListeners();
  }
}
