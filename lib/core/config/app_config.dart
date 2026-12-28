import 'dart:io';

import 'package:albino_client/core/errors/app_configuration_exception.dart';

enum AppEnvironment {
  development,
  production;

  static AppEnvironment parse(String value) {
    return switch (value) {
      'development' => AppEnvironment.development,
      'production' => AppEnvironment.production,
      _ => throw AppConfigurationException(
        code: 'invalid_environment',
        message: 'APP_ENV must be development or production.',
        details: value,
      ),
    };
  }
}

final class AppConfig {
  const AppConfig({
    required this.environment,
    required this.apiBaseUrl,
    this.apiBaseUrlFromLaunch = false,
  });

  factory AppConfig.fromEnvironment() {
    const environment = String.fromEnvironment(
      'APP_ENV',
      defaultValue: 'development',
    );
    const apiBaseUrl = String.fromEnvironment('API_BASE_URL');

    return AppConfig.fromValues(
      environment: environment,
      apiBaseUrl: apiBaseUrl.isEmpty ? _serverFromFile() : apiBaseUrl,
      apiBaseUrlFromLaunch: apiBaseUrl.isNotEmpty,
    );
  }

  factory AppConfig.fromValues({
    required String environment,
    String apiBaseUrl = '',
    bool apiBaseUrlFromLaunch = false,
  }) {
    final parsedUrl = _parseApiBaseUrl(apiBaseUrl);
    return AppConfig(
      environment: AppEnvironment.parse(environment),
      apiBaseUrl: parsedUrl,
      apiBaseUrlFromLaunch: apiBaseUrlFromLaunch && parsedUrl != null,
    );
  }

  final AppEnvironment environment;
  final Uri? apiBaseUrl;

  /// [apiBaseUrl]을 실행할 때 `API_BASE_URL`로 줬는지. 아니면 `server.txt`의
  /// 주소다. 실행할 때 준 주소는 앱에서 저장한 주소보다 먼저 쓴다.
  final bool apiBaseUrlFromLaunch;

  /// 배포한 앱은 다시 빌드하지 않고 실행 파일 옆의 `server.txt`로 주소를 바꾼다.
  static String _serverFromFile() {
    final folder = File(Platform.resolvedExecutable).parent.path;
    try {
      return serverAddressIn(
        File('$folder${Platform.pathSeparator}server.txt').readAsStringSync(),
      );
    } on FileSystemException {
      return '';
    }
  }

  static final _host = RegExp(r'^[A-Za-z0-9.:-]+$');

  /// `server.txt`의 첫 주소. `#`으로 시작하는 줄은 설명이며 `http://`는 생략할 수
  /// 있다. 주소가 잘못돼도 앱이 켜져서 안내할 수 있도록 빈 문자열을 반환한다.
  static String serverAddressIn(String text) {
    final line = text
        .replaceFirst('\uFEFF', '')
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty && !line.startsWith('#'))
        .firstOrNull;
    if (line == null) return '';
    final address = line.contains('://') ? line : 'http://$line';
    try {
      final uri = _parseApiBaseUrl(address);
      return uri != null && _host.hasMatch(uri.host) ? address : '';
    } on AppConfigurationException {
      return '';
    }
  }

  static Uri? _parseApiBaseUrl(String value) {
    if (value.isEmpty) {
      return null;
    }

    final uri = Uri.tryParse(value);
    if (uri == null ||
        !uri.hasScheme ||
        !uri.hasAuthority ||
        (uri.scheme != 'http' && uri.scheme != 'https')) {
      throw AppConfigurationException(
        code: 'invalid_api_base_url',
        message: 'API_BASE_URL must be an absolute HTTP or HTTPS URL.',
        details: value,
      );
    }

    return uri;
  }
}
