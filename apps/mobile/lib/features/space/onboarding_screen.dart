import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pinus_mobile/app/request_runner.dart';
import 'package:pinus_mobile/app/widgets.dart';
import 'package:pinus_mobile/core/network/dio_provider.dart';
import 'package:pinus_mobile/features/space/space_state.dart';

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen>
    with RequestRunner {
  final _invitation = TextEditingController();

  @override
  void dispose() {
    _invitation.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    await ref.read(authenticatedDioProvider).post<void>('/spaces');
    if (mounted) ref.invalidate(spaceProvider);
  }

  Future<void> _accept() async {
    await ref
        .read(authenticatedDioProvider)
        .post<void>(
          '/invitations/accept',
          data: {'token': _invitation.text.trim()},
        );
    if (!mounted) return;
    _invitation.clear();
    ref.invalidate(spaceProvider);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final secondary = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Scaffold(
      appBar: AppBar(
        actions: [
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => context.go('/settings'),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          children: [
            Text('Start your Space', style: theme.textTheme.headlineSmall),
            const SizedBox(height: 8),
            Text(
              'A Space holds the photos, notes, and places you share with one '
              'other person. Only the two of you can see it.',
              style: secondary,
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: busy ? null : () => run(_create),
              child: const Text('Create Space'),
            ),
            const SizedBox(height: 32),
            const Divider(height: 1),
            const SizedBox(height: 24),
            Text('Have an invitation?', style: theme.textTheme.titleMedium),
            const SizedBox(height: 12),
            TextField(
              controller: _invitation,
              enabled: !busy,
              autocorrect: false,
              decoration: const InputDecoration(labelText: 'Invitation code'),
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: busy ? null : () => run(_accept),
              child: const Text('Accept invitation'),
            ),
            if (error case final error?) InlineError(error),
            if (busy)
              const Padding(
                padding: EdgeInsets.only(top: 16),
                child: LinearProgressIndicator(),
              ),
          ],
        ),
      ),
    );
  }
}
