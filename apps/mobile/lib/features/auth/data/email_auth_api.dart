import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pinus_mobile/core/auth/auth_failure.dart';
import 'package:pinus_mobile/core/auth/token_pair.dart';
import 'package:pinus_mobile/core/network/dio_provider.dart';
import 'package:pinus_mobile/features/auth/domain/code_request.dart';

final emailAuthApiProvider = Provider<EmailAuthApi>(
  (ref) => EmailAuthApi(ref.watch(dioProvider)),
);

/// The email account contract. Every failure is an [AuthFailure].
class EmailAuthApi {
  const EmailAuthApi(this._dio);
  final Dio _dio;

  Future<CodeRequest> register({
    required String displayName,
    required String email,
    required String password,
  }) => _request(CodePurpose.verify, email, '/auth/register', {
    'displayName': displayName,
    'email': email,
    'password': password,
  });

  Future<CodeRequest> forgotPassword(String email) => _request(
    CodePurpose.reset,
    email,
    '/auth/password/forgot',
    {'email': email},
  );

  Future<CodeRequest> resend(CodeRequest request) => _request(
    request.purpose,
    request.email,
    '/auth/email/resend',
    {'requestToken': request.token, 'purpose': request.purpose.name},
  );

  Future<TokenPair> verify(CodeRequest request, String code) => _session(
    '/auth/email/verify',
    {'requestToken': request.token, 'code': code},
  );

  Future<TokenPair> signIn(String email, String password) =>
      _session('/auth/login', {'email': email, 'password': password});

  Future<void> resetPassword(
    CodeRequest request,
    String code,
    String password,
  ) => _post('/auth/password/reset', {
    'requestToken': request.token,
    'code': code,
    'password': password,
  });

  Future<CodeRequest> _request(
    CodePurpose purpose,
    String email,
    String path,
    Map<String, String> body,
  ) async {
    final data = await _post(path, body);
    return CodeRequest(
      purpose: purpose,
      email: email,
      token: data!['requestToken'] as String,
      resendAt: DateTime.now().add(
        Duration(seconds: data['resendAfter'] as int),
      ),
    );
  }

  Future<TokenPair> _session(String path, Map<String, String> body) async =>
      TokenPair.fromJson({...?await _post(path, body), 'version': 1});

  Future<Map<String, dynamic>?> _post(
    String path,
    Map<String, String> body,
  ) async {
    try {
      final response = await _dio.post<dynamic>(path, data: body);
      final data = response.data;
      return data is Map<String, dynamic> ? data : null;
    } on DioException catch (error) {
      throw AuthFailure.of(error);
    }
  }
}
