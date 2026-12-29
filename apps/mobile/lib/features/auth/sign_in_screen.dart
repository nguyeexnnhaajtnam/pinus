import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pinus_mobile/app/request_runner.dart';
import 'package:pinus_mobile/app/widgets.dart';
import 'package:pinus_mobile/core/auth/auth_controller.dart';
import 'package:pinus_mobile/core/auth/token_pair.dart';
import 'package:pinus_mobile/core/network/dio_provider.dart';
import 'package:pinus_mobile/features/auth/application/social_login_controller.dart';
import 'package:pinus_mobile/features/auth/domain/social_login.dart';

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
    final social = ref.watch(socialLoginControllerProvider);
    final locked = busy || social.loading;
    Widget provider(SocialLoginProvider provider, String label) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: OutlinedButton(
        onPressed: locked
            ? null
            : () => ref
                  .read(socialLoginControllerProvider.notifier)
                  .login(provider),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (social.loadingProvider == provider) ...[
              const SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  semanticsLabel: 'Signing in',
                ),
              ),
              const SizedBox(width: 12),
            ],
            Text(label),
          ],
        ),
      ),
    );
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
                if (social.googleAvailable)
                  provider(SocialLoginProvider.google, 'Continue with Google'),
                if (social.appleAvailable)
                  provider(SocialLoginProvider.apple, 'Continue with Apple'),
                if (social.errorMessage case final message?)
                  InlineError(message),
                if (!widget.developmentSignIn &&
                    !social.googleAvailable &&
                    !social.appleAvailable)
                  const Text('Sign-in is unavailable in this build.'),
                if (widget.developmentSignIn) ...[
                  if (social.googleAvailable || social.appleAvailable)
                    const Divider(height: 32),
                  TextField(
                    controller: _credential,
                    enabled: !locked,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'Development credential',
                    ),
                  ),
                  if (error case final error?) InlineError(error),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: locked ? null : () => run(_login),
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
