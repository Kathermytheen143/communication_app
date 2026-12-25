import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:private_connect/app/app.dart';
import 'package:private_connect/core/config/app_config.dart';

void main() {
  testWidgets('PrivateConnectApp renders splash screen', (WidgetTester tester) async {
    const testConfig = AppConfig(
      apiBaseUrl: 'http://localhost:8000',
      isDarkMode: true,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appConfigProvider.overrideWith((ref) => AppConfigNotifier(testConfig)),
        ],
        child: const PrivateConnectApp(),
      ),
    );

    expect(find.text('Private Connect'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
  });
}
