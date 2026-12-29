import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:pinus_mobile/features/auth/application/social_login_controller.dart';

import 'support/fake_pinus.dart';

/// Renders the app to PNG files for design review. Skipped unless requested:
///
/// flutter test test/visual_review_test.dart
///   --dart-define=PINUS_REVIEW_PHOTOS=DIR --dart-define=PINUS_REVIEW_OUT=DIR
///
/// The photo directory must contain lake.jpg, hills.jpg, and coast.jpg.
const _photos = String.fromEnvironment('PINUS_REVIEW_PHOTOS');
const _out = String.fromEnvironment('PINUS_REVIEW_OUT');

class _RealHttp extends HttpOverrides {}

Future<void> _loadFonts() async {
  final root = Platform.environment['FLUTTER_ROOT']!;
  final fonts = '$root/bin/cache/artifacts/material_fonts';
  Future<ByteData> read(String name) async =>
      ByteData.sublistView(await File('$fonts/$name').readAsBytes());
  final roboto = FontLoader('Roboto');
  for (final weight in ['regular', 'medium', 'bold']) {
    roboto.addFont(read('roboto-$weight.ttf'));
  }
  await roboto.load();
  await (FontLoader(
    'MaterialIcons',
  )..addFont(read('materialicons-regular.otf'))).load();
}

/// Two full rows for today, matching the reference, then older memories.
FakePinus _filled(String imageRoot) {
  final now = DateTime.now();
  String daysAgo(int days) =>
      DateTime(now.year, now.month, now.day - days).toIso8601String();
  Map<String, dynamic> asset(String id, [String mime = 'image/jpeg']) => {
    'id': id,
    'mime_type': mime,
    'width': 960,
    'height': 720,
  };
  return FakePinus()
    ..imageRoot = imageRoot
    ..items.addAll([
      memory(
        'one',
        body: 'We got up before the sun and had the whole lake to ourselves.',
        place: 'Tuyen Lam Lake, Da Lat',
        media: [asset('lake'), asset('hills')],
        createdAt: daysAgo(0),
      ),
      memory('two', media: [asset('hills')], createdAt: daysAgo(0)),
      memory(
        'three',
        place: 'Ke Ga Beach',
        media: [asset('coast', 'video/mp4')],
        createdAt: daysAgo(0),
      ),
      memory(
        'four',
        body: 'Remember to come back here when the rain stops.',
        createdAt: daysAgo(0),
      ),
      memory('five', place: 'Da Lat Market', createdAt: daysAgo(0)),
      memory('six', media: [asset('lake')], createdAt: daysAgo(0)),
      memory('seven', media: [asset('coast')], createdAt: daysAgo(3)),
      memory('eight', media: [asset('lake')], createdAt: daysAgo(3)),
      memory('nine', body: 'Buy film.', createdAt: daysAgo(4)),
      memory('ten', media: [asset('hills')], createdAt: daysAgo(45)),
    ]);
}

void main() {
  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('captures ${mode.name} screens', (tester) async {
      final server = (await tester.runAsync(() async {
        await _loadFonts();
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        server.listen((request) async {
          final name = request.uri.pathSegments.last;
          request.response.headers.contentType = ContentType('image', 'jpeg');
          await request.response.addStream(File('$_photos/$name').openRead());
          await request.response.close();
        });
        return server;
      }))!;
      debugNetworkImageHttpClientProvider = () =>
          HttpOverrides.runWithHttpOverrides(HttpClient.new, _RealHttp());
      tester.view.physicalSize = const Size(824, 1830);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);

      final imageRoot = 'http://127.0.0.1:${server.port}';
      final boundary = GlobalKey();

      Future<void> open(
        FakePinus api, {
        bool signedIn = true,
        bool developmentSignIn = false,
        SocialLoginState? social,
      }) async {
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(
          RepaintBoundary(
            key: boundary,
            child: pinusApp(
              api,
              mode: mode,
              signedIn: signedIn,
              developmentSignIn: developmentSignIn,
              social: social,
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      Future<void> tap(Finder finder) async {
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      Future<void> capture(String name) async {
        // Let real image requests and decodes finish.
        for (var attempt = 0; attempt < 6; attempt++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 80)),
          );
          await tester.pumpAndSettle();
        }
        expect(find.text('Retry preview'), findsNothing);
        expect(find.byTooltip('Retry preview'), findsNothing);
        await tester.runAsync(() async {
          final render =
              boundary.currentContext!.findRenderObject()!
                  as RenderRepaintBoundary;
          final image = await render.toImage(pixelRatio: 2);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          final file = File('$_out/${mode.name}/$name.png');
          await file.parent.create(recursive: true);
          await file.writeAsBytes(bytes!.buffer.asUint8List());
          image.dispose();
        });
      }

      try {
        await open(FakePinus(), signedIn: false);
        await capture('01-sign-in');

        // The appearance once both providers are configured.
        await open(
          FakePinus(),
          signedIn: false,
          social: const SocialLoginState(
            checked: true,
            googleAvailable: true,
            appleAvailable: true,
          ),
        );
        await capture('01-sign-in-providers-configured');

        await open(FakePinus(), signedIn: false, developmentSignIn: true);
        await tap(find.text('Dev sign-in'));
        await capture('01-sign-in-development-sheet');

        await open(FakePinus(hasSpace: false));
        await capture('02-onboarding');

        final invited = FakePinus(members: 1)
          ..canInvite = true
          ..invitation = {'id': 'i', 'expires_at': '2026-12-29T14:30:00'};
        await open(invited);
        await capture('03-invitation-pending');

        await open(_filled(imageRoot));
        await capture('04-space');
        await tap(find.text('Map'));
        await tap(find.text('Tuyen Lam Lake, Da Lat').hitTestable());
        await capture('05-map-shell');
        await tap(find.text('Open memory'));
        await capture('06-memory-details');
        await tap(find.text('Delete'));
        await capture('07-delete-confirmation');
        await tap(find.text('Cancel'));
        await tap(find.text('Edit'));
        await capture('08-composer-edit');

        await open(_filled(imageRoot));
        await tap(find.byTooltip('New memory'));
        await tap(find.text('Save memory'));
        await capture('09-composer-error');

        await open(FakePinus());
        await tap(find.byTooltip('Settings'));
        await capture('10-settings');

        await open(FakePinus()..offline = true);
        await capture('11-offline');

        // Dispose the app and expire idle image connections.
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 30));
      } finally {
        debugNetworkImageHttpClientProvider = null;
        await tester.runAsync(() => server.close(force: true));
      }
    }, skip: _photos.isEmpty || _out.isEmpty);
  }
}
