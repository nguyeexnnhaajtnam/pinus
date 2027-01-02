import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pinus_mobile/app/app.dart';
import 'package:pinus_mobile/app/appearance.dart';
import 'package:pinus_mobile/core/auth/auth_controller.dart';
import 'package:pinus_mobile/core/auth/secure_token_storage.dart';
import 'package:pinus_mobile/core/auth/token_pair.dart';
import 'package:pinus_mobile/core/config/app_config.dart';
import 'package:pinus_mobile/core/device_location.dart';
import 'package:pinus_mobile/core/network/dio_provider.dart';
import 'package:pinus_mobile/core/share.dart';
import 'package:pinus_mobile/features/auth/application/social_login_controller.dart';
import 'package:pinus_mobile/features/auth/development_sign_in.dart';
import 'package:pinus_mobile/features/map/pin_map.dart';

/// Refuses the location unless a test allows it.
class FakeLocation implements DeviceLocation {
  LocationAccess access = LocationAccess.denied;
  bool asked = false;
  int requests = 0;
  MapPoint? point = (latitude: 10.5, longitude: 106.5);

  @override
  Future<bool> allowed() async =>
      requests > 0 && access == LocationAccess.granted;

  @override
  Future<LocationAccess> request() async {
    requests++;
    return access;
  }

  @override
  Future<bool> shouldAsk() async {
    final first = !asked;
    asked = true;
    return first;
  }

  @override
  Future<MapPoint?> current() async => point;

  @override
  Future<void> openSettings(LocationAccess access) async {}
}

/// Answers the Pinus HTTP contract from memory.
class FakePinus implements HttpClientAdapter {
  FakePinus({this.hasSpace = true});

  static const code = 'ABCD2345';
  static const password = 'correct horse battery';
  static const devCredential = 'dev-credential';

  bool hasSpace;
  final location = FakeLocation();
  bool offline = false;

  /// Answers every sign-in request with this status and error code.
  (int, String)? authFailure;

  /// Holds sign-in replies until completed.
  Completer<void>? hold;
  int resendAfter = 0;
  final sent = <Map<String, dynamic>>[];

  /// How long the pairing check takes. Zero answers before the next frame.
  Duration pairingDelay = Duration.zero;
  bool unpairRequested = false;
  bool requestedByMe = true;
  bool partnerErased = false;
  DateTime canLeaveAt = DateTime(2100, 1, 16);
  Map<String, dynamic>? invitation;
  String? acceptedCode;
  bool invitationsLimited = false;

  /// What was given to the share sheet.
  final shared = <String>[];
  bool sharingFails = false;
  String imageRoot = 'http://127.0.0.1:1';
  final items = <Map<String, dynamic>>[];
  final requests = <String>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final path = options.path;
    requests.add('${options.method} $path');
    if (offline) return _json({}, 503);
    if (path == '/me') return _json({'display_name': 'An Le'}, 200);
    if (path == '/pairing/current') {
      if (pairingDelay > Duration.zero) {
        await Future<void>.delayed(pairingDelay);
      }
      return _json(
        hasSpace
            ? {
                'state': unpairRequested ? 'UNPAIR_PENDING' : 'ACTIVE',
                'space_id': 's',
                'id': 'p',
                'unpair_id': unpairRequested ? 'u' : null,
                'requested_by_me': requestedByMe,
                'can_leave_at': unpairRequested
                    ? canLeaveAt.toIso8601String()
                    : null,
                'partner_erased': partnerErased,
              }
            : {
                'state': invitation == null ? 'UNPAIRED' : 'INVITATION_PENDING',
                'invitation_id': invitation?['id'],
                'invitation_expires_at': invitation?['expires_at'],
              },
        200,
      );
    }
    if (path == '/pairing/invitations/accept') {
      acceptedCode = (options.data as Map)['token'] as String;
      hasSpace = true;
      return _json({'state': 'ACTIVE', 'space_id': 's', 'id': 'p'}, 200);
    }
    if (path == '/auth/account') {
      return _json({'eraseAfter': '2027-02-01T09:00:00'}, 200);
    }
    if (path == '/pairing/p/unpair') {
      partnerErased ? hasSpace = false : unpairRequested = true;
    }
    if (path == '/pairing/p/unpair/u/leave' ||
        path == '/pairing/p/unpair/u/approve') {
      hasSpace = false;
    }
    if (options.method == 'DELETE' &&
        path.startsWith('/pairing/invitations/')) {
      invitation = null;
      return _json(null, 204);
    }
    final last = path.split('/').last;
    if (path.startsWith('/auth/') && hold != null) await hold!.future;
    if (authFailure case (final status, final code)?) {
      if (path.startsWith('/auth/')) {
        return _json({
          'error': {'code': code},
        }, status);
      }
    }
    final body = options.data;
    switch (path) {
      case '/auth/register' || '/auth/password/forgot' || '/auth/email/resend':
        sent.add(body as Map<String, dynamic>);
        return _json({
          'requestToken': 'request',
          'codeExpiresIn': 1800,
          'resendAfter': resendAfter,
        }, 202);
      case '/auth/email/verify' || '/auth/password/reset':
        sent.add(body as Map<String, dynamic>);
        if (body['code'] != code) {
          return _json({
            'error': {'code': 'invalid_code'},
          }, 400);
        }
        return path.endsWith('verify') ? _session() : _json(null, 204);
      case '/auth/login':
        return (body as Map)['password'] == password
            ? _session()
            : _json({
                'error': {'code': 'unauthorized'},
              }, 401);
    }
    if (path == '/auth/dev/sign-in') {
      return (options.data as Map)['credential'] == devCredential
          ? _json(
              const TokenPair(
                accessToken: 'access',
                refreshToken: 'refresh',
              ).toJson(),
              200,
            )
          : _json({}, 401);
    }
    if (options.method == 'POST' && last == 'invitations') {
      if (invitationsLimited) return _json({}, 429);
      invitation = {
        'id': 'invite',
        'token': 'one-time-code',
        'expires_at': '2026-12-29T14:30:00',
      };
      return _json(invitation, 201);
    }
    if (options.method == 'DELETE' && path.contains('/items/')) {
      items.removeWhere((item) => item['id'] == last);
    }
    if (options.method != 'GET') return _json({}, 200);
    return _json(switch (last) {
      'members' => [
        {'user_id': 'me', 'display_name': 'An Le', 'is_me': true},
        {'user_id': 'partner', 'display_name': 'Binh Tran', 'is_me': false},
      ],
      'items' => {'items': items, 'next_cursor': null},
      'map' => {
        'items': [
          for (final item in items)
            if (item['location'] != null)
              {
                'id': item['id'],
                'location': item['location'],
                'thumbnail_id': (item['media'] as List).isEmpty
                    ? null
                    : (item['media'] as List).first['id'],
              },
        ],
        'next_cursor': null,
      },
      'access' => {
        'url': '$imageRoot/${path.split('/').reversed.elementAt(1)}.jpg',
      },
      _ => items.firstWhere((item) => item['id'] == last),
    }, 200);
  }

  ResponseBody _session() => _json(
    const TokenPair(accessToken: 'access', refreshToken: 'refresh').toJson(),
    200,
  );

  ResponseBody _json(Object? data, int status) => ResponseBody.fromString(
    jsonEncode(data),
    status,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );

  @override
  void close({bool force = false}) {}
}

Map<String, dynamic> memory(
  String id, {
  String? body,
  String? place,
  List<Map<String, dynamic>> media = const [],
  String createdAt = '2026-12-27T09:00:00',
  String author = 'me',
}) => {
  'id': id,
  'created_by': author,
  'body': body,
  'location': place == null
      ? null
      : {'latitude': 11.94, 'longitude': 108.44, 'place_name': place},
  'version': 1,
  'created_at': createdAt,
  'media': media,
};

class _FixedAppearance extends Appearance {
  _FixedAppearance(this.mode);
  final ThemeMode mode;

  @override
  ThemeMode build() => mode;
}

class FixedSocialLoginController extends SocialLoginController {
  FixedSocialLoginController(this.initial);
  final SocialLoginState initial;

  @override
  SocialLoginState build() => initial;
}

Widget pinusApp(
  FakePinus api, {
  ThemeMode mode = ThemeMode.light,
  bool signedIn = true,
  bool developmentSignIn = false,
  SocialLoginState? social,
}) {
  final dio = Dio(BaseOptions(baseUrl: 'http://pinus.test'))
    ..httpClientAdapter = api;
  return ProviderScope(
    overrides: [
      appConfigProvider.overrideWithValue(
        AppConfig(apiBaseUrl: Uri.parse('http://pinus.test')),
      ),
      dioProvider.overrideWithValue(dio),
      authenticatedDioProvider.overrideWithValue(dio),
      deviceLocationProvider.overrideWithValue(api.location),
      pinMapRendererProvider.overrideWithValue(
        (_) => const SizedBox.expand(key: Key('map')),
      ),
      developmentSignInProvider.overrideWithValue(developmentSignIn),
      if (social != null)
        socialLoginControllerProvider.overrideWith(
          () => FixedSocialLoginController(social),
        ),
      shareTextProvider.overrideWithValue((text, _) async {
        if (api.sharingFails) throw StateError('No share sheet');
        api.shared.add(text);
      }),
      appearanceProvider.overrideWith(() => _FixedAppearance(mode)),
      secureTokenStorageProvider.overrideWithValue(
        InMemorySecureTokenStorage()
          ..value = signedIn
              ? const TokenPair(accessToken: 'access', refreshToken: 'refresh')
              : null,
      ),
    ],
    child: const PinusApp(),
  );
}
