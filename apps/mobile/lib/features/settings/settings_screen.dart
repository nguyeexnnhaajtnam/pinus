import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pinus_mobile/app/appearance.dart';
import 'package:pinus_mobile/app/cherry_milk.dart';
import 'package:pinus_mobile/app/request_runner.dart';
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
      context,
      'Request to unpair?',
      message:
          'Your Space closes when your partner approves. Without an answer, '
          'you can leave on your own after 14 days.',
      action: 'Send request',
      destructive: true,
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

  Future<void> _deleteAccount() async {
    final accepted = await confirm(
      context,
      'Delete your account?',
      message:
          'You will be signed out. Sign in within 30 days to keep it. After '
          'that, your name and sign-in details are erased for good. Shared '
          'memories stay with your partner.',
      action: 'Delete account',
      destructive: true,
    );
    if (!accepted || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final dates = MaterialLocalizations.of(context);
    await run(() async {
      final controller = ref.read(authenticationControllerProvider.notifier);
      final reply = await ref
          .read(authenticatedDioProvider)
          .delete<Map<String, dynamic>>('/auth/account');
      final after = DateTime.parse(reply.data!['eraseAfter'] as String);
      await controller.clear();
      if (mounted) context.go('/');
      messenger.showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 10),
          content: Text(
            'Your account will be deleted on '
            '${dates.formatShortDate(after.toLocal())}. '
            'Sign in before then to keep it.',
          ),
        ),
      );
    });
  }

  /// Cancels a request, or closes the Space for both after asking, when there
  /// is a [warning].
  Future<void> _resolveUnpair(
    String pair,
    String path, {
    String? warning,
  }) async {
    final approve = path.endsWith('approve');
    if (warning != null &&
        !await confirm(
          context,
          approve ? 'Confirm unpairing?' : 'Leave this Space?',
          message: warning,
          action: approve ? 'Unpair' : 'Leave',
          destructive: true,
        )) {
      return;
    }
    if (!mounted) return;
    await run(() async {
      await ref
          .read(authenticatedDioProvider)
          .post<void>('/pairing/$pair/$path');
      if (!mounted) return;
      ref.invalidate(pairingProvider);
      if (warning != null) context.go('/');
    });
  }

  List<Widget> _unpairing(BuildContext context, Map<String, dynamic> pair) {
    final id = pair['id'] as String;
    final request = pair['unpair_id'] as String?;
    Widget leave(String path, String warning) => _Row(
      icon: Icons.link_off_rounded,
      label: 'Leave Space',
      destructive: true,
      onTap: busy ? null : () => _resolveUnpair(id, path, warning: warning),
    );
    if (pair['partner_erased'] == true) {
      return [
        leave(
          'unpair',
          'Your partner deleted their account, so you will not be able to come '
              'back. Its memories are deleted 14 days later.',
        ),
      ];
    }
    if (request == null) {
      return [
        _Row(
          icon: Icons.link_off_rounded,
          label: 'Request to unpair',
          destructive: true,
          onTap: busy ? null : () => _requestUnpair(id),
        ),
      ];
    }
    final date = DateTime.parse(pair['can_leave_at'] as String).toLocal();
    final from = MaterialLocalizations.of(context).formatShortDate(date);
    final due = !date.isAfter(DateTime.now());
    if (pair['requested_by_me'] != true) {
      return [
        _Row(
          icon: Icons.hourglass_empty_rounded,
          label: due
              ? 'Your partner asked to unpair and can leave now.'
              : 'Your partner asked to unpair. They can leave from $from.',
        ),
        _Row(
          icon: Icons.link_off_rounded,
          label: 'Approve unpairing',
          destructive: true,
          onTap: busy
              ? null
              : () => _resolveUnpair(
                  id,
                  'unpair/$request/approve',
                  warning:
                      'Both of you will lose access to this Space. Its '
                      'memories are deleted 14 days later.',
                ),
        ),
      ];
    }
    return [
      _Row(
        icon: Icons.hourglass_empty_rounded,
        label: due
            ? 'Your partner has not approved. You can leave now.'
            : 'Waiting for your partner to approve. You can leave from $from.',
      ),
      if (due)
        leave(
          'unpair/$request/leave',
          'Both of you will lose access to it. Its memories are deleted 14 '
              'days later.',
        ),
      _Row(
        icon: Icons.close_rounded,
        label: 'Cancel request',
        onTap: busy ? null : () => _resolveUnpair(id, 'unpair/$request/cancel'),
      ),
    ];
  }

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
    final name = ref.watch(displayNameProvider).value;
    final members = space == null
        ? null
        : ref.watch(membersProvider(space.id)).value;
    return [
      Row(
        children: [
          const RoundBackButton(),
          // One word, which larger text would break in the middle.
          Expanded(
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.4,
              child: const AuthHeading('Settings'),
            ),
          ),
          // Balances the back button so the title stays centered.
          const SizedBox(width: 48),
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
            value: pair['partner_erased'] == true
                ? 'Only you'
                : members == null
                ? null
                : memberNames(members),
          ),
          if (pair['id'] is String) ..._unpairing(context, pair),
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
          _Row(
            icon: Icons.delete_outline_rounded,
            label: 'Delete account',
            destructive: true,
            onTap: busy ? null : _deleteAccount,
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
      PersonAvatar(name, size: 84),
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
                    // The value moves below the label when both do not fit.
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 12,
                      children: [
                        Text(
                          label,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            color: color,
                            fontWeight: FontWeight.w500,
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
