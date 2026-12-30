import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pinus_mobile/app/appearance.dart';
import 'package:pinus_mobile/app/cherry_milk.dart';
import 'package:pinus_mobile/app/request_runner.dart';
import 'package:pinus_mobile/app/squircle.dart';
import 'package:pinus_mobile/app/widgets.dart';
import 'package:pinus_mobile/core/auth/auth_controller.dart';
import 'package:pinus_mobile/core/network/dio_provider.dart';
import 'package:pinus_mobile/features/auth/auth_form.dart';
import 'package:pinus_mobile/features/space/space_state.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen>
    with RequestRunner {
  Future<void> _requestUnpair(String id) async {
    final accepted = await confirm(
      'Request to unpair? Your Space stays open until your partner approves.',
      action: 'Request',
      style: CherryMilk.destructive(context),
    );
    if (!accepted || !mounted) return;
    await run(() async {
      await ref
          .read(authenticatedDioProvider)
          .post<void>('/pairing/$id/unpair');
      if (!mounted) return;
      ref.invalidate(pairingProvider);
    });
  }

  Future<void> _signOut() async {
    final controller = ref.read(authenticationControllerProvider.notifier);
    await ref.read(authenticatedDioProvider).post<void>('/auth/sign-out');
    await controller.clear();
    if (mounted) context.go('/');
  }

  Future<void> _resolveUnpair(String pair, String request, String action) =>
      run(() async {
        if (action == 'approve' &&
            !await confirm(
              'Confirm unpairing? Both members will lose access to this Space.',
              action: 'Unpair',
              style: CherryMilk.destructive(context),
            )) {
          return;
        }
        if (!mounted) return;
        await ref
            .read(authenticatedDioProvider)
            .post<void>('/pairing/$pair/unpair/$request/$action');
        if (!mounted) return;
        ref.invalidate(pairingProvider);
        if (action == 'approve') context.go('/');
      });

  @override
  Widget build(BuildContext context) => Theme(
    data: CherryMilk.authentication(Theme.of(context)),
    child: Builder(
      builder: (context) => Scaffold(
        body: SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                children: _sections(context),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  List<Widget> _sections(BuildContext context) {
    final space = ref.watch(spaceProvider).value;
    final pair = ref.watch(pairingProvider).value ?? {};
    final id = pair['id'];
    final request = pair['unpair_id'];
    final mine = pair['requested_by_me'] == true;
    final name = ref.watch(displayNameProvider).value;
    return [
      const Row(
        children: [
          RoundBackButton(),
          Expanded(child: AuthHeading('Settings')),
          // Balances the back button so the title stays centered.
          SizedBox(width: 48),
        ],
      ),
      const SizedBox(height: 28),
      if (name != null && name.isNotEmpty) ...[
        _Profile(name),
        const SizedBox(height: 12),
      ],
      const _Heading('Appearance'),
      const _AppearancePicker(),
      if (space != null) ...[
        const _Heading('Space'),
        _Card([
          _Row(
            icon: Icons.people_outline_rounded,
            label: 'Members',
            value: '${space.memberCount} of 2',
          ),
          if (id is String && request == null)
            _Row(
              icon: Icons.link_off_rounded,
              label: 'Request to unpair',
              destructive: true,
              onTap: busy ? null : () => _requestUnpair(id),
            )
          else if (id is String && request is String) ...[
            _Row(
              icon: Icons.hourglass_empty_rounded,
              label: mine
                  ? 'Waiting for your partner to approve unpairing.'
                  : 'Your partner requested to unpair.',
            ),
            for (final (action, label) in [
              if (mine)
                ('cancel', 'Cancel request')
              else ...[
                ('reject', 'Reject'),
                ('approve', 'Approve unpairing'),
              ],
            ])
              _Row(
                icon: action == 'approve'
                    ? Icons.link_off_rounded
                    : Icons.close_rounded,
                label: label,
                destructive: action == 'approve',
                onTap: busy ? null : () => _resolveUnpair(id, request, action),
              ),
          ],
        ]),
      ],
      if (ref.watch(signedInProvider)) ...[
        const _Heading('Account'),
        _Card([
          _Row(
            icon: Icons.logout_rounded,
            label: 'Sign out',
            onTap: busy ? null : () => run(_signOut),
          ),
        ]),
      ],
      if (error case final error?) InlineError(error),
      if (busy)
        const Padding(
          padding: EdgeInsets.only(top: 24),
          child: Center(
            child: CircularProgressIndicator(semanticsLabel: 'Please wait'),
          ),
        ),
    ];
  }
}

/// The person's initial on a tile, above their name.
class _Profile extends StatelessWidget {
  const _Profile(this.name);
  final String name;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      ExcludeSemantics(
        child: SquircleClip(
          child: DecoratedBox(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: CherryMilk.avatarFill,
              ),
            ),
            child: SizedBox.square(
              dimension: 84,
              child: Center(
                child: Text(
                  name.characters.first.toUpperCase(),
                  textScaler: TextScaler.noScaling,
                  style: const TextStyle(
                    fontSize: 36,
                    fontWeight: FontWeight.w700,
                    color: CherryMilk.googleText,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
      const SizedBox(height: 14),
      Text(
        name,
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.titleLarge?.copyWith(
          fontWeight: FontWeight.w700,
          color: CherryMilk.brandText(context),
        ),
      ),
    ],
  );
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 24, 16, 10),
    child: Semantics(
      header: true,
      child: Text(
        text,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
          letterSpacing: 0,
        ),
      ),
    ),
  );
}

/// Rows on one rounded surface, split by thin lines.
class _Card extends StatelessWidget {
  const _Card(this.rows);
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) => Material(
    color: CherryMilk.panel(context),
    borderRadius: BorderRadius.circular(20),
    clipBehavior: Clip.antiAlias,
    child: Column(
      children: [
        for (final (index, row) in rows.indexed) ...[
          if (index > 0) const Divider(height: 1, indent: 52),
          row,
        ],
      ],
    ),
  );
}

class _Row extends StatelessWidget {
  const _Row({
    required this.icon,
    required this.label,
    this.value,
    this.destructive = false,
    this.onTap,
  });
  final IconData icon;
  final String label;
  final String? value;
  final bool destructive;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = destructive
        ? theme.colorScheme.error
        : theme.colorScheme.onSurface;
    return MergeSemantics(
      child: Semantics(
        button: onTap != null,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  Icon(icon, size: 22, color: color),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      label,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: color,
                        fontWeight: FontWeight.w500,
                        letterSpacing: 0,
                      ),
                    ),
                  ),
                  if (value case final value?)
                    Text(
                      value,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AppearancePicker extends ConsumerWidget {
  const _AppearancePicker();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(appearanceProvider);
    return Row(
      children: [
        for (final (index, (mode, label, icon)) in const [
          (ThemeMode.system, 'System', Icons.smartphone_rounded),
          (ThemeMode.light, 'Light', Icons.light_mode_outlined),
          (ThemeMode.dark, 'Dark', Icons.dark_mode_outlined),
        ].indexed) ...[
          if (index > 0) const SizedBox(width: 10),
          Expanded(
            child: _AppearanceTile(
              label: label,
              icon: icon,
              selected: mode == current,
              onTap: () => ref.read(appearanceProvider.notifier).select(mode),
            ),
          ),
        ],
      ],
    );
  }
}

class _AppearanceTile extends StatelessWidget {
  const _AppearanceTile({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final color = selected ? colors.primary : colors.onSurfaceVariant;
    return MergeSemantics(
      child: Semantics(
        inMutuallyExclusiveGroup: true,
        checked: selected,
        child: Material(
          color: CherryMilk.panel(context),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(
              color: selected ? colors.primary : Colors.transparent,
              width: 2,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 18),
              child: Column(
                children: [
                  Icon(icon, size: 26, color: color),
                  const SizedBox(height: 10),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: selected ? colors.onSurface : color,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
