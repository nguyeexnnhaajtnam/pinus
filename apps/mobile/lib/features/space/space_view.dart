import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pinus_mobile/app/request_runner.dart';
import 'package:pinus_mobile/app/widgets.dart';
import 'package:pinus_mobile/core/network/dio_provider.dart';
import 'package:pinus_mobile/features/content/content_api.dart';
import 'package:pinus_mobile/features/content/memory_feed.dart';
import 'package:pinus_mobile/features/space/space_state.dart';

class SpaceView extends ConsumerWidget {
  const SpaceView(this.space, {super.key});
  final Space space;

  @override
  Widget build(BuildContext context, WidgetRef ref) => RefreshIndicator(
    onRefresh: () async {
      ref.read(contentRevisionProvider.notifier).bump();
      ref.invalidate(invitationProvider(space.id));
      ref.invalidate(spaceProvider);
    },
    child: CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  space.memberCount == 2 ? 'Shared Space' : 'One active member',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                if (space.canInvite) ...[
                  const SizedBox(height: 16),
                  InvitationPanel(space.id),
                ],
              ],
            ),
          ),
        ),
        MemoryFeed(space: space.id),
      ],
    ),
  );
}

class InvitationPanel extends ConsumerStatefulWidget {
  const InvitationPanel(this.space, {super.key});
  final String space;

  @override
  ConsumerState<InvitationPanel> createState() => _InvitationPanelState();
}

class _InvitationPanelState extends ConsumerState<InvitationPanel>
    with RequestRunner {
  Future<void> _share() async {
    final dio = ref.read(authenticatedDioProvider);
    final root = '/spaces/${widget.space}';
    final pending = await dio.get<Map<String, dynamic>>('$root/invitation');
    final pendingId = pending.data?['id'] as String?;
    if (pendingId != null) {
      if (!mounted) return;
      final replace = await confirm(
        'Revoke the existing invitation and make a new one?',
      );
      if (!replace) return;
      await dio.delete<void>('$root/invitations/$pendingId');
    }
    final response = await dio.post<Map<String, dynamic>>('$root/invitations');
    await Clipboard.setData(
      ClipboardData(text: response.data!['token'] as String),
    );
    if (!mounted) return;
    ref.invalidate(invitationProvider(widget.space));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Invitation copied. It expires in 15 minutes.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pending = ref.watch(invitationProvider(widget.space)).value;
    final expiry = pending?.expiresAt;
    final until = expiry == null
        ? ''
        : ' It expires at '
              '${TimeOfDay.fromDateTime(expiry).format(context)}.';
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              pending == null
                  ? 'Invite the other person'
                  : 'Invitation pending',
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(
              pending == null
                  ? 'Copy a one-time code and send it to them.'
                  : 'Waiting for them to accept.$until',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (error case final error?) InlineError(error),
            const SizedBox(height: 12),
            if (pending == null)
              FilledButton(
                onPressed: busy ? null : () => run(_share),
                child: const Text('Copy invitation'),
              )
            else
              OutlinedButton(
                onPressed: busy ? null : () => run(_share),
                child: const Text('Replace invitation'),
              ),
          ],
        ),
      ),
    );
  }
}
