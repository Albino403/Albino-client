import 'package:albino_client/core/network/api_exception.dart';
import 'package:albino_client/core/platform/native_platform_exception.dart';
import 'package:albino_client/features/capture/presentation/error_message.dart';
import 'package:albino_client/features/translation/data/screen_translation_api.dart';
import 'package:albino_client/features/translation/data/server_address.dart';
import 'package:albino_client/features/translation/data/server_token_store.dart';
import 'package:albino_client/features/translation/domain/server_health.dart';
import 'package:flutter/material.dart';

typedef CheckServer = Future<ServerHealth> Function();

/// 설정에서 번역 서버 주소를 바꾸고, 연결되는지 직접 확인한다.
class ServerConnectionSection extends StatefulWidget {
  const ServerConnectionSection({
    this.check,
    this.address,
    this.server,
    this.tokens,
    super.key,
  });

  /// 생략하면 [address]의 지금 주소로 확인한다.
  final CheckServer? check;

  /// 바꿀 서버 주소. 생략하면 [ServerAddress.shared]를 쓴다.
  final ServerAddress? address;

  /// 토큰을 보낼 서버. 생략하면 [address]의 지금 주소를 쓴다.
  final Uri? server;
  final ServerTokenStore? tokens;

  @override
  State<ServerConnectionSection> createState() =>
      _ServerConnectionSectionState();
}

class _ServerConnectionSectionState extends State<ServerConnectionSection> {
  late final _address = widget.address ?? ServerAddress.shared;
  late final _tokens = widget.tokens ?? ServerTokenStore.shared;
  late final _addressText = TextEditingController(
    text: _address.current?.toString() ?? '',
  );
  String? _addressError;
  final _token = TextEditingController();
  bool _savingToken = false;
  String? _tokenError;
  bool _checking = false;

  /// 마지막으로 시작한 확인. 주소를 바꾸기 전에 시작한 확인의 결과는 버린다.
  int _lastCheck = 0;
  String _message = '번역을 시작하기 전에 서버에 연결되는지 확인할 수 있어요.';

  Uri? get _server => widget.server ?? _address.current;

  Future<void> _saveAddress() async {
    final address = ServerAddress.parse(_addressText.text);
    if (address == null) {
      setState(() => _addressError = '주소 형식이 맞지 않아요. 예: 192.168.1.2:8000');
      return;
    }
    setState(() {
      _addressError = null;
      _addressText.text = address.toString();
    });
    await _address.save(address);
    // 새 주소에 저장해 둔 토큰이 있으면 바로 쓴다.
    await _tokens.load(address);
    if (!mounted) return;
    await _check();
  }

  Future<void> _check() async {
    final id = ++_lastCheck;
    setState(() {
      _checking = true;
      _message = '서버에 연결하고 있어요.';
    });
    String message;
    try {
      final check = widget.check ?? () => checkServer(_address.current);
      message = serverHealthMessage(await check());
    } on ApiException catch (error) {
      message = errorMessageFor(error);
    }
    if (!mounted || id != _lastCheck) return;
    setState(() {
      _checking = false;
      _message = message;
    });
  }

  @override
  void dispose() {
    _addressText.dispose();
    _token.dispose();
    super.dispose();
  }

  Future<void> _saveToken(Uri server) async {
    final token = _token.text.trim();
    if (!ServerTokenStore.isValid(token)) {
      setState(() => _tokenError = '토큰은 공백 없는 영문, 숫자, 기호로 입력해 주세요.');
      return;
    }
    await _changeToken(() => _tokens.save(server, token));
  }

  Future<void> _changeToken(Future<void> Function() change) async {
    setState(() {
      _savingToken = true;
      _tokenError = null;
    });
    String? error;
    try {
      await change();
    } on NativePlatformException {
      error = '토큰을 바꾸지 못했어요. 다시 시도해 주세요.';
    }
    if (!mounted) return;
    setState(() {
      _savingToken = false;
      _tokenError = error;
      if (error == null) _token.clear();
    });
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Text('번역 서버', style: TextStyle(fontSize: 16)),
      const SizedBox(height: 8),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: TextField(
              key: const ValueKey('server-address'),
              controller: _addressText,
              autocorrect: false,
              enableSuggestions: false,
              style: const TextStyle(fontSize: 13),
              decoration: InputDecoration(
                labelText: '서버 주소',
                hintText: '예: 192.168.1.2:8000',
                errorText: _addressError,
                errorMaxLines: 2,
              ),
              onSubmitted: (_) => _saveAddress(),
            ),
          ),
          const SizedBox(width: 12),
          OutlinedButton(
            key: const ValueKey('server-address-save'),
            onPressed: _saveAddress,
            child: const Text('주소 저장'),
          ),
        ],
      ),
      const SizedBox(height: 6),
      const Text(
        '서버 IP 가 바뀌면 여기서 바꿔요. 앱을 다시 켜지 않아도 다음 요청부터 새 주소로 보내요.',
        style: TextStyle(fontSize: 12),
      ),
      const SizedBox(height: 12),
      Row(
        children: [
          Expanded(
            child: Semantics(
              liveRegion: true,
              child: Text(_message, style: const TextStyle(fontSize: 13)),
            ),
          ),
          const SizedBox(width: 12),
          OutlinedButton(
            onPressed: _checking ? null : _check,
            child: Text(_checking ? '확인 중' : '연결 확인'),
          ),
        ],
      ),
      if (_server case final server?) ..._tokenFields(server),
    ],
  );

  List<Widget> _tokenFields(Uri server) {
    final saved = _tokens.tokenFor(server) != null;
    return [
      const SizedBox(height: 12),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: TextField(
              key: const ValueKey('server-token'),
              controller: _token,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              style: const TextStyle(fontSize: 13),
              decoration: InputDecoration(
                labelText: '서버 접속 토큰',
                errorText: _tokenError,
                errorMaxLines: 2,
              ),
              onSubmitted: _savingToken ? null : (_) => _saveToken(server),
            ),
          ),
          const SizedBox(width: 12),
          OutlinedButton(
            key: const ValueKey('server-token-save'),
            onPressed: _savingToken ? null : () => _saveToken(server),
            child: const Text('토큰 저장'),
          ),
        ],
      ),
      const SizedBox(height: 6),
      Row(
        children: [
          Expanded(
            child: Text(
              saved
                  ? '저장한 토큰이 있어요. 새로 저장하면 바뀌어요.'
                  : '접속 토큰을 쓰는 서버에만 필요해요. 이 PC의 자격 증명 관리자에 저장해요.',
              style: const TextStyle(fontSize: 12),
            ),
          ),
          if (saved)
            TextButton(
              key: const ValueKey('server-token-delete'),
              onPressed: _savingToken
                  ? null
                  : () => _changeToken(() => _tokens.delete(server)),
              child: const Text('토큰 삭제'),
            ),
        ],
      ),
    ];
  }
}

String serverHealthMessage(ServerHealth health) => switch (health) {
  ServerHealth(ocrReady: false) =>
    '서버에 연결됐지만 글자 인식이 준비되지 않았어요. 잠시 후 다시 확인해 주세요.',
  ServerHealth(translatorReady: false) =>
    '서버에 연결됐지만 번역기를 쓸 수 없어요. 서버의 번역 API 키를 확인해 주세요.',
  ServerHealth(usesExampleData: true) =>
    '서버에 연결됐어요. 테스트용 서버라 실제 번역 대신 예시가 나와요.',
  _ => '서버에 연결됐어요. 번역할 준비가 됐어요.',
};

/// 앱이 지금 쓰는 서버 주소로 확인한다.
Future<ServerHealth> checkConfiguredServer() =>
    checkServer(ServerAddress.shared.current);

Future<ServerHealth> checkServer(Uri? baseUrl) async {
  if (baseUrl == null) {
    throw const ApiException(
      code: ApiErrorCode.notConfigured,
      message: 'API_BASE_URL is not configured.',
    );
  }
  final api = ScreenTranslationApi(
    baseUrl: baseUrl,
    readToken: () => ServerTokenStore.shared.tokenFor(baseUrl),
  );
  try {
    final health = await api.checkHealth();
    await api.checkToken();
    return health;
  } finally {
    api.close();
  }
}
