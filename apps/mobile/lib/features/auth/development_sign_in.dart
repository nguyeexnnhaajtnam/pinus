import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pinus_mobile/app/request_runner.dart';
import 'package:pinus_mobile/app/widgets.dart';
import 'package:pinus_mobile/core/auth/auth_controller.dart';
import 'package:pinus_mobile/core/auth/token_pair.dart';
import 'package:pinus_mobile/core/network/dio_provider.dart';

/// Requires the PINUS_DEV_SIGN_IN build define and is never on in release.
final developmentSignInProvider = Provider<bool>(
  (ref) => !kReleaseMode && const bool.fromEnvironment('PINUS_DEV_SIGN_IN'),
);

Future<void> showDevelopmentSignIn(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => const _DevelopmentSignIn(),
    );

class _DevelopmentSignIn extends ConsumerStatefulWidget {
  const _DevelopmentSignIn();

  @override
  ConsumerState<_DevelopmentSignIn> createState() => _DevelopmentSignInState();
}

class _DevelopmentSignInState extends ConsumerState<_DevelopmentSignIn>
    with RequestRunner {
  final _credential = TextEditingController();

  @override
  void dispose() {
    _credential.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    final response = await ref
        .read(dioProvider)
        .post<Map<String, dynamic>>(
          '/auth/dev/sign-in',
          data: {'credential': _credential.text.trim()},
        );
    if (!mounted) return;
    _credential.clear();
    await ref
        .read(authenticationControllerProvider.notifier)
        .authenticate(TokenPair.fromJson(response.data!));
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        24,
        0,
        24,
        24 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Development sign-in', style: theme.textTheme.headlineSmall),
          const SizedBox(height: 4),
          Text(
            'For test accounts on a development server.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _credential,
            enabled: !busy,
            autofocus: true,
            obscureText: true,
            autocorrect: false,
            enableSuggestions: false,
            decoration: const InputDecoration(
              labelText: 'Development credential',
            ),
            onSubmitted: (_) => run(_signIn),
          ),
          if (error case final error?) InlineError(error),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: busy ? null : () => run(_signIn),
            child: Text(busy ? 'Signing in…' : 'Sign in'),
          ),
        ],
      ),
    );
  }
}
