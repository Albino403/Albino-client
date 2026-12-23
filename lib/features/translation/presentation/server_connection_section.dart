import 'package:albino_client/core/config/app_config.dart';
import 'package:albino_client/core/network/api_exception.dart';
import 'package:albino_client/core/platform/native_platform_exception.dart';
import 'package:albino_client/features/capture/presentation/error_message.dart';
import 'package:albino_client/features/translation/data/screen_translation_api.dart';
import 'package:albino_client/features/translation/data/server_token_store.dart';
import 'package:albino_client/features/translation/domain/server_health.dart';
import 'package:flutter/material.dart';

typedef CheckServer = Future<ServerHealth> Function();

/// 설정에서 번역 서버에 연결되는지 직접 확인한다.
class ServerConnectionSection extends StatefulWidget {
  const ServerConnectionSection({
    this.check = checkConfiguredServer,
    this.server,
    this.tokens,
    super.key,
  });

  final CheckServer check;

  /// 토큰을 보낼 서버. 생략하면 실행할 때 지정한 주소를 쓴다.
  final Uri? server;
  final ServerTokenStore? tokens;

  @override
  State<ServerConnectionSection> createState() =>
      _ServerConnectionSectionState();
}

class _ServerConnectionSectionState extends State<ServerConnectionSection> {
  late final _server = widget.server ?? AppConfig.fromEnvironment().apiBaseUrl;
  late final _tokens = widget.tokens ?? ServerTokenStore.shared;
  final _token = TextEditingController();
  bool _savingToken = false;
  String? _tokenError;
  bool _checking = false;
  String _message = '번역을 시작하기 전에 서버에 연결되는지 확인할 수 있어요.';

  Future<void> _check() async {
    setState(() {
      _checking = true;
      _message = '서버에 연결하고 있어요.';
    });
    String message;
    try {
      message = serverHealthMessage(await widget.check());
    } on ApiException catch (error) {
      message = errorMessageFor(error);
    }
    if (!mounted) return;
    setState(() {
      _checking = false;
      _message = message;
    });
  }

  @override
  void dispose() {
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

Future<ServerHealth> checkConfiguredServer() async {
  final baseUrl = AppConfig.fromEnvironment().apiBaseUrl;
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
