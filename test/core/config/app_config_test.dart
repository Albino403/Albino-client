import 'package:albino_client/core/config/app_config.dart';
import 'package:albino_client/core/errors/app_configuration_exception.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AppConfig', () {
    test('uses development without an API URL', () {
      final config = AppConfig.fromValues(environment: 'development');

      expect(config.environment, AppEnvironment.development);
      expect(config.apiBaseUrl, isNull);
    });

    test('parses an absolute HTTPS API URL', () {
      final config = AppConfig.fromValues(
        environment: 'production',
        apiBaseUrl: 'https://api.example.test',
      );

      expect(config.environment, AppEnvironment.production);
      expect(config.apiBaseUrl, Uri.https('api.example.test'));
    });

    test('remembers whether the address was given at launch', () {
      final launched = AppConfig.fromValues(
        environment: 'development',
        apiBaseUrl: 'http://10.0.0.1:8000',
        apiBaseUrlFromLaunch: true,
      );
      expect(launched.apiBaseUrlFromLaunch, isTrue);
      expect(
        AppConfig.fromValues(
          environment: 'development',
          apiBaseUrlFromLaunch: true,
        ).apiBaseUrlFromLaunch,
        isFalse,
      );
    });

    test('reads the first address of server.txt', () {
      for (final (text, address) in [
        ('192.168.0.10:8000', 'http://192.168.0.10:8000'),
        (
          '\uFEFF# 설명\r\n\r\n http://10.0.0.2:8000 \r\n',
          'http://10.0.0.2:8000',
        ),
        ('https://api.example.test', 'https://api.example.test'),
        ('localhost:8000', 'http://localhost:8000'),
        ('# 설명만 있음', ''),
        ('', ''),
        ('ftp://10.0.0.2', ''),
        ('http://주소 를 적으세요', ''),
        ('10.0.0.2:포트', ''),
      ]) {
        expect(AppConfig.serverAddressIn(text), address, reason: text);
      }
    });

    test('rejects an unknown environment', () {
      expect(
        () => AppConfig.fromValues(environment: 'staging'),
        throwsA(
          isA<AppConfigurationException>().having(
            (error) => error.code,
            'code',
            'invalid_environment',
          ),
        ),
      );
    });

    test('rejects a relative API URL', () {
      expect(
        () => AppConfig.fromValues(
          environment: 'development',
          apiBaseUrl: '/api',
        ),
        throwsA(
          isA<AppConfigurationException>().having(
            (error) => error.code,
            'code',
            'invalid_api_base_url',
          ),
        ),
      );
    });
  });
}
