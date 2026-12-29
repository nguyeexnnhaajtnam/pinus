import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pinus_mobile/app/widgets.dart';
import 'package:pinus_mobile/features/auth/application/social_login_controller.dart';
import 'package:pinus_mobile/features/auth/development_sign_in.dart';
import 'package:pinus_mobile/features/auth/domain/social_login.dart';
import 'package:pinus_mobile/features/auth/sign_in_art.dart';

class SignInScreen extends ConsumerWidget {
  const SignInScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    // The constant lets release builds drop the development form entirely.
    final development = !kReleaseMode && ref.watch(developmentSignInProvider);
    return Scaffold(
      // Only the development sheet has a keyboard, and it moves by itself.
      resizeToAvoidBottomInset: false,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: 440,
                  minHeight: constraints.maxHeight,
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 20, 24, 8),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            'Pinus',
                            style: theme.textTheme.displayMedium?.copyWith(
                              color: theme.colorScheme.primary,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -2,
                            ),
                          ),
                          if (development)
                            TextButton(
                              style: TextButton.styleFrom(
                                foregroundColor:
                                    theme.colorScheme.onSurfaceVariant,
                              ),
                              onPressed: () => showDevelopmentSignIn(context),
                              child: const Text('Dev sign-in'),
                            ),
                        ],
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 24),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: SignInArt(
                            width: min(
                              min(constraints.maxWidth, 440) - 48,
                              constraints.maxHeight * 0.45,
                            ),
                          ),
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Semantics(
                            header: true,
                            child: Text(
                              'Life, together.',
                              style: theme.textTheme.headlineLarge?.copyWith(
                                fontWeight: FontWeight.w600,
                                letterSpacing: -1,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Every little moment, in one private space.',
                            style: theme.textTheme.bodyLarge?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                              letterSpacing: 0,
                            ),
                          ),
                          const SizedBox(height: 32),
                          _Providers(showUnavailable: development),
                          const SizedBox(height: 8),
                          const _LegalLinks(),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Providers extends ConsumerWidget {
  const _Providers({required this.showUnavailable});

  /// Keeps an unavailable provider visible beside an available one.
  final bool showUnavailable;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final social = ref.watch(socialLoginControllerProvider);
    final providers = [
      (SocialLoginProvider.google, 'Google', social.googleAvailable),
      (SocialLoginProvider.apple, 'Apple', social.appleAvailable),
    ];
    final unavailable = [
      for (final (_, name, available) in providers)
        if (!available) name,
    ];
    final showAll = showUnavailable || unavailable.length == providers.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (social.errorMessage case final message?) InlineError(message),
        for (final (provider, name, available) in providers)
          if (available || showAll)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  backgroundColor: theme.colorScheme.surface,
                  minimumSize: const Size(48, 52),
                  side: available
                      ? null
                      : BorderSide(color: theme.colorScheme.outlineVariant),
                ),
                onPressed: !available || social.loading
                    ? null
                    : () => ref
                          .read(socialLoginControllerProvider.notifier)
                          .login(provider),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SizedBox.square(
                      dimension: 20,
                      child: social.loadingProvider == provider
                          ? const CircularProgressIndicator(
                              strokeWidth: 2,
                              semanticsLabel: 'Signing in',
                            )
                          : provider == SocialLoginProvider.google
                          ? GoogleMark(enabled: available && !social.loading)
                          : const Icon(Icons.apple, size: 22),
                    ),
                    const SizedBox(width: 12),
                    Flexible(child: Text('Continue with $name')),
                  ],
                ),
              ),
            ),
        if (social.checked && showAll && unavailable.isNotEmpty)
          Text(
            '${unavailable.join(' and ')} sign-in '
            '${unavailable.length > 1 ? 'are' : 'is'} '
            'unavailable in this build.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall,
          ),
      ],
    );
  }
}

/// Neither document exists yet, so the links say so instead of implying that
/// the user has agreed to something.
class _LegalLinks extends StatelessWidget {
  const _LegalLinks();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget link(String name) => TextButton(
      style: TextButton.styleFrom(
        foregroundColor: theme.colorScheme.onSurfaceVariant,
        textStyle: theme.textTheme.bodySmall,
      ),
      onPressed: () => showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(name),
          content: const Text('This document has not been published yet.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
          ],
        ),
      ),
      child: Text(name),
    );
    return Wrap(
      alignment: WrapAlignment.center,
      children: [link('Terms of Service'), link('Privacy Policy')],
    );
  }
}
