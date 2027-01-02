import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pinus_mobile/app/cherry_milk.dart';
import 'package:pinus_mobile/app/pinus_logo.dart';
import 'package:pinus_mobile/app/request_runner.dart';
import 'package:pinus_mobile/app/shell_navigation.dart';
import 'package:pinus_mobile/app/widgets.dart';
import 'package:pinus_mobile/core/auth/auth_controller.dart';
import 'package:pinus_mobile/core/auth/auth_state.dart';
import 'package:pinus_mobile/features/auth/application/code_request_controller.dart';
import 'package:pinus_mobile/features/auth/auth_form.dart';
import 'package:pinus_mobile/features/auth/welcome_screen.dart';
import 'package:pinus_mobile/features/content/composer.dart';
import 'package:pinus_mobile/features/map/map_view.dart';
import 'package:pinus_mobile/features/space/onboarding_screen.dart';
import 'package:pinus_mobile/features/space/space_state.dart';
import 'package:pinus_mobile/features/space/space_view.dart';

/// Routes between sign-in, onboarding, and the two primary views.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen>
    with WidgetsBindingObserver {
  late final Timer _poll;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _poll = Timer.periodic(const Duration(seconds: 15), (_) {
      if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        _refresh();
      }
    });
  }

  void _refresh() {
    if (ref.read(signedInProvider)) ref.invalidate(pairingProvider);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  @override
  void dispose() {
    _poll.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(spaceProvider, (previous, next) {
      if (previous?.value != null &&
          (next.hasError || next.asData != null && next.value == null)) {
        PaintingBinding.instance.imageCache.clear();
        PaintingBinding.instance.imageCache.clearLiveImages();
        Navigator.of(context).popUntil((route) => route.isFirst);
        context.go('/');
      }
    });
    final initializing = ref.watch(
      authenticationControllerProvider.select(
        (state) => state is AuthenticationInitializing,
      ),
    );
    if (initializing || ref.watch(codeRequestProvider).isLoading) {
      return const _Loading();
    }
    if (!ref.watch(signedInProvider)) return const WelcomeScreen();
    final state = ref.watch(spaceProvider);
    // The regular check keeps the page, and what was typed on it, while it runs.
    // After signing in there is nothing to keep yet.
    final known = ref.watch(pairingProvider).value?.isNotEmpty ?? false;
    return state.when(
      skipLoadingOnReload: known,
      loading: () => const _Loading(),
      error: (error, _) => _Status(
        child: Center(
          // Large text can be taller than the screen.
          child: SingleChildScrollView(
            child: SafeArea(
              child: StatusView(
                icon: Icons.cloud_off_outlined,
                title: 'Your Space could not be opened',
                message: describeRequestError(error),
                onRetry: _refresh,
              ),
            ),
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
  Widget build(BuildContext context) => const _Status(
    child: Center(
      child: CircularProgressIndicator(semanticsLabel: 'Opening Pinus'),
    ),
  );
}

/// A whole page on the same background as the screens around it.
class _Status extends StatelessWidget {
  const _Status({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Theme(
    data: CherryMilk.authentication(Theme.of(context)),
    child: Scaffold(body: child),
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

  /// The map starts when it is first opened.
  bool _mapOpened = false;

  @override
  Widget build(BuildContext context) => Theme(
    data: CherryMilk.authentication(Theme.of(context)),
    child: Builder(
      builder: (themed) => Scaffold(
        extendBody: true,
        appBar: AppBar(
          toolbarHeight: 64,
          title: const PinusWordmark(width: 84),
          actions: [
            MemberAvatars(widget.space.id),
            const SizedBox(width: 12),
            IconButton(
              tooltip: 'Settings',
              style: roundButtonStyle(themed),
              icon: const Icon(Icons.settings_outlined),
              onPressed: () => context.go('/settings'),
            ),
            const SizedBox(width: 16),
          ],
        ),
        // Both views stay mounted so switching keeps their position.
        body: IndexedStack(
          index: _index,
          children: [
            if (_mapOpened)
              SafeArea(
                top: false,
                bottom: false,
                child: MapView(widget.space.id, active: _index == 0),
              )
            else
              const SizedBox.shrink(),
            SpaceView(widget.space),
          ],
        ),
        bottomNavigationBar: ShellNavigation(
          index: _index,
          onSelected: (index) => setState(() {
            _index = index;
            _mapOpened |= index == 0;
          }),
          onCreate: () => showComposer(context, widget.space.id),
        ),
      ),
    ),
  );
}
