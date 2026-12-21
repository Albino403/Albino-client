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
