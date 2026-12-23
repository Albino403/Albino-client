import 'dart:io';

import 'package:albino_client/features/history/presentation/history_controller.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory directory;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('albino_history_');
  });
  tearDown(() => directory.delete(recursive: true));

  HistoryController createHistory() {
    final history = HistoryController(directory);
    addTearDown(history.dispose);
    return history;
  }

  test('saves new sentences once with the latest first', () async {
    final history = createHistory();
    await history.add([(text: 'Hello', translatedText: '안녕')]);
    await history.add([
      (text: 'Hello', translatedText: '안녕'),
      (text: 'Bye', translatedText: '잘 가'),
    ]);

    final restored = createHistory();
    await restored.load();
    expect(restored.entries.map((entry) => entry.text), ['Bye', 'Hello']);
    expect(restored.entries.last.translatedText, '안녕');
  });

  test('keeps a limited number of sentences', () async {
    final history = createHistory();
    await history.add([
      for (var i = 0; i < HistoryController.maxEntries + 10; i++)
        (text: '$i', translatedText: '$i'),
    ]);
    expect(history.entries, hasLength(HistoryController.maxEntries));
  });

  test('deletes the file when cleared', () async {
    final history = createHistory();
    await history.add([(text: 'Hello', translatedText: '안녕')]);
    expect(directory.listSync(), hasLength(1));
    await history.clear();
    expect(history.entries, isEmpty);
    expect(directory.listSync(), isEmpty);
  });
}
