import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pinus_mobile/app/squircle.dart';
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
      final api = FakePinus(members: 1)
        ..canInvite = true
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
      await tester.tapAt(const Offset(200, 20));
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

  testWidgets('creating a Space opens it and leaving returns to onboarding', (
    tester,
  ) async {
    _phone(tester);
    final api = FakePinus(hasSpace: false);
    await tester.pumpWidget(pinusApp(api));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create Space'));
    await tester.pumpAndSettle();
    expect(find.text('Shared Space'), findsOneWidget);

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Leave Space'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Leave'));
    await tester.pumpAndSettle();
    expect(api.requests, contains('POST /spaces/s/leave'));
    expect(find.text('Create Space'), findsOneWidget);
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
    await tester.pumpWidget(pinusApp(FakePinus(members: 1)..canInvite = true));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Copy invitation'));
    await tester.pumpAndSettle();
    expect(copied, 'one-time-code');
    expect(find.text('Invitation pending'), findsOneWidget);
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

  testWidgets('a failed refresh keeps loaded memories', (tester) async {
    _phone(tester);
    final api = FakePinus()..items.add(memory('a', body: 'Morning walk'));
    await tester.pumpWidget(pinusApp(api));
    await tester.pumpAndSettle();
    api.offline = true;
    await tester.fling(find.text('Morning walk'), const Offset(0, 400), 1000);
    await tester.pumpAndSettle();
    expect(find.text('Shared Space'), findsOneWidget);
    expect(find.text('Morning walk'), findsOneWidget);
    expect(
      find.text('Could not complete the request. Try again.'),
      findsOneWidget,
    );
  });

  testWidgets('signing out returns to sign-in', (tester) async {
    _phone(tester);
    await tester.pumpWidget(pinusApp(FakePinus()));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    expect(
      find.text('A private place for the memories two people share.'),
      findsOneWidget,
    );
  });
}
