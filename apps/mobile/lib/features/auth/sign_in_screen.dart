import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pinus_mobile/app/request_runner.dart';
import 'package:pinus_mobile/app/widgets.dart';
import 'package:pinus_mobile/core/auth/auth_controller.dart';
import 'package:pinus_mobile/core/auth/token_pair.dart';
import 'package:pinus_mobile/core/network/dio_provider.dart';

class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({
    super.key,
    this.developmentSignIn = const bool.fromEnvironment('PINUS_DEV_SIGN_IN'),
  });
  final bool developmentSignIn;

  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen>
    with RequestRunner {
  final _credential = TextEditingController();

  @override
  void dispose() {
    _credential.dispose();
    super.dispose();
  }

  Future<void> _login() async {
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
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Pinus',
                  style: theme.textTheme.displaySmall?.copyWith(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -1,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'A private place for the memories two people share.',
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 32),
                if (!widget.developmentSignIn)
                  const Text('Sign-in is unavailable in this build.')
                else ...[
                  TextField(
                    controller: _credential,
                    enabled: !busy,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'Development credential',
                    ),
                  ),
                  if (error case final error?) InlineError(error),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: busy ? null : () => run(_login),
                    child: const Text('Development sign-in'),
                  ),
                  if (busy) const LinearProgressIndicator(),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
