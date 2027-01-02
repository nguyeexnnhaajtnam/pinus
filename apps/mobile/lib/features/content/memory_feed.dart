import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pinus_mobile/app/widgets.dart';
import 'package:pinus_mobile/features/content/content_api.dart';
import 'package:pinus_mobile/features/content/memory_screen.dart';
import 'package:pinus_mobile/features/content/memory_tile.dart';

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
    if (_items.isEmpty) return SliverStatus(child: _footer());
    final bottom = MediaQuery.paddingOf(context).bottom + 16;
    final now = DateTime.now();
    final groups = <(String?, List<Map<String, dynamic>>)>[];
    for (final row in _items) {
      final label = memoryPeriod(context, row, now);
      if (groups.isEmpty || groups.last.$1 != label) groups.add((label, []));
      groups.last.$2.add(row);
    }
    return SliverPadding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, bottom),
      sliver: SliverMainAxisGroup(
        slivers: [
          for (final (index, (label, rows)) in groups.indexed) ...[
            if (label != null)
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.only(
                    top: index == 0 ? 8 : 28,
                    bottom: 16,
                  ),
                  child: Semantics(
                    header: true,
                    child: Text(
                      label,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                ),
              ),
            SliverGrid.builder(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
              ),
              itemCount: rows.length,
              itemBuilder: (context, index) => MemoryTile(
                key: ValueKey(rows[index]['id']),
                space: widget.space,
                row: rows[index],
              ),
            ),
          ],
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(top: 24),
              child: _footer(),
            ),
          ),
        ],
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
        mainAxisSize: MainAxisSize.min,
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
