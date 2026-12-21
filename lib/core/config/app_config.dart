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
  const AppConfig({required this.environment, required this.apiBaseUrl});

  factory AppConfig.fromEnvironment() {
    const environment = String.fromEnvironment(
      'APP_ENV',
      defaultValue: 'development',
    );
    const apiBaseUrl = String.fromEnvironment('API_BASE_URL');

    return AppConfig.fromValues(
      environment: environment,
      apiBaseUrl: apiBaseUrl,
    );
  }

  factory AppConfig.fromValues({
    required String environment,
    String apiBaseUrl = '',
  }) {
    final parsedUrl = _parseApiBaseUrl(apiBaseUrl);
    return AppConfig(
      environment: AppEnvironment.parse(environment),
      apiBaseUrl: parsedUrl,
    );
  }

  final AppEnvironment environment;
  final Uri? apiBaseUrl;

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
