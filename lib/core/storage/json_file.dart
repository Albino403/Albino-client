import 'dart:convert';
import 'dart:io';

/// 사용자 폴더에 둘 JSON 파일 하나를 읽고 쓴다.
final class JsonFile {
  JsonFile(this._file);

  final File _file;
  Future<void> _lastWrite = Future.value();

  /// 앱 데이터를 둘 폴더. 폴더를 알 수 없으면 null이다.
  static Directory? appDirectory({
    String? operatingSystem,
    Map<String, String>? environment,
  }) {
    final variables = environment ?? Platform.environment;
    final (root, folder) = switch (operatingSystem ??
        Platform.operatingSystem) {
      'windows' => (variables['APPDATA'], r'\Albino'),
      'macos' => (variables['HOME'], '/Library/Application Support/Albino'),
      _ => (null, ''),
    };
    return root == null || root.isEmpty ? null : Directory('$root$folder');
  }

  /// 파일이 없거나 읽을 수 없으면 null을 반환해 기본값을 쓰게 한다.
  Future<Object?> read() async {
    try {
      return jsonDecode(await _file.readAsString());
    } on FileSystemException {
      return null;
    } on FormatException {
      return null;
    }
  }

  /// 요청한 순서대로 쓴다. 저장하지 못하면 [FileSystemException]을 던진다.
  Future<void> write(Object? value) => _enqueue(() async {
    await _file.parent.create(recursive: true);
    // 쓰는 도중 앱이 꺼져도 이전 파일이 남도록 다 쓴 뒤에 바꾼다.
    final temporary = File('${_file.path}.tmp');
    await temporary.writeAsString(jsonEncode(value), flush: true);
    await temporary.rename(_file.path);
  });

  Future<void> delete() => _enqueue(() async {
    if (await _file.exists()) {
      await _file.delete();
    }
  });

  Future<void> _enqueue(Future<void> Function() action) {
    final result = _lastWrite.then((_) => action());
    // 앞선 저장이 실패해도 다음 저장은 시도한다.
    _lastWrite = result.then((_) {}, onError: (_) {});
    return result;
  }
}
