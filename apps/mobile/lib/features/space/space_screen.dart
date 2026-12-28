import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pinus_mobile/core/auth/auth_controller.dart';
import 'package:pinus_mobile/core/auth/auth_state.dart';
import 'package:pinus_mobile/core/auth/token_pair.dart';
import 'package:pinus_mobile/core/network/dio_provider.dart';

final _spaceProvider = FutureProvider.autoDispose<_Space?>((ref) async {
  final state = ref.watch(authenticationControllerProvider);
  if (state is! Authenticated && state is! AuthenticationRefreshFailure) {
    return null;
  }
  final dio = ref.watch(authenticatedDioProvider);
  final response = await dio.get<Map<String, dynamic>>('/spaces/current');
  final id = response.data?['id'] as String?;
  if (id == null) return null;
  final members = await dio.get<List<dynamic>>('/spaces/$id/members');
  return _Space(id, members.data!.length, response.data!['can_invite'] == true);
});

class _Space {
  const _Space(this.id, this.memberCount, this.canInvite);

  final String id;
  final int memberCount;
  final bool canInvite;
}

class SpaceScreen extends ConsumerStatefulWidget {
  const SpaceScreen({super.key});

  @override
  ConsumerState<SpaceScreen> createState() => _SpaceScreenState();
}

class _SpaceScreenState extends ConsumerState<SpaceScreen> {
  final _credential = TextEditingController();
  final _invitation = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _credential.dispose();
    _invitation.dispose();
    super.dispose();
  }

  String _describe(Object error) => switch (error) {
    DioException(response: final response) => switch (response?.statusCode) {
      401 => 'Credentials or session expired.',
      404 => 'The invitation or Space is no longer available.',
      409 => 'The Space or invitation has changed. Refresh and try again.',
      422 => 'Check the value and try again.',
      _ => 'Could not reach Pinus. Try again.',
    },
    _ => 'Could not complete the request. Try again.',
  };

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      if (mounted) ref.invalidate(_spaceProvider);
    } catch (error) {
      if (mounted) setState(() => _error = _describe(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _login() async {
    final response = await ref
        .read(dioProvider)
        .post<Map<String, dynamic>>(
          '/auth/dev/sign-in',
          data: {'credential': _credential.text.trim()},
        );
    _credential.clear();
    if (!mounted) return;
    await ref
        .read(authenticationControllerProvider.notifier)
        .authenticate(TokenPair.fromJson(response.data!));
  }

  Future<void> _share(_Space space) async {
    final dio = ref.read(authenticatedDioProvider);
    final pending = await dio.get<Map<String, dynamic>>(
      '/spaces/${space.id}/invitation',
    );
    final pendingId = pending.data?['id'] as String?;
    if (pendingId != null) {
      if (!mounted) return;
      final replace = await _confirm(
        'Revoke the existing invitation and make a new one?',
      );
      if (!replace) return;
      await dio.delete<void>('/spaces/${space.id}/invitations/$pendingId');
    }
    final response = await dio.post<Map<String, dynamic>>(
      '/spaces/${space.id}/invitations',
    );
    await Clipboard.setData(
      ClipboardData(text: response.data!['token'] as String),
    );
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Invitation copied. It expires in 15 minutes.'),
        ),
      );
    }
  }

  Future<bool> _confirm(String message) async =>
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
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Confirm'),
            ),
          ],
        ),
      ) ??
      false;

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authenticationControllerProvider);
    final signedIn =
        auth is Authenticated || auth is AuthenticationRefreshFailure;
    final dio = ref.watch(authenticatedDioProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Space'),
        actions: [
          if (signedIn)
            TextButton(
              onPressed: _busy
                  ? null
                  : () => _run(() async {
                      final controller = ref.read(
                        authenticationControllerProvider.notifier,
                      );
                      await dio.post<void>('/auth/sign-out');
                      await controller.clear();
                    }),
              child: const Text('Sign out'),
            ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            if (_busy) const LinearProgressIndicator(),
            if (_error case final error?) Text(error),
            if (auth is AuthenticationInitializing)
              const LinearProgressIndicator()
            else if (!signedIn)
              ..._signIn()
            else
              ...ref
                  .watch(_spaceProvider)
                  .when(
                    loading: () => [const LinearProgressIndicator()],
                    error: (error, _) => [
                      Text(_describe(error)),
                      TextButton(
                        onPressed: () => ref.invalidate(_spaceProvider),
                        child: const Text('Retry'),
                      ),
                    ],
                    data: (space) => _spaceActions(dio, space),
                  ),
          ],
        ),
      ),
    );
  }

  List<Widget> _signIn() {
    if (!const bool.fromEnvironment('PINUS_DEV_SIGN_IN')) {
      return [const Text('Sign-in is unavailable in this build.')];
    }
    return [
      TextField(
        controller: _credential,
        obscureText: true,
        decoration: const InputDecoration(labelText: 'Development credential'),
      ),
      FilledButton(
        onPressed: _busy ? null : () => _run(_login),
        child: const Text('Development sign-in'),
      ),
    ];
  }

  List<Widget> _spaceActions(Dio dio, _Space? space) {
    if (space == null) {
      return [
        FilledButton(
          onPressed: _busy
              ? null
              : () => _run(() async {
                  await dio.post<void>('/spaces');
                }),
          child: const Text('Create Space'),
        ),
        TextField(
          controller: _invitation,
          decoration: const InputDecoration(labelText: 'Invitation code'),
        ),
        OutlinedButton(
          onPressed: _busy
              ? null
              : () => _run(() async {
                  await dio.post<void>(
                    '/invitations/accept',
                    data: {'token': _invitation.text.trim()},
                  );
                  _invitation.clear();
                }),
          child: const Text('Accept invitation'),
        ),
      ];
    }
    return [
      Text(space.memberCount == 2 ? 'Shared Space' : 'One active member'),
      if (space.canInvite)
        FilledButton(
          onPressed: _busy ? null : () => _run(() => _share(space)),
          child: const Text('Copy invitation'),
        ),
      TextButton(
        onPressed: _busy
            ? null
            : () => _run(() async {
                if (await _confirm(
                  'Leave this Space? Shared memories will stay in the Space.',
                )) {
                  await dio.post<void>('/spaces/${space.id}/leave');
                }
              }),
        child: const Text('Leave Space'),
      ),
    ];
  }
}
