import 'package:dio/dio.dart';

/// A sign-in or account request that failed, with a message safe to show.
class AuthFailure implements Exception {
  const AuthFailure(this.message);

  factory AuthFailure.of(DioException error) {
    final data = error.response?.data;
    final detail = data is Map ? data['error'] : null;
    final code = detail is Map ? detail['code'] : null;
    return AuthFailure(switch ((error.response?.statusCode, code)) {
      (null, _) => 'Could not reach Pinus. Check your connection.',
      (_, 'invalid_code') => 'That code is wrong or has expired.',
      (_, 'account_conflict') =>
        'This email already has a Pinus account. Sign in with your password '
            'instead.',
      (_, 'email_rate_limited') =>
        'Too many codes were requested. Try again later.',
      (401, _) => 'The email or password is incorrect.',
      (404, _) => 'This sign-in method is unavailable right now.',
      (422, _) => 'Check the details and try again.',
      (429, _) => 'Too many attempts. Wait a few minutes and try again.',
      _ => 'Pinus had a problem. Try again.',
    });
  }

  final String message;
}
