import 'dart:collection';

import 'package:albino_client/features/translation/domain/translation_result.dart';
import 'package:flutter/foundation.dart';

/// 최근에 번역한 화면을 이미지 내용으로 찾는다.
///
/// 이미지는 메모리에만 두며 번역을 끝낼 때 [clear]로 지운다.
final class TranslationCache {
  TranslationCache({this.capacity = 20});

  final int capacity;
  final LinkedHashMap<Uint8List, TranslationResult> _entries = LinkedHashMap(
    equals: listEquals,
    hashCode: Object.hashAll,
  );

  TranslationResult? find(Uint8List imageBytes) {
    final result = _entries.remove(imageBytes);
    if (result != null) {
      // 다시 넣어 가장 최근에 쓴 항목으로 만든다.
      _entries[imageBytes] = result;
    }
    return result;
  }

  void store(Uint8List imageBytes, TranslationResult result) {
    _entries.remove(imageBytes);
    _entries[imageBytes] = result;
    if (_entries.length > capacity) {
      _entries.remove(_entries.keys.first);
    }
  }

  void clear() => _entries.clear();
}
