import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pinus_mobile/app/widgets.dart';
import 'package:pinus_mobile/features/content/content_api.dart';
import 'package:pinus_mobile/features/content/memory_media.dart';
import 'package:pinus_mobile/features/content/memory_screen.dart';

class MemoryFeed extends ConsumerStatefulWidget {
  const MemoryFeed({super.key, required this.space});
  final String space;

  @override
  ConsumerState<MemoryFeed> createState() => _MemoryFeedState();
}

class _MemoryFeedState extends ConsumerState<MemoryFeed> {
  final _items = <Map<String, dynamic>>[];
  String? _cursor;
  String? _error;
  bool _loading = false;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _load(reset: true);
  }

  Future<void> _load({bool reset = false}) async {
    if (_loading && !reset) return;
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await ref
          .read(contentApiProvider)
          .page(widget.space, reset ? null : _cursor);
      if (!mounted || generation != _generation) return;
      if (reset) _items.clear();
      final seen = _items.map((row) => row['id']).toSet();
      setState(() {
        for (final row
            in (page['items'] as List).cast<Map<String, dynamic>>()) {
          if (seen.add(row['id'])) _items.add(row);
        }
        _cursor = page['next_cursor'] as String?;
      });
    } catch (error) {
      if (mounted && generation == _generation) {
        if (reset && _items.isNotEmpty) {
          // Keep what is already loaded when a refresh fails.
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(contentError(error))));
        } else {
          setState(() => _error = contentError(error));
        }
      }
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _loading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(contentRevisionProvider, (_, _) => _load(reset: true));
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 88),
      sliver: SliverList.builder(
        itemCount: _items.length + 1,
        itemBuilder: (context, index) {
          if (index == _items.length) return _footer();
          final row = _items[index];
          final day = memoryDate(context, row);
          final showDay =
              day != null &&
              (index == 0 || memoryDate(context, _items[index - 1]) != day);
          return Column(
            key: ValueKey(row['id']),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (showDay)
                Padding(
                  padding: EdgeInsets.only(top: index == 0 ? 0 : 8, bottom: 8),
                  child: Text(
                    day,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              _MemoryCard(space: widget.space, row: row),
            ],
          );
        },
      ),
    );
  }

  Widget _footer() {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Center(
          child: CircularProgressIndicator(semanticsLabel: 'Loading memories'),
        ),
      );
    }
    if (_error case final error?) {
      return Column(
        children: [
          InlineError(error),
          TextButton(onPressed: _load, child: const Text('Retry feed')),
        ],
      );
    }
    if (_cursor != null) {
      return OutlinedButton(onPressed: _load, child: const Text('Load more'));
    }
    if (_items.isEmpty) {
      return const StatusView(
        icon: Icons.photo_outlined,
        title: 'No shared memories yet.',
        message: 'Add a photo, a note, or a place to begin.',
      );
    }
    return const SizedBox.shrink();
  }
}

class _MemoryCard extends StatelessWidget {
  const _MemoryCard({required this.space, required this.row});
  final String space;
  final Map<String, dynamic> row;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final media = memoryMedia(row);
    final body = row['body'] as String?;
    final place = placeLabel(row['location'] as Map?);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => openMemory(context, space, row['id'] as String, row: row),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (media.isNotEmpty)
              AspectRatio(
                aspectRatio: MemoryMedia.aspectRatio(media.first).clamp(0.8, 2),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    MemoryMedia(space: space, asset: media.first),
                    if (media.length > 1)
                      Positioned(
                        top: 8,
                        right: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surface,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            '1 of ${media.length}',
                            style: theme.textTheme.labelMedium,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            if (body != null || place != null)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (body != null)
                      Text(
                        body,
                        maxLines: 6,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyLarge,
                      ),
                    if (body != null && place != null)
                      const SizedBox(height: 8),
                    if (place != null) PlaceLine(place),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
