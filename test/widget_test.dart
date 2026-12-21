import 'package:albino_client/app/albino_app.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('shows the initial Albino screen', (tester) async {
    await tester.pumpWidget(const AlbinoApp());

    expect(find.text('Albino'), findsOneWidget);
    expect(find.text('Windows desktop project is ready.'), findsOneWidget);
  });
}
