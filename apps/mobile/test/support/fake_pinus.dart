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
import 'package:pinus_mobile/core/network/dio_provider.dart';
import 'package:pinus_mobile/features/auth/application/social_login_controller.dart';
import 'package:pinus_mobile/features/auth/development_sign_in.dart';

/// Answers the Pinus HTTP contract from memory.
class FakePinus implements HttpClientAdapter {
  FakePinus({this.hasSpace = true, this.members = 2});

  static const devCredential = 'dev-credential';

  bool hasSpace;
  int members;
  bool canInvite = false;
  bool offline = false;
  Map<String, dynamic>? invitation;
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
    final last = path.split('/').last;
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
    if (options.method == 'POST' && path == '/spaces') hasSpace = true;
    if (last == 'leave') hasSpace = false;
    if (options.method == 'POST' && last == 'invitations') {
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
      'current' => hasSpace ? {'id': 's', 'can_invite': canInvite} : null,
      'members' => List.generate(members, (index) => {'user_id': '$index'}),
      'invitation' => invitation,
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
}) => {
  'id': id,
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
      developmentSignInProvider.overrideWithValue(developmentSignIn),
      if (social != null)
        socialLoginControllerProvider.overrideWith(
          () => FixedSocialLoginController(social),
        ),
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
