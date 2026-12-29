import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pinus_mobile/app/appearance.dart';
import 'package:pinus_mobile/app/cherry_milk.dart';
import 'package:pinus_mobile/app/request_runner.dart';
import 'package:pinus_mobile/app/widgets.dart';
import 'package:pinus_mobile/core/auth/auth_controller.dart';
import 'package:pinus_mobile/core/network/dio_provider.dart';
import 'package:pinus_mobile/features/space/space_state.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen>
    with RequestRunner {
  Future<void> _leave(Space space) async {
    final accepted = await confirm(
      'Leave this Space? Shared memories will stay in the Space.',
      action: 'Leave',
      style: CherryMilk.destructive(context),
    );
    if (!accepted || !mounted) return;
    await run(() async {
      await ref
          .read(authenticatedDioProvider)
          .post<void>('/spaces/${space.id}/leave');
      if (!mounted) return;
      ref.invalidate(spaceProvider);
      context.go('/');
    });
  }

  Future<void> _signOut() async {
    final controller = ref.read(authenticationControllerProvider.notifier);
    await ref.read(authenticatedDioProvider).post<void>('/auth/sign-out');
    await controller.clear();
    if (mounted) context.go('/');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final signedIn = ref.watch(signedInProvider);
    final space = ref.watch(spaceProvider).value;
    Widget heading(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Text(
        text,
        style: theme.textTheme.titleSmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: SafeArea(
        child: ListView(
          children: [
            heading('Appearance'),
            RadioGroup<ThemeMode>(
              groupValue: ref.watch(appearanceProvider),
              onChanged: (mode) {
                if (mode != null) {
                  ref.read(appearanceProvider.notifier).select(mode);
                }
              },
              child: const Column(
                children: [
                  RadioListTile(
                    value: ThemeMode.system,
                    title: Text('Use device setting'),
                  ),
                  RadioListTile(value: ThemeMode.light, title: Text('Light')),
                  RadioListTile(value: ThemeMode.dark, title: Text('Dark')),
                ],
              ),
            ),
            if (space != null) ...[
              const Divider(),
              heading('Space'),
              ListTile(
                title: const Text('Members'),
                trailing: Text(
                  '${space.memberCount} of 2',
                  style: theme.textTheme.bodyMedium,
                ),
              ),
              _action(
                'Leave Space',
                Icons.logout,
                () => _leave(space),
                style: CherryMilk.destructive(context),
              ),
            ],
            if (signedIn) ...[
              const Divider(),
              heading('Account'),
              _action('Sign out', Icons.person_outline, () => run(_signOut)),
            ],
            if (error case final error?)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: InlineError(error),
              ),
            if (busy) const LinearProgressIndicator(),
          ],
        ),
      ),
    );
  }

  Widget _action(
    String label,
    IconData icon,
    VoidCallback action, {
    ButtonStyle? style,
  }) => Align(
    alignment: Alignment.centerLeft,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: TextButton.icon(
        style: style,
        onPressed: busy ? null : action,
        icon: Icon(icon),
        label: Text(label),
      ),
    ),
  );
}
