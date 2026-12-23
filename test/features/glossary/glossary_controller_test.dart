import 'dart:io';

import 'package:albino_client/features/glossary/presentation/glossary_controller.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory directory;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('albino_glossary_');
  });
  tearDown(() => directory.delete(recursive: true));

  File file() => File('${directory.path}/glossary.json');

  GlossaryController createGlossary([Directory? directory]) {
    final glossary = GlossaryController(directory);
    addTearDown(glossary.dispose);
    return glossary;
  }

  List<String> pairs(GlossaryController glossary) => [
    for (final term in glossary.terms) '${term.source}=${term.target}',
  ];

  /// Resolves after the write that the change before it started.
  Future<void> saved(GlossaryController glossary, void Function() change) {
    var notified = 0;
    final done = expectLater(
      Stream.periodic(const Duration(milliseconds: 5), (_) => notified),
      emitsThrough(2),
    );
    glossary.addListener(() => notified++);
    change();
    return done;
  }

  test('keeps added, edited and removed terms', () async {
    final glossary = createGlossary(directory);
    await saved(glossary, () => glossary.save(' Captain ', ' 대장 '));
    final added = createGlossary(directory);
    await added.load();
    expect(pairs(added), ['Captain=대장']);

    await saved(added, () => added.save('Potion', '물약'));
    final captain = added.terms.last;
    await saved(added, () => added.save('Captain', '선장', replaced: captain));
    expect(pairs(added), ['Potion=물약', 'Captain=선장']);
    await saved(added, () => added.remove(added.terms.first));
    final changed = createGlossary(directory);
    await changed.load();
    expect(pairs(changed), ['Captain=선장']);
  });

  test('refuses terms that the server would reject', () {
    final glossary = createGlossary();
    expect(glossary.save('  ', '대장'), GlossaryProblem.empty);
    expect(glossary.save('Captain', ''), GlossaryProblem.empty);
    expect(glossary.save('a' * 101, '대장'), GlossaryProblem.tooLong);
    expect(glossary.save('Captain', '가' * 101), GlossaryProblem.tooLong);
    expect(glossary.save('Captain', '대장'), isNull);
    expect(glossary.save('Captain ', '선장'), GlossaryProblem.duplicate);
    // The server tells upper and lower case apart.
    expect(glossary.save('captain', '선장'), isNull);
    expect(
      glossary.save('captain', '대장', replaced: glossary.terms.last),
      GlossaryProblem.duplicate,
    );
    for (var i = 2; i < GlossaryController.maxTerms; i++) {
      expect(glossary.save('$i', '$i'), isNull);
    }
    expect(glossary.save('last', '끝'), GlossaryProblem.full);
    expect(
      glossary.save('first', '처음', replaced: glossary.terms.first),
      isNull,
    );
    expect(glossary.terms, hasLength(GlossaryController.maxTerms));
  });

  test('skips broken terms in the file', () async {
    await file().writeAsString(
      '[{"source":"A","target":"가"},{"source":"A","target":"나"},'
      '{"source":"","target":"다"},{"source":"B"},3]',
    );
    final glossary = createGlossary(directory);
    await glossary.load();
    expect(pairs(glossary), ['A=가']);
  });

  test('reports a failed write but keeps the term', () async {
    // A folder in place of the file cannot be replaced.
    await Directory('${file().path}/x').create(recursive: true);
    final glossary = createGlossary(directory);
    await saved(glossary, () => glossary.save('Captain', '대장'));
    expect(glossary.hasStorageError, isTrue);
    expect(pairs(glossary), ['Captain=대장']);
  });
}
