import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pinus_mobile/features/content/composer.dart';
import 'package:pinus_mobile/features/content/content_api.dart';
import 'package:pinus_mobile/features/content/memory_feed.dart';

class _ContentDouble extends ContentApi {
  _ContentDouble() : super(Dio());

  Completer<Map<String, dynamic>>? pending;
  final rows = <Map<String, dynamic>>[];
  final saves = <Map<String, dynamic>>[];
  bool conflict = false;

  @override
  Future<Map<String, dynamic>> page(String space, String? cursor) async {
    if (pending case final request?) return request.future;
    return {
      'items': [...rows],
      'next_cursor': null,
    };
  }

  @override
  Future<Map<String, dynamic>> getItem(String space, String id) async => {
    'id': id,
    'version': 2,
  };

  @override
  Future<void> save(String space, String? id, Map<String, dynamic> body) async {
    saves.add(body);
    if (conflict) {
      conflict = false;
      final request = RequestOptions();
      throw DioException(
        requestOptions: request,
        response: Response<void>(requestOptions: request, statusCode: 409),
      );
    }
  }

  @override
  Future<void> delete(String space, String id, int version) async {
    rows.removeWhere((row) => row['id'] == id);
  }
}

Widget _host(_ContentDouble api) => ProviderScope(
  overrides: [contentApiProvider.overrideWithValue(api)],
  child: MaterialApp(
    home: Scaffold(
      body: Builder(
        builder: (context) => CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: TextButton(
                onPressed: () => showComposer(context, 'space'),
                child: const Text('New'),
              ),
            ),
            const MemoryFeed(space: 'space'),
          ],
        ),
      ),
    ),
  ),
);

void main() {
  testWidgets('feed shows loading then an empty result', (tester) async {
    final api = _ContentDouble()..pending = Completer();
    await tester.pumpWidget(_host(api));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    api.pending!.complete({'items': <dynamic>[], 'next_cursor': null});
    await tester.pumpAndSettle();
    expect(find.text('No shared memories yet.'), findsOneWidget);
  });

  testWidgets('composer validates and saves a new memory', (tester) async {
    final api = _ContentDouble();
    await tester.pumpWidget(_host(api));
    await tester.tap(find.text('New'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save memory'));
    await tester.pumpAndSettle();
    expect(find.text('Add a note, location, or media file.'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'New note');
    await tester.tap(find.text('Retry save'));
    await tester.pumpAndSettle();
    expect(api.saves.single['body'], 'New note');
  });

  testWidgets('composer asks for a location only when wanted', (tester) async {
    final api = _ContentDouble();
    await tester.pumpWidget(_host(api));
    await tester.tap(find.text('New'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    await tester.tap(find.text('Add a location'));
    await tester.pumpAndSettle();
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(1), 'Da Lat');
    await tester.enterText(fields.at(2), '11.94');
    await tester.enterText(fields.at(3), '108.44');
    await tester.tap(find.text('Save memory'));
    await tester.pumpAndSettle();
    expect(api.saves.single['location'], {
      'latitude': 11.94,
      'longitude': 108.44,
      'place_name': 'Da Lat',
    });
  });

  testWidgets(
    'editing retains the draft after a conflict and deletion refreshes the feed',
    (tester) async {
      final api = _ContentDouble()..conflict = true;
      api.rows.add({
        'id': 'memory',
        'body': 'Original',
        'version': 1,
        'media': [],
      });
      await tester.pumpWidget(_host(api));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Original'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'Unsaved edit');
      await tester.tap(find.text('Save memory'));
      await tester.pumpAndSettle();
      expect(find.text('Unsaved edit'), findsOneWidget);
      await tester.tap(find.text('Use current version'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Keep draft'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save memory'));
      await tester.pumpAndSettle();
      expect(api.saves.map((body) => body['version']), [1, 2]);
      expect(api.saves.last['body'], 'Unsaved edit');
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Delete').last);
      await tester.pumpAndSettle();
      expect(find.text('No shared memories yet.'), findsOneWidget);
    },
  );
}
