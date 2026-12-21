import 'package:albino_client/app/app.dart';
import 'package:albino_client/core/config/app_config.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('shows the initial Albino screen', (tester) async {
    await tester.pumpWidget(
      const AlbinoApp(
        config: AppConfig(
          environment: AppEnvironment.development,
          apiBaseUrl: null,
        ),
      ),
    );

    expect(find.text('Albino'), findsOneWidget);
    expect(find.text('Windows desktop project is ready.'), findsOneWidget);
  });
}
