import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pinus_mobile/core/device_location.dart';
import 'package:pinus_mobile/features/map/map_style.dart';
import 'package:pinus_mobile/features/map/pin_map.dart';

import 'support/fake_pinus.dart';

Future<void> _openMap(WidgetTester tester, FakePinus api) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(pinusApp(api));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Map'));
  await tester.pumpAndSettle();
}

PinMap _map(WidgetTester tester) => tester.widget(find.byType(PinMap));

Map<String, dynamic> _photo(String id) => {
  'id': id,
  'mime_type': 'image/jpeg',
  'width': 4,
  'height': 3,
};

void main() {
  test('styles are flat, use one source, and have unique layers', () {
    for (final brightness in Brightness.values) {
      const tiles = (
        tiles: 'https://tiles.test/tiles.json?key=k',
        glyphs: 'https://tiles.test/{fontstack}/{range}.pbf',
      );
      final style =
          jsonDecode(mapStyle(brightness, tiles: tiles))
              as Map<String, dynamic>;
      final layers = (style['layers'] as List).cast<Map<String, dynamic>>();
      final ids = layers.map((layer) => layer['id']);
      expect(ids.toSet(), hasLength(layers.length));
      expect(layers.map((layer) => layer['type']).toSet(), {
        'background',
        'fill',
        'line',
        'symbol',
      });
      expect(style.containsKey('terrain'), isFalse);
      expect(((style['sources'] as Map)['base'] as Map)['url'], tiles.tiles);
    }
  });

  testWidgets('the map starts only when it is opened', (tester) async {
    final api = FakePinus()..items.add(memory('a', place: 'Da Lat'));
    await tester.pumpWidget(pinusApp(api));
    await tester.pumpAndSettle();
    expect(find.byType(PinMap, skipOffstage: false), findsNothing);
    expect(api.requests, isNot(contains('GET /spaces/s/map')));
  });

  testWidgets('pins carry their thumbnail and a tap opens the memory', (
    tester,
  ) async {
    final api = FakePinus()
      ..items.addAll([
        memory('a', body: 'Morning walk', place: 'Da Lat'),
        memory('b', place: 'Ke Ga', media: [_photo('p')]),
        memory('c', body: 'No place'),
      ]);
    await _openMap(tester, api);
    expect(_map(tester).pins.map((pin) => (pin.id, pin.thumbnail)), [
      ('a', null),
      ('b', 'p'),
    ]);

    expect(find.textContaining('OpenStreetMap'), findsOneWidget);

    _map(tester).onSelected!('a');
    await tester.pumpAndSettle();
    expect(_map(tester).selected, 'a');
    expect(find.text('Da Lat'), findsOneWidget);
    // Nothing but the marker is loaded until the memory is opened.
    expect(api.requests, isNot(contains('GET /spaces/s/items/a')));

    _map(tester).onSelected!(null);
    await tester.pumpAndSettle();
    expect(find.text('Open memory'), findsNothing);

    _map(tester).onSelected!('a');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open memory'));
    await tester.pumpAndSettle();
    expect(find.text('Morning walk'), findsOneWidget);
  });

  testWidgets('memories at one place are offered as a list', (tester) async {
    final api = FakePinus()
      ..items.addAll([
        memory('a', place: 'Lake'),
        memory('b', place: 'Lake shore'),
        memory('c', place: 'Beach'),
      ]);
    await _openMap(tester, api);
    _map(tester).onGroup!(['a', 'b']);
    await tester.pumpAndSettle();
    expect(find.text('At this place'), findsOneWidget);
    expect(find.text('Beach'), findsNothing);
    await tester.tap(find.text('Lake shore'));
    await tester.pumpAndSettle();
    expect(_map(tester).selected, 'b');
    expect(find.text('Open memory'), findsOneWidget);
  });

  testWidgets('switching views keeps the map and its selection', (
    tester,
  ) async {
    final api = FakePinus()..items.add(memory('a', place: 'Da Lat'));
    await _openMap(tester, api);
    _map(tester).onSelected!('a');
    await tester.pumpAndSettle();
    final element = tester.element(find.byType(PinMap));
    await tester.tap(find.text('Space'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Map'));
    await tester.pumpAndSettle();
    expect(tester.element(find.byType(PinMap)), same(element));
    expect(_map(tester).selected, 'a');
    expect(
      api.requests.where((request) => request == 'GET /spaces/s/map'),
      hasLength(1),
    );
  });

  testWidgets('a place chosen on the map fills the coordinates', (
    tester,
  ) async {
    final api = FakePinus()..items.add(memory('a', place: 'Da Lat'));
    await _openMap(tester, api);
    await tester.tap(find.byTooltip('New memory'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add a location'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose on the map'));
    await tester.pumpAndSettle();

    expect(_map(tester).around, [(latitude: 11.94, longitude: 108.44)]);
    // Nothing is chosen before the map has moved.
    await tester.tap(find.text('Use this place'));
    await tester.pumpAndSettle();
    expect(find.text('Choose a place'), findsOneWidget);

    _map(tester).onCenter!((latitude: 11.9404192, longitude: 468.4583132));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Use this place'));
    await tester.pumpAndSettle();
    expect(find.text('11.940419'), findsOneWidget);
    expect(find.text('108.458313'), findsOneWidget);

    // Opening it again starts at the chosen place.
    await tester.tap(find.text('Choose on the map'));
    await tester.pumpAndSettle();
    expect(_map(tester).around, [(latitude: 11.940419, longitude: 108.458313)]);
  });

  testWidgets('the map asks for the location once and shows the person', (
    tester,
  ) async {
    final api = FakePinus()..location.access = LocationAccess.granted;
    await _openMap(tester, api);
    expect(api.location.requests, 1);
    expect(_map(tester).showPerson, isTrue);
    expect(find.text('No places yet'), findsOneWidget);
    expect(_map(tester).focus?.at, api.location.point);
    await tester.tap(find.text('Space'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<PinMap>(find.byType(PinMap, skipOffstage: false))
          .showPerson,
      isFalse,
    );
  });

  testWidgets('the map starts at the person and returns on request', (
    tester,
  ) async {
    final api = FakePinus()
      ..location.access = LocationAccess.granted
      ..items.add(memory('a', place: 'Da Lat'));
    await _openMap(tester, api);
    final first = _map(tester).focus!;
    expect(first.at, api.location.point);
    await tester.tap(find.byTooltip('My location'));
    await tester.pumpAndSettle();
    expect(_map(tester).focus!.number, greaterThan(first.number));
  });

  testWidgets('a refused location leaves the map usable', (tester) async {
    final api = FakePinus()
      ..location.access = LocationAccess.blocked
      ..items.add(memory('a', place: 'Da Lat'));
    await _openMap(tester, api);
    expect(find.byType(SnackBar), findsNothing);
    expect(_map(tester).showPerson, isFalse);
    await tester.tap(find.byTooltip('My location'));
    await tester.pumpAndSettle();
    expect(find.textContaining('device settings'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);
  });

  testWidgets('choosing a place starts where the person is', (tester) async {
    final api = FakePinus()..location.access = LocationAccess.granted;
    await _openMap(tester, api);
    await tester.tap(find.byTooltip('New memory'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add a location'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose on the map'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Use this place'));
    await tester.pumpAndSettle();
    expect(find.text('10.500000'), findsOneWidget);
    expect(find.text('106.500000'), findsOneWidget);
  });

  testWidgets('map credits fold away and can be shown again', (tester) async {
    final api = FakePinus()..items.add(memory('a', place: 'Da Lat'));
    await _openMap(tester, api);
    final credit = find.textContaining('OpenStreetMap');
    expect(credit, findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(credit, findsNothing);
    await tester.tap(find.byTooltip('Map credits'));
    await tester.pumpAndSettle();
    expect(credit, findsOneWidget);
  });
}
