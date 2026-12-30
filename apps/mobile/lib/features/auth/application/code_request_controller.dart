import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:pinus_mobile/features/auth/domain/code_request.dart';

final codeRequestProvider =
    AsyncNotifierProvider<CodeRequestController, CodeRequest?>(
      CodeRequestController.new,
    );

/// Remembers the request in progress, so leaving to read the email is safe even
/// if the system closes the app.
class CodeRequestController extends AsyncNotifier<CodeRequest?> {
  static const _key = 'pinus.authentication.code_request';
  static const _storage = FlutterSecureStorage();

  @override
  Future<CodeRequest?> build() async {
    try {
      final saved = await _storage.read(key: _key);
      return saved == null
          ? null
          : CodeRequest.fromJson(jsonDecode(saved) as Map<String, dynamic>);
    } on Object {
      return null;
    }
  }

  Future<void> start(CodeRequest request) => _save(request, () {
    return _storage.write(key: _key, value: jsonEncode(request.toJson()));
  });

  Future<void> finish() => _save(null, () => _storage.delete(key: _key));

  Future<void> _save(CodeRequest? value, Future<void> Function() store) async {
    state = AsyncData(value);
    try {
      await store();
    } on Object {
      // The request still works until the app closes.
      return;
    }
  }
}
