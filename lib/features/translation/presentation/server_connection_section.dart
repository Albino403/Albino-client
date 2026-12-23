import 'package:albino_client/core/config/app_config.dart';
import 'package:albino_client/core/network/api_exception.dart';
import 'package:albino_client/features/capture/presentation/error_message.dart';
import 'package:albino_client/features/translation/data/screen_translation_api.dart';
import 'package:albino_client/features/translation/domain/server_health.dart';
import 'package:flutter/material.dart';

typedef CheckServer = Future<ServerHealth> Function();

/// 설정에서 번역 서버에 연결되는지 직접 확인한다.
class ServerConnectionSection extends StatefulWidget {
  const ServerConnectionSection({
    this.check = checkConfiguredServer,
    super.key,
  });

  final CheckServer check;

  @override
  State<ServerConnectionSection> createState() =>
      _ServerConnectionSectionState();
}

class _ServerConnectionSectionState extends State<ServerConnectionSection> {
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
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Text(
        '번역 서버',
        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
      ),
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
    ],
  );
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
  final api = ScreenTranslationApi(baseUrl: baseUrl);
  try {
    return await api.checkHealth();
  } finally {
    api.close();
  }
}
