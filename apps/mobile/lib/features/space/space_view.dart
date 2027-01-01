import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pinus_mobile/app/widgets.dart';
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
      ref.invalidate(pairingProvider);
    },
    child: CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverToBoxAdapter(child: ViewTitle('Shared Space')),
        MemoryFeed(space: space.id),
      ],
    ),
  );
}
