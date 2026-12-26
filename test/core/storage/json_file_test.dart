import 'dart:io';

import 'package:albino_client/core/storage/json_file.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory directory;
  late File file;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('albino_json_');
    file = File('${directory.path}/nested/data.json');
  });
  tearDown(() => directory.delete(recursive: true));

  test('finds the data folder of each system', () {
    Directory? find(String system, Map<String, String> environment) =>
        JsonFile.appDirectory(
          operatingSystem: system,
          environment: environment,
        );
    expect(
      find('windows', {'APPDATA': r'C:\Roaming'})!.path,
      r'C:\Roaming\Albino',
    );
    expect(
      find('macos', {'HOME': '/Users/me'})!.path,
      '/Users/me/Library/Application Support/Albino',
    );
    expect(find('windows', {}), isNull);
    expect(find('macos', {'HOME': ''}), isNull);
    expect(find('linux', {'HOME': '/home/me'}), isNull);
  });

  test('keeps the last of several overlapping writes', () async {
    final json = JsonFile(file);
    await Future.wait([
      for (var i = 0; i < 5; i++) json.write({'value': i}),
    ]);
    expect(await json.read(), {'value': 4});
    expect(file.parent.listSync(), hasLength(1));
  });

  test('returns null for a missing or damaged file', () async {
    final json = JsonFile(file);
    expect(await json.read(), isNull);
    await file.parent.create();
    await file.writeAsString('{"value":');
    expect(await json.read(), isNull);
  });

  test('writes again after a failed write', () async {
    final json = JsonFile(file);
    await file.parent.parent.create(recursive: true);
    // 폴더가 있어야 할 자리에 파일을 두어 저장을 실패시킨다.
    final blocker = await File(file.parent.path).create();
    await expectLater(json.write(1), throwsA(isA<FileSystemException>()));
    await blocker.delete();
    await json.write(2);
    expect(await json.read(), 2);
  });
}
