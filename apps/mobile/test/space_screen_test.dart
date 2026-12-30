import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pinus_mobile/app/app.dart';
import 'package:pinus_mobile/app/pinus_logo.dart';
import 'package:pinus_mobile/core/auth/auth_controller.dart';
import 'package:pinus_mobile/core/auth/secure_token_storage.dart';
import 'package:pinus_mobile/core/config/app_config.dart';

void main() {
  testWidgets('default build shows Pinus with development sign-in disabled', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appConfigProvider.overrideWithValue(
            AppConfig(apiBaseUrl: Uri.parse('http://127.0.0.1:8000')),
          ),
          secureTokenStorageProvider.overrideWithValue(
            InMemorySecureTokenStorage(),
          ),
        ],
        child: const PinusApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(PinusWordmark), findsOneWidget);
    await tester.tap(find.text('Continue with Google'));
    await tester.pumpAndSettle();
    expect(
      find.text('Google sign-in is unavailable in this build.'),
      findsOneWidget,
    );
    await tester.longPress(find.bySemanticsLabel('Pinus logo'));
    await tester.pumpAndSettle();
    expect(find.text('Development sign-in'), findsNothing);
  });
}
