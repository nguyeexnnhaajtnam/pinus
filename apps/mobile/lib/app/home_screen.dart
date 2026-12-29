import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pinus_mobile/app/request_runner.dart';
import 'package:pinus_mobile/app/widgets.dart';
import 'package:pinus_mobile/core/auth/auth_controller.dart';
import 'package:pinus_mobile/core/auth/auth_state.dart';
import 'package:pinus_mobile/features/auth/sign_in_screen.dart';
import 'package:pinus_mobile/features/content/composer.dart';
import 'package:pinus_mobile/features/map/map_view.dart';
import 'package:pinus_mobile/features/space/onboarding_screen.dart';
import 'package:pinus_mobile/features/space/space_state.dart';
import 'package:pinus_mobile/features/space/space_view.dart';

/// Routes between sign-in, onboarding, and the two primary views.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final initializing = ref.watch(
      authenticationControllerProvider.select(
        (state) => state is AuthenticationInitializing,
      ),
    );
    if (initializing) return const _Loading();
    if (!ref.watch(signedInProvider)) return const SignInScreen();
    final state = ref.watch(spaceProvider);
    return state.when(
      // A failed refresh keeps the Space that is already open.
      skipError: state.value != null,
      loading: () => const _Loading(),
      error: (error, _) => Scaffold(
        body: Center(
          child: StatusView(
            icon: Icons.cloud_off_outlined,
            title: 'Your Space could not be opened',
            message: describeRequestError(error),
            onRetry: () => ref.invalidate(spaceProvider),
          ),
        ),
      ),
      data: (space) => space == null
          ? const OnboardingScreen()
          : _Shell(space, key: ValueKey(space.id)),
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) => const Scaffold(
    body: Center(
      child: CircularProgressIndicator(semanticsLabel: 'Opening Pinus'),
    ),
  );
}

class _Shell extends StatefulWidget {
  const _Shell(this.space, {super.key});
  final Space space;

  @override
  State<_Shell> createState() => _ShellState();
}

class _ShellState extends State<_Shell> {
  int _index = 1;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        'Pinus',
        style: TextStyle(
          color: Theme.of(context).colorScheme.primary,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.5,
        ),
      ),
      actions: [
        MemberAvatars(widget.space.memberCount),
        IconButton(
          tooltip: 'Settings',
          icon: const Icon(Icons.settings_outlined),
          onPressed: () => context.go('/settings'),
        ),
        const SizedBox(width: 4),
      ],
    ),
    // Both views stay mounted so switching keeps their position.
    body: IndexedStack(
      index: _index,
      children: [MapView(widget.space.id), SpaceView(widget.space)],
    ),
    floatingActionButton: FloatingActionButton(
      tooltip: 'New memory',
      onPressed: () => showComposer(context, widget.space.id),
      child: const Icon(Icons.add),
    ),
    bottomNavigationBar: DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: Theme.of(context).dividerColor)),
      ),
      child: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (index) => setState(() => _index = index),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.map_outlined),
            selectedIcon: Icon(Icons.map),
            label: 'Map',
          ),
          NavigationDestination(
            icon: Icon(Icons.photo_library_outlined),
            selectedIcon: Icon(Icons.photo_library),
            label: 'Space',
          ),
        ],
      ),
    ),
  );
}
