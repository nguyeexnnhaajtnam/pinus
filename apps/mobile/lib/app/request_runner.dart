import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pinus_mobile/core/auth/auth_failure.dart';

String describeRequestError(Object error) => switch (error) {
  AuthFailure(:final message) => message,
  DioException(response: final response) => switch (response?.statusCode) {
    401 => 'Credentials or session expired.',
    404 => 'The invitation or Space is no longer available.',
    409 => 'The Space or invitation has changed. Refresh and try again.',
    422 => 'Check the value and try again.',
    429 => 'Too many attempts. Wait a few minutes and try again.',
    _ => 'Could not reach Pinus. Try again.',
  },
  _ => 'Could not complete the request. Try again.',
};

/// Tracks one in-flight request and its failure message for a screen.
mixin RequestRunner<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  bool busy = false;
  String? error;

  Future<void> run(Future<void> Function() action) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await action();
    } catch (failure) {
      if (mounted) setState(() => error = describeRequestError(failure));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<bool> confirm(
    String message, {
    String action = 'Confirm',
    ButtonStyle? style,
  }) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              style: style,
              onPressed: () => Navigator.pop(context, true),
              child: Text(action),
            ),
          ],
        ),
      ) ??
      false;
}
