import 'dart:io';

import 'package:albino_client/core/config/app_config.dart';
import 'package:albino_client/core/storage/json_file.dart';
import 'package:flutter/foundation.dart';

/// 번역 서버 주소. 설정 화면에서 바꾸면 앱을 다시 켜지 않아도 다음 요청부터 쓴다.
///
/// 시작할 때는 실행할 때 준 `API_BASE_URL` > 앱에서 저장한 주소 > `server.txt`
/// 순서로 정한다. 시연 서버의 IP 는 와이파이에 다시 붙을 때마다 바뀔 수 있다.
final class ServerAddress extends ChangeNotifier {
  ServerAddress({Uri? initial}) : _current = initial;

  /// 화면 번역, 음성 자막, 연결 확인이 함께 쓴다.
  static final shared = ServerAddress();

  JsonFile? _file;
  Uri? _current;
  Uri? _saved;

  /// 지금 요청을 보낼 주소. 정해진 주소가 없으면 null이다.
  Uri? get current => _current;

  /// 앱에서 저장한 주소. 없으면 null이다.
  Uri? get saved => _saved;

  /// 저장한 주소를 읽어 시작 주소를 정한다.
  ///
  /// [launch]는 실행할 때 준 주소, [fallback]은 `server.txt`의 주소다.
  Future<void> load({Directory? directory, Uri? launch, Uri? fallback}) async {
    _file = directory == null
        ? null
        : JsonFile(
            File('${directory.path}${Platform.pathSeparator}server.json'),
          );
    final json = await _file?.read();
    final text = json is Map ? json['address'] : null;
    _saved = text is String ? parse(text) : null;
    _current = launch ?? _saved ?? fallback;
    notifyListeners();
  }

  /// [address]를 지금부터 쓰고 다음 실행에도 쓰도록 저장한다.
  ///
  /// 저장 파일을 쓰지 못해도 이번 실행에는 새 주소를 쓴다.
  Future<void> save(Uri address) async {
    _current = address;
    _saved = address;
    notifyListeners();
    try {
      await _file?.write({'address': address.toString()});
    } on FileSystemException {
      // 다음 실행에서 다시 입력하면 된다.
    }
  }

  /// 사용자가 입력한 주소. `http://`는 생략할 수 있고, 잘못된 주소면 null이다.
  static Uri? parse(String text) {
    final address = AppConfig.serverAddressIn(text);
    return address.isEmpty ? null : Uri.parse(address);
  }
}
