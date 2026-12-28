import 'package:albino_client/core/platform/native_channel.dart';
import 'package:albino_client/core/platform/native_platform_exception.dart';

/// 서버 접속 토큰을 운영체제의 보관소(Windows 자격 증명 관리자, macOS 키체인)에
/// 보관한다.
///
/// 토큰은 서버 주소마다 따로 저장해 다른 서버로 보내지 않는다. 설정 파일, 로그,
/// 오류 메시지에는 남기지 않는다.
final class ServerTokenStore {
  ServerTokenStore({NativeChannel? channel})
    : _channel = channel ?? NativeChannel();

  /// 설정 화면에서 저장한 토큰을 실행 중인 요청이 바로 쓰도록 함께 사용한다.
  static final shared = ServerTokenStore();

  static const maxLength = 512;

  /// HTTP 헤더에 그대로 넣을 수 있는 값만 받는다.
  static bool isValid(String token) =>
      token.length <= maxLength && RegExp(r'^[\x21-\x7E]+$').hasMatch(token);

  final NativeChannel _channel;
  final Map<String, String> _tokens = {};

  /// [server]에 보낼 토큰. 저장한 토큰이 없으면 null이다.
  String? tokenFor(Uri server) => _tokens[server.origin];

  /// 저장한 토큰을 읽는다. 읽지 못하면 토큰 없이 실행한다.
  Future<void> load(Uri server) async {
    try {
      final token = await _channel.invoke<Object?>('serverToken.read', {
        'server': server.origin,
      });
      if (token is String && isValid(token)) _tokens[server.origin] = token;
    } on NativePlatformException {
      // 서버가 토큰을 요구하면 401 안내에서 다시 입력할 수 있다.
    }
  }

  Future<void> save(Uri server, String token) async {
    await _channel.invoke<void>('serverToken.write', {
      'server': server.origin,
      'token': token,
    });
    _tokens[server.origin] = token;
  }

  Future<void> delete(Uri server) async {
    await _channel.invoke<void>('serverToken.delete', {
      'server': server.origin,
    });
    _tokens.remove(server.origin);
  }
}
