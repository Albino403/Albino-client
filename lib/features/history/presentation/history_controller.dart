import 'dart:io';

import 'package:albino_client/core/storage/json_file.dart';
import 'package:albino_client/features/history/domain/history_entry.dart';
import 'package:flutter/foundation.dart';

/// 번역 기록을 최신순으로 관리한다. 동의 여부는 호출하는 쪽에서 확인한다.
final class HistoryController extends ChangeNotifier {
  /// [directory]가 null이면 실행 중에만 기록을 유지한다.
  HistoryController(Directory? directory)
    : _file = directory == null
          ? null
          : JsonFile(
              File('${directory.path}${Platform.pathSeparator}history.json'),
            );

  static const maxEntries = 500;

  final JsonFile? _file;
  List<HistoryEntry> _entries = const [];
  bool _hasStorageError = false;
  bool _isDisposed = false;

  List<HistoryEntry> get entries => _entries;

  /// 마지막 저장이나 삭제가 실패했는지 여부.
  bool get hasStorageError => _hasStorageError;

  Future<void> load() async {
    final json = await _file?.read();
    if (json is List<Object?>) {
      _entries = [...json.map(HistoryEntry.tryParse).nonNulls];
      _notify();
    }
  }

  /// 이미 있는 문장은 다시 넣지 않는다.
  Future<void> add(
    Iterable<({String text, String translatedText})> items,
  ) async {
    final known = {
      for (final entry in _entries) (entry.text, entry.translatedText),
    };
    final now = DateTime.now();
    final added = [
      for (final item in items)
        if (known.add((item.text, item.translatedText)))
          HistoryEntry(
            text: item.text,
            translatedText: item.translatedText,
            translatedAt: now,
          ),
    ];
    if (added.isEmpty) {
      return;
    }
    _entries = [...added, ..._entries].take(maxEntries).toList();
    _notify();
    await _store(
      () async => _file?.write([for (final entry in _entries) entry.toJson()]),
    );
  }

  Future<void> clear() async {
    _entries = const [];
    _notify();
    await _store(() async => _file?.delete());
  }

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }

  Future<void> _store(Future<void> Function() action) async {
    try {
      await action();
      _hasStorageError = false;
    } on FileSystemException {
      _hasStorageError = true;
    }
    _notify();
  }

  void _notify() {
    if (!_isDisposed) {
      notifyListeners();
    }
  }
}
