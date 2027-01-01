import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pinus_mobile/core/auth/auth_controller.dart';
import 'package:pinus_mobile/core/auth/secure_token_storage.dart';
import 'package:pinus_mobile/features/auth/application/social_login_controller.dart';
import 'package:pinus_mobile/features/auth/data/social_auth_api.dart';
import 'package:pinus_mobile/features/auth/domain/social_login.dart';
import 'package:pinus_mobile/features/auth/welcome_screen.dart';

import 'support/fake_pinus.dart';

class NoopSocialAuthApi extends SocialAuthApi {
  NoopSocialAuthApi() : super(Dio());
}

void main() {
  Widget screen(SocialLoginState state) => ProviderScope(
    overrides: [
      socialLoginControllerProvider.overrideWith(
        () => FixedSocialLoginController(state),
      ),
      socialAuthApiProvider.overrideWithValue(NoopSocialAuthApi()),
      secureTokenStorageProvider.overrideWithValue(
        InMemorySecureTokenStorage(),
      ),
    ],
    child: const MaterialApp(home: WelcomeScreen()),
  );

  testWidgets('Google and Apple are offered', (tester) async {
    await tester.pumpWidget(
      screen(
        const SocialLoginState(
          checked: true,
          googleAvailable: true,
          appleAvailable: true,
        ),
      ),
    );

    expect(find.text('Continue with Google'), findsOneWidget);
    expect(find.text('Continue with Apple'), findsOneWidget);
    expect(find.textContaining('unavailable'), findsNothing);
  });

  testWidgets('active provider loads and disables every action', (
    tester,
  ) async {
    await tester.pumpWidget(
      screen(
        const SocialLoginState(
          googleAvailable: true,
          appleAvailable: true,
          loadingProvider: SocialLoginProvider.apple,
        ),
      ),
    );

    final buttons = tester.widgetList<FilledButton>(find.byType(FilledButton));
    expect(buttons.map((button) => button.onPressed), [null, null]);
    expect(
      find.descendant(
        of: find.widgetWithText(FilledButton, 'Continue with Apple'),
        matching: find.byType(CircularProgressIndicator),
      ),
      findsOneWidget,
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('shows sanitized recoverable error', (tester) async {
    await tester.pumpWidget(
      screen(
        const SocialLoginState(
          googleAvailable: true,
          errorMessage: 'Sign-in could not be completed',
        ),
      ),
    );

    expect(find.text('Sign-in could not be completed'), findsOneWidget);
  });
}
