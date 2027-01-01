import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pinus_mobile/app/pinus_logo.dart';
import 'package:pinus_mobile/app/router.dart';
import 'package:pinus_mobile/app/shell_navigation.dart';
import 'package:pinus_mobile/features/auth/application/social_login_controller.dart';
import 'package:pinus_mobile/features/auth/domain/code_request.dart';

import 'support/fake_pinus.dart';

const _google = SocialLoginState(checked: true, googleAvailable: true);
const _email = 'an@example.com';

void _size(WidgetTester tester, [Size value = const Size(412, 915)]) {
  tester.view.physicalSize = value;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Finder _field(String label) => find.widgetWithText(TextField, label);

extension on WidgetTester {
  Future<void> open(Widget app) async {
    await pumpWidget(const SizedBox());
    await pumpWidget(app);
    await pumpAndSettle();
  }

  Future<void> hit(Finder finder) async {
    await ensureVisible(finder);
    await pumpAndSettle();
    await tap(finder);
    await pumpAndSettle();
  }

  Future<void> register({String password = FakePinus.password}) async {
    await hit(find.text('Create an account'));
    await enterText(_field('Email'), _email);
    await next();
    await enterText(_field('Password'), password);
    await next();
    await enterText(_field('First name'), ' An ');
    await enterText(_field('Last name (optional)'), 'Le ');
    await next();
  }

  Future<void> next() async {
    await pump();
    await hit(find.text('Continue'));
  }

  Future<void> openSignIn() =>
      hit(find.textContaining('Already have', findRichText: true));

  Future<void> signIn(String password) async {
    await enterText(_field('Email'), _email);
    await enterText(_field('Password'), password);
    await pump();
    await hit(find.widgetWithText(FilledButton, 'Sign in'));
  }

  Future<void> expectAccessible() async {
    await expectLater(this, meetsGuideline(androidTapTargetGuideline));
    await expectLater(this, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(this, meetsGuideline(textContrastGuideline));
  }
}

void main() {
  testWidgets('welcome shows the approved copy and nothing else', (
    tester,
  ) async {
    _size(tester);
    await tester.open(pinusApp(FakePinus(), signedIn: false, social: _google));
    for (final text in [
      'Life, together.',
      'Your little world for two.',
      'Continue with Google',
      'Continue with Apple',
      'Create an account',
      'Already have an account? Sign in',
    ]) {
      expect(find.text(text, findRichText: true), findsOneWidget);
    }
    expect(find.byType(PinusWordmark), findsOneWidget);
    expect(find.textContaining('unavailable'), findsNothing);
    expect(find.byType(ShellNavigation), findsNothing);
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('unconfigured providers say so and send nothing', (tester) async {
    _size(tester);
    final api = FakePinus();
    await tester.open(pinusApp(api, signedIn: false));
    for (final name in ['Google', 'Apple']) {
      await tester.hit(find.text('Continue with $name'));
      expect(
        find.text('$name sign-in is unavailable in this build.'),
        findsOneWidget,
      );
    }
    expect(api.requests, isEmpty);
  });

  testWidgets('registration validates, verifies, and opens pairing', (
    tester,
  ) async {
    _size(tester);
    final api = FakePinus(hasSpace: false);
    await tester.open(pinusApp(api, signedIn: false));
    await tester.hit(find.text('Create an account'));
    bool ready() =>
        tester.widget<FilledButton>(find.byType(FilledButton)).enabled;

    // Each step waits for a usable answer. The done key says what is missing.
    expect(find.text("What's your email?"), findsOneWidget);
    await tester.enterText(_field('Email'), 'an');
    await tester.pump();
    expect(ready(), isFalse);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(find.textContaining('name@example.com'), findsOneWidget);
    await tester.enterText(_field('Email'), _email);
    await tester.next();

    expect(find.text('Choose a password'), findsOneWidget);
    await tester.enterText(_field('Password'), 'too short');
    await tester.pump();
    expect(ready(), isFalse);

    // Back returns to the previous answer instead of leaving.
    await tester.hit(find.byType(BackButton));
    expect(find.text(_email), findsOneWidget);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    await tester.enterText(_field('Password'), FakePinus.password);
    await tester.next();

    expect(find.text("What's your name?"), findsOneWidget);
    expect(ready(), isFalse);
    await tester.enterText(_field('First name'), ' An ');
    await tester.enterText(_field('Last name (optional)'), 'Le ');
    expect(api.requests, isEmpty);
    await tester.next();
    expect(api.sent.single, {
      'displayName': 'An Le',
      'email': _email,
      'password': FakePinus.password,
    });
    expect(find.text('Check your email'), findsOneWidget);
    expect(find.textContaining(_email), findsOneWidget);

    await tester.enterText(_field('Code'), 'WRONG234');
    await tester.next();
    expect(find.text('That code is wrong or has expired.'), findsOneWidget);

    await tester.enterText(_field('Code'), 'ABCD 2345');
    await tester.next();
    expect(find.text('Pair with someone'), findsOneWidget);
    // Signing in must not celebrate a pairing or create a Space.
    expect(find.text('Your Space is ready'), findsNothing);
    expect(api.requests, isNot(contains('POST /spaces')));
  });

  testWidgets('verification survives a restart and can be abandoned', (
    tester,
  ) async {
    _size(tester);
    await tester.open(pinusApp(FakePinus(), signedIn: false));
    await tester.register();
    expect(find.text('Check your email'), findsOneWidget);

    await tester.open(pinusApp(FakePinus(), signedIn: false));
    expect(find.text('Check your email'), findsOneWidget);
    await tester.hit(find.byType(BackButton));
    await tester.hit(find.text('Cancel'));
    expect(find.text('Check your email'), findsOneWidget);
    await tester.hit(find.byType(BackButton));
    await tester.hit(find.text('Stop'));
    expect(find.text('Life, together.'), findsOneWidget);

    await tester.open(pinusApp(FakePinus(), signedIn: false));
    expect(find.text('Life, together.'), findsOneWidget);
  });

  testWidgets('a new code can be requested after the wait', (tester) async {
    _size(tester);
    final api = FakePinus()..resendAfter = 60;
    await tester.open(pinusApp(api, signedIn: false));
    await tester.register();
    expect(find.textContaining('Send a new code in'), findsOneWidget);
    await tester.hit(find.textContaining('Send a new code in'));
    expect(api.sent, hasLength(1));

    api.resendAfter = 0;
    await tester.open(pinusApp(api, signedIn: false));
    await tester.hit(find.byType(BackButton));
    await tester.hit(find.text('Stop'));
    await tester.register();
    await tester.hit(find.text('Send a new code'));
    expect(api.sent.last, {'requestToken': 'request', 'purpose': 'verify'});
  });

  testWidgets('sign-in reports a wrong password, then opens Home', (
    tester,
  ) async {
    _size(tester);
    await tester.open(pinusApp(FakePinus(), signedIn: false));
    await tester.openSignIn();
    await tester.signIn('not the password');
    expect(find.text('The email or password is incorrect.'), findsOneWidget);
    await tester.signIn(FakePinus.password);
    expect(find.text('Shared Space'), findsOneWidget);
    expect(find.byType(ShellNavigation), findsOneWidget);
  });

  for (final (status, code, message) in [
    (429, 'sign_in_rate_limited', 'Too many attempts'),
    (503, '', 'Pinus had a problem'),
    (404, 'http_error', 'unavailable right now'),
  ]) {
    testWidgets('sign-in explains a $status response', (tester) async {
      _size(tester);
      final api = FakePinus()..authFailure = (status, code);
      await tester.open(pinusApp(api, signedIn: false));
      await tester.openSignIn();
      await tester.signIn(FakePinus.password);
      expect(find.textContaining(message), findsOneWidget);
      // The form is ready for another attempt.
      api.authFailure = null;
      await tester.hit(find.widgetWithText(FilledButton, 'Sign in'));
      expect(find.text('Shared Space'), findsOneWidget);
    });
  }

  testWidgets('a form submits once while a request is running', (tester) async {
    _size(tester);
    final api = FakePinus()..hold = Completer();
    await tester.open(pinusApp(api, signedIn: false));
    await tester.openSignIn();
    await tester.enterText(_field('Email'), _email);
    await tester.enterText(_field('Password'), FakePinus.password);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(find.bySemanticsLabel('Please wait'), findsOneWidget);
    await tester.tap(find.byType(FilledButton));
    await tester.pump();
    api.hold!.complete();
    await tester.pumpAndSettle();
    expect(api.requests.where((path) => path == 'POST /auth/login'), [
      'POST /auth/login',
    ]);
    expect(find.text('Shared Space'), findsOneWidget);
  });

  testWidgets('each registration step focuses its field', (tester) async {
    _size(tester);
    await tester.open(pinusApp(FakePinus(), signedIn: false));
    await tester.hit(find.text('Create an account'));
    await tester.enterText(_field('Email'), _email);
    await tester.next();
    bool focused() => tester
        .widget<EditableText>(find.byType(EditableText).first)
        .focusNode
        .hasFocus;
    expect(focused(), isTrue);
    await tester.enterText(_field('Password'), FakePinus.password);
    await tester.next();
    expect(focused(), isTrue);
  });

  testWidgets('password visibility can be toggled', (tester) async {
    _size(tester);
    await tester.open(pinusApp(FakePinus(), signedIn: false));
    await tester.openSignIn();
    bool hidden() => tester.widget<TextField>(_field('Password')).obscureText;
    expect(hidden(), isTrue);
    await tester.hit(find.byTooltip('Show password'));
    expect(hidden(), isFalse);
    await tester.hit(find.byTooltip('Hide password'));
    expect(hidden(), isTrue);
  });

  testWidgets('a password reset returns to sign-in', (tester) async {
    _size(tester);
    final api = FakePinus();
    await tester.open(pinusApp(api, signedIn: false));
    await tester.openSignIn();
    await tester.hit(find.text('Forgot password?'));
    await tester.enterText(_field('Email'), _email);
    await tester.pump();
    await tester.hit(find.text('Send code'));
    expect(find.text('Choose a new password'), findsOneWidget);
    await tester.enterText(_field('Code'), FakePinus.code);
    await tester.enterText(_field('New password'), 'a brand new password');
    await tester.pump();
    await tester.hit(find.text('Change password'));
    expect(api.sent.last, {
      'requestToken': 'request',
      'code': FakePinus.code,
      'password': 'a brand new password',
    });
    expect(find.textContaining('Password changed.'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Sign in'), findsOneWidget);

    await tester.open(pinusApp(FakePinus(), signedIn: false));
    expect(find.text('Life, together.'), findsOneWidget);
  });

  for (final (name, value, scale) in [
    ('phone', const Size(412, 915), 1.0),
    ('small phone with large text', const Size(320, 568), 2.0),
  ]) {
    testWidgets('pairing is accessible on a $name', (tester) async {
      _size(tester, value);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (_) async => null,
      );
      final semantics = tester.ensureSemantics();
      await tester.open(pinusApp(FakePinus(hasSpace: false)));
      await tester.expectAccessible();
      await tester.hit(find.text('Copy invite code'));
      await tester.expectAccessible();
      await tester.hit(find.text('I have a code'));
      await tester.expectAccessible();
      await tester.hit(find.byType(BackButton));
      await tester.hit(find.byTooltip('Settings'));
      expect(find.text('An Le'), findsOneWidget);
      await tester.expectAccessible();
      await tester.hit(find.text('Dark'));
      await tester.expectAccessible();
      expect(tester.takeException(), isNull);
      semantics.dispose();
    });
  }

  testWidgets('development sign-in needs a permitting build', (tester) async {
    _size(tester);
    final logo = find.bySemanticsLabel('Pinus logo');
    await tester.open(pinusApp(FakePinus(), signedIn: false));
    await tester.longPress(logo);
    await tester.pumpAndSettle();
    expect(find.text('Development sign-in'), findsNothing);

    await tester.open(
      pinusApp(FakePinus(), signedIn: false, developmentSignIn: true),
    );
    await tester.longPress(logo);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'wrong');
    await tester.hit(find.text('Sign in'));
    expect(find.text('Credentials or session expired.'), findsOneWidget);
    await tester.enterText(find.byType(TextField), FakePinus.devCredential);
    await tester.hit(find.text('Sign in'));
    expect(find.text('Shared Space'), findsOneWidget);
  });

  test('routes match the session', () {
    CodeRequest pending(CodePurpose purpose) => CodeRequest(
      purpose: purpose,
      email: _email,
      token: 'request',
      resendAt: DateTime(2026),
    );
    final verify = pending(CodePurpose.verify);
    final reset = pending(CodePurpose.reset);
    for (final (location, signedIn, request, expected) in [
      ('/', false, null, null),
      ('/', false, verify, '/verify'),
      ('/', false, reset, '/reset-password'),
      ('/', true, verify, null),
      ('/settings', false, null, '/'),
      ('/settings', true, null, null),
      ('/verify', false, null, '/'),
      ('/verify', false, reset, '/'),
      ('/verify', false, verify, null),
      ('/verify', true, verify, '/'),
      ('/reset-password', false, reset, null),
      ('/sign-in', false, reset, null),
      ('/sign-in', true, null, '/'),
      ('/register', true, null, '/'),
    ]) {
      expect(
        guard(location, signedIn: signedIn, request: request),
        expected,
        reason: '$location signedIn=$signedIn ${request?.purpose}',
      );
    }
  });

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('authentication is accessible in ${mode.name}', (tester) async {
      _size(tester);
      final semantics = tester.ensureSemantics();
      Widget app() =>
          pinusApp(FakePinus(), mode: mode, signedIn: false, social: _google);
      await tester.open(app());
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      // The mockup's white label on rose is left out. It is below 4.5 to 1.
      for (final text in [
        'Life, together.',
        'Your little world for two.',
        'Create an account',
        'Already have an account? Sign in',
      ]) {
        await expectLater(
          tester,
          meetsGuideline(
            CustomMinimumContrastGuideline(
              finder: find.text(text, findRichText: true),
            ),
          ),
        );
      }
      await tester.hit(find.text('Create an account'));
      await tester.expectAccessible();
      await tester.enterText(_field('Email'), _email);
      await tester.next();
      await tester.expectAccessible();
      await tester.enterText(_field('Password'), FakePinus.password);
      await tester.next();
      await tester.expectAccessible();
      await tester.enterText(_field('First name'), 'An');
      await tester.next();
      await tester.expectAccessible();
      await tester.hit(find.byType(BackButton));
      await tester.hit(find.text('Stop'));
      await tester.openSignIn();
      await tester.expectAccessible();
      semantics.dispose();
    });
  }

  for (final (name, value, scale) in [
    ('small phone', const Size(320, 568), 1.0),
    ('small phone with large text', const Size(320, 568), 2.0),
    ('landscape', const Size(915, 412), 1.0),
    ('tablet', const Size(1024, 1366), 1.0),
  ]) {
    testWidgets('authentication fits a $name with the keyboard open', (
      tester,
    ) async {
      _size(tester, value);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      final api = FakePinus();
      await tester.open(pinusApp(api, signedIn: false));
      expect(tester.takeException(), isNull);
      await tester.hit(find.text('Create an account'));
      tester.view.viewInsets = FakeViewPadding(bottom: value.height * 0.45);
      await tester.pumpAndSettle();
      await tester.enterText(_field('Email'), _email);
      await tester.next();
      await tester.enterText(_field('Password'), FakePinus.password);
      await tester.next();
      await tester.enterText(_field('First name'), 'An');
      await tester.next();
      expect(find.text('Check your email'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('reduced motion shows the welcome screen almost at once', (
    tester,
  ) async {
    _size(tester);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(pinusApp(FakePinus(), signedIn: false));
    for (var frame = 0; frame < 5; frame++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
    for (final fade in tester.widgetList<Opacity>(
      find.ancestor(
        of: find.text('Life, together.'),
        matching: find.byType(Opacity),
      ),
    )) {
      expect(fade.opacity, 1);
    }
  });
}
