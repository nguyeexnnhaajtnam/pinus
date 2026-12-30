import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pinus_mobile/app/home_screen.dart';
import 'package:pinus_mobile/features/auth/application/code_request_controller.dart';
import 'package:pinus_mobile/features/auth/code_screens.dart';
import 'package:pinus_mobile/features/auth/domain/code_request.dart';
import 'package:pinus_mobile/features/auth/email_screens.dart';
import 'package:pinus_mobile/features/settings/settings_screen.dart';
import 'package:pinus_mobile/features/space/space_state.dart';

/// The page a visitor must see instead of [location], or null to stay.
///
/// `/` itself chooses between welcome, pairing, and Home. The server checks
/// every request separately, so this only decides what to show.
String? guard(
  String location, {
  required bool signedIn,
  required CodeRequest? request,
}) {
  final pending = switch (request?.purpose) {
    CodePurpose.verify => '/verify',
    CodePurpose.reset => '/reset-password',
    null => null,
  };
  final target = switch (location) {
    '/settings' => signedIn ? location : '/',
    '/verify' ||
    '/reset-password' => !signedIn && location == pending ? location : '/',
    '/' => signedIn ? location : pending ?? location,
    _ => signedIn ? '/' : location,
  };
  return target == location ? null : target;
}

final routerProvider = Provider<GoRouter>((ref) {
  final changes = ValueNotifier(0);
  ref.listen(signedInProvider, (_, _) => changes.value++);
  ref.listen(codeRequestProvider, (_, _) => changes.value++);
  final router = GoRouter(
    refreshListenable: changes,
    redirect: (context, state) => guard(
      state.matchedLocation,
      signedIn: ref.read(signedInProvider),
      request: ref.read(codeRequestProvider).value,
    ),
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => const HomeScreen(),
        routes: [
          for (final (path, screen) in const [
            ('settings', SettingsScreen()),
            ('register', RegisterScreen()),
            ('sign-in', SignInScreen()),
            ('forgot-password', ForgotPasswordScreen()),
            ('verify', VerifyEmailScreen()),
            ('reset-password', ResetPasswordScreen()),
          ])
            GoRoute(path: path, builder: (context, state) => screen),
        ],
      ),
    ],
  );
  ref.onDispose(router.dispose);
  ref.onDispose(changes.dispose);
  return router;
});
