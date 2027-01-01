import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pinus_mobile/app/shell_navigation.dart';
import 'package:pinus_mobile/app/squircle.dart';
import 'package:pinus_mobile/app/widgets.dart';
import 'package:pinus_mobile/features/content/memory_tile.dart';

import 'support/fake_pinus.dart';

void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<void> _accessible(WidgetTester tester) async {
  await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
  await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  await expectLater(tester, meetsGuideline(textContrastGuideline));
}

void main() {
  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('primary screens are accessible in ${mode.name}', (
      tester,
    ) async {
      _phone(tester);
      final semantics = tester.ensureSemantics();
      final api = FakePinus()
        ..items.add(memory('a', body: 'Morning walk', place: 'Da Lat'));
      await tester.pumpWidget(pinusApp(api, mode: mode));
      await tester.pumpAndSettle();
      await _accessible(tester);

      await tester.tap(find.text('Map'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Da Lat'));
      await tester.pumpAndSettle();
      await _accessible(tester);

      await tester.tap(find.text('Open memory'));
      await tester.pumpAndSettle();
      expect(find.text('Morning walk'), findsOneWidget);
      await _accessible(tester);
      await tester.pageBack();
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('New memory'));
      await tester.pumpAndSettle();
      await _accessible(tester);
      await tester.tap(find.text('Add a location'));
      await tester.pumpAndSettle();
      await _accessible(tester);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      await _accessible(tester);
      semantics.dispose();
    });

    testWidgets('onboarding is accessible in ${mode.name}', (tester) async {
      _phone(tester);
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(pinusApp(FakePinus(hasSpace: false), mode: mode));
      await tester.pumpAndSettle();
      await _accessible(tester);
      semantics.dispose();
    });
  }

  testWidgets('Space shows every memory kind in one square grid', (
    tester,
  ) async {
    _phone(tester);
    Map<String, dynamic> asset(String mime) => {
      'id': mime.split('/').first,
      'mime_type': mime,
      'width': 1600,
      'height': 900,
    };
    final today = DateTime.now().toIso8601String();
    final api = FakePinus()
      ..items.addAll([
        memory('a', media: [asset('image/jpeg')], createdAt: today),
        memory('b', media: [asset('video/mp4')], createdAt: today),
        memory('c', body: 'Note', createdAt: today),
        memory('d', place: 'Da Lat', createdAt: today),
      ]);
    await tester.pumpWidget(pinusApp(api));
    await tester.pumpAndSettle();
    expect(find.text('Today'), findsOneWidget);
    final tiles = find.byType(MemoryTile);
    expect(tiles, findsNWidgets(4));
    final rects = [for (var i = 0; i < 4; i++) tester.getRect(tiles.at(i))];
    for (final rect in rects) {
      expect(rect.width, moreOrLessEquals(rect.height));
    }
    expect(rects[1].left - rects[0].right, moreOrLessEquals(12));
    expect(rects[2].top, rects[0].top);
    expect(rects[3].left, rects[0].left);
    expect(rects[3].top - rects[0].bottom, moreOrLessEquals(12));
    expect(
      find.descendant(
        of: tiles,
        matching: find.byWidgetPredicate(
          (widget) => widget is Material && widget.shape is SquircleBorder,
        ),
      ),
      findsNWidgets(4),
    );
    // Previews cannot load here, so media tiles offer a retry.
    expect(find.byTooltip('Retry preview'), findsNWidgets(2));
  });

  testWidgets('large text does not overflow', (tester) async {
    _phone(tester);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final api = FakePinus()
      ..items.add(memory('a', body: 'Morning walk', place: 'Da Lat'));
    await tester.pumpWidget(pinusApp(api));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Morning walk'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('accepting a pairing shows success and opens the Space', (
    tester,
  ) async {
    _phone(tester);
    final api = FakePinus(hasSpace: false)
      ..pairingDelay = const Duration(milliseconds: 300);
    await tester.pumpWidget(pinusApp(api));
    await tester.pumpAndSettle();
    expect(find.byType(ShellNavigation), findsNothing);
    await tester.tap(find.text('I have a code'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'code');
    // The regular pairing check must not drop a half-typed code.
    await tester.pump(const Duration(seconds: 15));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('code'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.text('code'), findsOneWidget);
    await tester.tap(find.text('Continue'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 750));
    expect(find.text('Your Space is ready'), findsOneWidget);
    await tester.tap(find.text('Open Space'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('Shared Space'), findsOneWidget);

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Request to unpair'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Request'));
    await tester.pumpAndSettle();
    expect(api.requests, contains('POST /pairing/p/unpair'));
    expect(
      find.text('Waiting for your partner to approve unpairing.'),
      findsOneWidget,
    );
  });

  testWidgets('copying an invitation shows it as pending', (tester) async {
    _phone(tester);
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    final api = FakePinus(hasSpace: false)
      ..pairingDelay = const Duration(milliseconds: 300);
    await tester.pumpWidget(pinusApp(api));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Copy invite code'));
    for (var frame = 0; frame < 5; frame++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(copied, 'one-time-code');
    expect(find.text('Waiting for your partner'), findsOneWidget);
    copied = null;
    expect(find.text('Copied'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    await tester.tap(find.text('Copy again'));
    await tester.pumpAndSettle();
    expect(copied, 'one-time-code');

    await tester.tap(find.text('I have a code'));
    await tester.pumpAndSettle();
    expect(find.text('Enter your code'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('Waiting for your partner'), findsOneWidget);
  });

  testWidgets('reaching the invitation limit is explained', (tester) async {
    _phone(tester);
    final api = FakePinus(hasSpace: false)
      ..invitation = {'id': 'i', 'expires_at': '2026-12-29T14:30:00'}
      ..invitationsLimited = true;
    await tester.pumpWidget(pinusApp(api));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Copy a new code'));
    await tester.pumpAndSettle();
    expect(
      find.text('Too many attempts. Wait a few minutes and try again.'),
      findsOneWidget,
    );
    // The old code was revoked, so nothing is waiting any more.
    expect(find.text('Waiting for your partner'), findsNothing);
    expect(find.text('Copy invite code'), findsOneWidget);
  });

  testWidgets('deleting a memory updates both views', (tester) async {
    _phone(tester);
    final api = FakePinus()
      ..items.add(memory('a', body: 'Morning walk', place: 'Da Lat'));
    await tester.pumpWidget(pinusApp(api));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Morning walk'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Delete').last);
    await tester.pumpAndSettle();
    expect(find.text('No shared memories yet.'), findsOneWidget);
    await tester.tap(find.text('Map'));
    await tester.pumpAndSettle();
    expect(find.text('No places yet'), findsOneWidget);
  });

  testWidgets('empty Map and Space show their messages at one height', (
    tester,
  ) async {
    _phone(tester);
    // System bars, which the two views reserve in different ways.
    tester.view.padding = const FakeViewPadding(top: 52, bottom: 24);
    addTearDown(tester.view.resetPadding);
    await tester.pumpWidget(pinusApp(FakePinus()));
    await tester.pumpAndSettle();
    final space = tester.getCenter(find.byType(StatusView));
    final title = tester.getTopLeft(find.text('Shared Space'));
    await tester.tap(find.text('Map'));
    await tester.pumpAndSettle();
    expect(find.text('No places yet'), findsOneWidget);
    expect(tester.getCenter(find.byType(StatusView)), space);
    expect(tester.getTopLeft(find.text('Places')), title);
  });

  testWidgets('a failed Space load can be retried', (tester) async {
    _phone(tester);
    final api = FakePinus()..offline = true;
    await tester.pumpWidget(pinusApp(api));
    await tester.pumpAndSettle();
    expect(find.text('Could not reach Pinus. Try again.'), findsOneWidget);
    api.offline = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Shared Space'), findsOneWidget);
  });

  testWidgets('failed pairing verification hides loaded memories', (
    tester,
  ) async {
    _phone(tester);
    final api = FakePinus()..items.add(memory('a', body: 'Morning walk'));
    await tester.pumpWidget(pinusApp(api));
    await tester.pumpAndSettle();
    api.offline = true;
    await tester.fling(find.text('Morning walk'), const Offset(0, 400), 1000);
    await tester.pumpAndSettle();
    expect(find.text('Shared Space'), findsNothing);
    expect(find.text('Morning walk'), findsNothing);
    expect(find.text('Your Space could not be opened'), findsOneWidget);
  });

  testWidgets('signing out returns to sign-in', (tester) async {
    _phone(tester);
    await tester.pumpWidget(pinusApp(FakePinus()));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    expect(find.text('Life, together.'), findsOneWidget);
  });

  testWidgets('resuming after remote unpair removes protected content', (
    tester,
  ) async {
    _phone(tester);
    final api = FakePinus()..items.add(memory('a', body: 'Private memory'));
    await tester.pumpWidget(pinusApp(api));
    await tester.pumpAndSettle();
    expect(find.text('Private memory'), findsOneWidget);
    expect(find.text('Your Space is ready'), findsNothing);
    api.hasSpace = false;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('Private memory'), findsNothing);
    expect(find.byType(ShellNavigation), findsNothing);
    expect(find.text('Pair with someone'), findsOneWidget);
  });
}
