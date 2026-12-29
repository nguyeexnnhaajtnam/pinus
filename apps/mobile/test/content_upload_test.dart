import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pinus_mobile/core/auth/auth_api.dart';
import 'package:pinus_mobile/core/auth/auth_controller.dart';
import 'package:pinus_mobile/core/auth/auth_refresh_coordinator.dart';
import 'package:pinus_mobile/core/auth/secure_token_storage.dart';
import 'package:pinus_mobile/core/auth/token_pair.dart';
import 'package:pinus_mobile/core/network/auth_interceptor.dart';
import 'package:pinus_mobile/features/content/content_api.dart';

void main() {
  test(
    'direct upload reports progress, retries failure, and refreshes API completion',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final base = 'http://127.0.0.1:${server.port}';
      var uploads = 0;
      var refreshes = 0;
      var objectReceivedBearer = false;
      final payload = Uint8List.fromList([1, 2, 3, 4]);
      final file = XFile.fromData(
        payload,
        name: 'test.png',
        mimeType: 'image/png',
      );
      final received = <int>[];
      server.listen((request) async {
        final response = request.response;
        response.headers.contentType = ContentType.json;
        final auth = request.headers.value(HttpHeaders.authorizationHeader);
        switch (request.uri.path) {
          case '/spaces/space/media/uploads':
            await request.drain<void>();
            response.write(
              jsonEncode({
                'id': 'asset',
                'url': '$base/object',
                'headers': {
                  'Content-Type': 'image/png',
                  'Content-Length': '${payload.length}',
                },
              }),
            );
          case '/object':
            objectReceivedBearer |= auth != null;
            received.addAll(await request.expand((chunk) => chunk).toList());
            uploads++;
            response.statusCode = uploads == 1 ? 503 : 200;
          case '/spaces/space/media/uploads/asset/complete':
            response.statusCode = auth == 'Bearer fresh-access' ? 200 : 401;
            response.write('{}');
          case '/auth/refresh':
            await request.drain<void>();
            refreshes++;
            response.write(
              jsonEncode(
                const TokenPair(
                  accessToken: 'fresh-access',
                  refreshToken: 'fresh-refresh',
                ).toJson(),
              ),
            );
          default:
            response.statusCode = 404;
        }
        await response.close();
      });
      final raw = Dio(BaseOptions(baseUrl: base));
      final authenticated = Dio(BaseOptions(baseUrl: base));
      addTearDown(() {
        raw.close();
        authenticated.close();
      });
      final storage = InMemorySecureTokenStorage()
        ..value = const TokenPair(
          accessToken: 'old-access',
          refreshToken: 'old-refresh',
        );
      final container = ProviderContainer(
        overrides: [secureTokenStorageProvider.overrideWithValue(storage)],
      );
      addTearDown(container.dispose);
      final controller = container.read(
        authenticationControllerProvider.notifier,
      );
      await controller.initialize();
      authenticated.interceptors.add(
        AuthInterceptor(
          authenticated,
          controller,
          AuthRefreshCoordinator(controller, AuthApi(raw)),
        ),
      );
      final api = ContentApi(authenticated);
      final progress = <int>[];
      await expectLater(
        api.upload(
          'space',
          file,
          CancelToken(),
          (sent, _) => progress.add(sent),
        ),
        throwsA(isA<DioException>()),
      );
      expect(
        await api.upload(
          'space',
          file,
          CancelToken(),
          (sent, _) => progress.add(sent),
        ),
        'asset',
      );
      expect(progress.last, payload.length);
      expect(received, [...payload, ...payload]);
      expect(refreshes, 1);
      expect(objectReceivedBearer, isFalse);
    },
  );
}
