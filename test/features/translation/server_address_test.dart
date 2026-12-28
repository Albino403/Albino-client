import 'dart:convert';
import 'dart:io';

import 'package:albino_client/features/translation/data/server_address.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory directory;
  final launch = Uri.parse('http://10.0.0.1:8000');
  final file = Uri.parse('http://10.0.0.3:8000');

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('albino_server_');
  });
  tearDown(() => directory.delete(recursive: true));

  test('reads typed addresses with or without http', () {
    expect(
      ServerAddress.parse(' 192.168.1.2:8000 '),
      Uri.parse('http://192.168.1.2:8000'),
    );
    expect(
      ServerAddress.parse('https://school.example'),
      Uri.parse('https://school.example'),
    );
    for (final text in ['', '   ', 'ftp://host', 'http://', 'bad host']) {
      expect(ServerAddress.parse(text), isNull, reason: text);
    }
  });

  test('a saved address is used from now and on the next start', () async {
    final address = ServerAddress();
    await address.load(directory: directory, fallback: file);
    expect(address.current, file);

    var changes = 0;
    address.addListener(() => changes++);
    final saved = Uri.parse('http://192.168.1.2:8000');
    await address.save(saved);
    expect(address.current, saved);
    expect(changes, 1);

    final next = ServerAddress();
    await next.load(directory: directory, fallback: file);
    expect(next.current, saved);
    expect(next.saved, saved);
  });

  test('an address given at launch comes before the saved one', () async {
    final before = ServerAddress();
    await before.load(directory: directory);
    await before.save(Uri.parse('http://192.168.1.2:8000'));

    final address = ServerAddress();
    await address.load(directory: directory, launch: launch, fallback: file);
    expect(address.current, launch);

    // 실행 중에 바꾸면 이번 실행에는 바꾼 주소를 쓴다.
    final changed = Uri.parse('http://192.168.1.9:8000');
    await address.save(changed);
    expect(address.current, changed);
  });

  test('a broken saved file is ignored', () async {
    await File(
      '${directory.path}${Platform.pathSeparator}server.json',
    ).writeAsString(jsonEncode({'address': 'not an address'}));
    final address = ServerAddress();
    await address.load(directory: directory, fallback: file);
    expect(address.saved, isNull);
    expect(address.current, file);
  });

  test('without a data folder the address is kept for this run', () async {
    final address = ServerAddress();
    await address.load();
    expect(address.current, isNull);
    await address.save(launch);
    expect(address.current, launch);
  });
}
