import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pinus_mobile/features/auth/application/social_login_controller.dart';

import 'support/fake_pinus.dart';

void main() {
  void size(WidgetTester tester, Size value) {
    tester.view.physicalSize = value;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  OutlinedButton button(WidgetTester tester, String label) =>
      tester.widget(find.widgetWithText(OutlinedButton, label));

  testWidgets('unavailable providers are visible, disabled, and named', (
    tester,
  ) async {
    size(tester, const Size(412, 915));
    final api = FakePinus();
    await tester.pumpWidget(pinusApp(api, signedIn: false));
    await tester.pumpAndSettle();
    for (final name in ['Google', 'Apple']) {
      expect(button(tester, 'Continue with $name').onPressed, isNull);
      await tester.tap(find.text('Continue with $name'));
    }
    await tester.pumpAndSettle();
    expect(find.text('Life, together.'), findsOneWidget);
    expect(
      find.text('Google and Apple sign-in are unavailable in this build.'),
      findsOneWidget,
    );
    expect(api.requests, isEmpty);
    // Actions sit in the lower part of the screen.
    expect(
      tester.getTopLeft(find.text('Continue with Google')).dy,
      greaterThan(915 * 0.6),
    );
  });

  testWidgets('development form is absent unless the build permits it', (
    tester,
  ) async {
    size(tester, const Size(412, 915));
    await tester.pumpWidget(pinusApp(FakePinus(), signedIn: false));
    await tester.pumpAndSettle();
    expect(find.text('Dev sign-in'), findsNothing);
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('development sign-in reports a bad credential, then signs in', (
    tester,
  ) async {
    size(tester, const Size(412, 915));
    await tester.pumpWidget(
      pinusApp(FakePinus(), signedIn: false, developmentSignIn: true),
    );
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    await tester.tap(find.text('Dev sign-in'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'wrong');
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(find.text('Credentials or session expired.'), findsOneWidget);

    await tester.enterText(find.byType(TextField), FakePinus.devCredential);
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(find.text('Development sign-in'), findsNothing);
    expect(find.text('Shared Space'), findsOneWidget);
  });

  testWidgets('legal links say the documents are not published', (
    tester,
  ) async {
    size(tester, const Size(412, 915));
    await tester.pumpWidget(pinusApp(FakePinus(), signedIn: false));
    await tester.pumpAndSettle();
    for (final name in ['Terms of Service', 'Privacy Policy']) {
      await tester.tap(find.text(name));
      await tester.pumpAndSettle();
      expect(
        find.text('This document has not been published yet.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
    }
  });

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('sign-in is accessible in ${mode.name}', (tester) async {
      size(tester, const Size(412, 915));
      final semantics = tester.ensureSemantics();
      Future<void> check() async {
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));
      }

      await tester.pumpWidget(
        pinusApp(
          FakePinus(),
          mode: mode,
          signedIn: false,
          developmentSignIn: true,
          social: const SocialLoginState(
            checked: true,
            googleAvailable: true,
            appleAvailable: true,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await check();
      await tester.tap(find.text('Dev sign-in'));
      await tester.pumpAndSettle();
      await check();
      semantics.dispose();
    });
  }

  for (final (name, value, scale) in [
    ('small phone', const Size(320, 568), 1.0),
    ('small phone with large text', const Size(320, 568), 2.0),
    ('landscape', const Size(915, 412), 1.0),
    ('tablet', const Size(1024, 1366), 1.0),
  ]) {
    testWidgets('sign-in fits a $name', (tester) async {
      size(tester, value);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      await tester.pumpWidget(
        pinusApp(FakePinus(), signedIn: false, developmentSignIn: true),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text('Privacy Policy'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Privacy Policy'));
      await tester.pumpAndSettle();
      expect(find.text('Close'), findsOneWidget);
    });
  }
}
