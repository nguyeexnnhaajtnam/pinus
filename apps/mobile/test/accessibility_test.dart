import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pinus_mobile/features/map/pin_map.dart';

import 'support/fake_pinus.dart';

/// Walks the signed-in screens on a small phone with the largest Android text.
void main() {
  for (final (size, mode) in [
    (const Size(320, 568), ThemeMode.light),
    (const Size(740, 360), ThemeMode.dark),
  ]) {
    testWidgets('screens fit ${size.width.round()} wide with large text', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      final semantics = tester.ensureSemantics();
      final problems = <String>[];

      Future<void> check(String screen) async {
        await tester.pumpAndSettle();
        for (
          Object? error = tester.takeException();
          error != null;
          error = tester.takeException()
        ) {
          problems.add('$screen: ${'$error'.split('\n').first}');
        }
        for (final guideline in [
          androidTapTargetGuideline,
          labeledTapTargetGuideline,
          textContrastGuideline,
        ]) {
          final result = await guideline.evaluate(tester);
          if (!result.passed) problems.add('$screen: ${result.reason}');
        }
      }

      Future<void> tap(Finder finder) async {
        // Lists build what is below the screen only when it is scrolled to.
        final lists = find.byType(Scrollable).hitTestable();
        for (var i = 0; i < 20 && finder.evaluate().isEmpty; i++) {
          if (lists.evaluate().isEmpty) break;
          await tester.drag(
            lists.first,
            const Offset(0, -120),
            warnIfMissed: false,
          );
          await tester.pumpAndSettle();
        }
        if (finder.evaluate().isEmpty) {
          return problems.add('missing $finder');
        }
        await tester.ensureVisible(finder.first);
        await tester.pumpAndSettle();
        await tester.tap(finder.first, warnIfMissed: false);
        await tester.pumpAndSettle();
      }

      Map<String, dynamic> photo(String id) => {
        'id': id,
        'mime_type': 'image/jpeg',
        'width': 1600,
        'height': 1200,
      };
      const place = 'Tuyen Lam Lake, Da Lat, Lam Dong';
      final api = FakePinus()
        ..items.addAll([
          memory(
            'a',
            body: 'We had the whole lake to ourselves before sunrise.',
            place: place,
            media: [photo('one'), photo('two')],
          ),
          memory('b', body: 'Come back when the rain stops.', place: 'Ke Ga'),
        ]);
      await tester.pumpWidget(pinusApp(api, mode: mode));
      await check('space');
      await tap(find.textContaining('Come back'));
      await check('memory');
      await tap(find.text('Delete'));
      await check('delete');
      await tap(find.text('Cancel'));
      await tap(find.text('Edit'));
      await check('edit');
      final longitude = find.text('108.44');
      await tester.scrollUntilVisible(
        longitude,
        100,
        scrollable: find.byType(Scrollable).first,
      );
      await check('edit location');
      // Half the width would cut the digits off.
      expect(
        tester.getTopLeft(longitude).dy,
        greaterThan(tester.getBottomLeft(find.text('11.94')).dy),
      );
      await tap(find.byTooltip('Close'));
      await check('edit closed');
      if (find.byType(BackButton).evaluate().isNotEmpty) {
        await tap(find.byType(BackButton));
      }

      await tap(find.text('Map'));
      await check('map');
      tester.widget<PinMap>(find.byType(PinMap)).onSelected!('a');
      await check('map card');
      await tap(find.byTooltip('Show as a list'));
      await check('map list');
      await tap(find.text(place).last);
      await tap(find.text('Open memory'));
      await check('memory with photos');
      await tester.drag(find.byType(Scrollable).last, const Offset(0, 800));
      await tester.pumpAndSettle();
      await tester.tapAt(
        tester.getTopLeft(find.byType(PageView)) + const Offset(30, 30),
      );
      await check('viewer');
      await tap(find.byTooltip('Close'));
      await tap(find.byType(BackButton));

      await tap(find.byTooltip('New memory'));
      await check('composer');
      await tap(find.text('Save memory'));
      await check('composer error');
      await tap(find.text('Add a location'));
      await check('composer location');
      await tester.scrollUntilVisible(
        find.text('Choose on the map'),
        60,
        scrollable: find
            .descendant(
              of: find.byType(ListView).last,
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tap(find.text('Choose on the map'));
      await check('place picker');
      await tap(find.byTooltip('Close'));
      await tap(find.byTooltip('Close'));
      await check('composer closed');

      await tap(find.byTooltip('Settings'));
      await check('settings');
      await tap(find.text('Request to unpair'));
      await check('unpair dialog');
      await tap(find.text('Send request'));
      await check('unpair requested');
      await tap(find.text('Delete account'));
      await check('delete account');

      for (final (name, api) in [
        ('empty', FakePinus()),
        ('offline', FakePinus()..offline = true),
        ('unpaired', FakePinus(hasSpace: false)),
        (
          'invited',
          FakePinus(hasSpace: false)
            ..invitation = {'id': 'i', 'expires_at': '2026-12-29T14:30:00'},
        ),
      ]) {
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(pinusApp(api, mode: mode));
        await check(name);
        if (name == 'empty') {
          await tap(find.text('Map'));
          await check('empty map');
        }
        if (name == 'unpaired') {
          await tap(find.text('I have a code'));
          await check('enter code');
        }
      }
      expect(problems, isEmpty, reason: problems.join('\n'));
      semantics.dispose();
    });
  }
}
