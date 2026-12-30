import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pinus_mobile/app/squircle.dart';
import 'package:pinus_mobile/app/widgets.dart';
import 'package:pinus_mobile/features/content/content_api.dart';
import 'package:pinus_mobile/features/content/memory_media.dart';
import 'package:pinus_mobile/features/content/memory_screen.dart';

final markersProvider = FutureProvider.autoDispose
    .family<List<Map<String, dynamic>>, String>((ref, space) async {
      ref.watch(contentRevisionProvider);
      final api = ref.watch(contentApiProvider);
      final markers = <Map<String, dynamic>>[];
      String? cursor;
      do {
        final page = await api.map(space, cursor);
        markers.addAll((page['items'] as List).cast<Map<String, dynamic>>());
        cursor = page['next_cursor'] as String?;
      } while (cursor != null && ref.mounted);
      return markers;
    }, retry: (_, _) => null);

/// The Map destination without a renderer. It lists the same markers the map
/// will draw, so selection and previews work before MapLibre is integrated.
class MapView extends ConsumerStatefulWidget {
  const MapView(this.space, {super.key});
  final String space;

  @override
  ConsumerState<MapView> createState() => _MapViewState();
}

class _MapViewState extends ConsumerState<MapView> {
  String? _selected;

  @override
  Widget build(BuildContext context) {
    final provider = markersProvider(widget.space);
    return ref
        .watch(provider)
        .when(
          skipLoadingOnReload: true,
          loading: () => _status(
            const CircularProgressIndicator(semanticsLabel: 'Loading places'),
          ),
          error: (error, _) => _status(
            StatusView(
              icon: Icons.cloud_off_outlined,
              title: 'Places could not be loaded',
              message: contentError(error),
              onRetry: () => ref.invalidate(provider),
            ),
          ),
          data: (markers) => markers.isEmpty
              ? _status(
                  const StatusView(
                    icon: Icons.place_outlined,
                    title: 'No places yet',
                    message: 'Memories with a location will appear here.',
                  ),
                )
              : _places(markers),
        );
  }

  Widget _status(Widget child) => CustomScrollView(
    slivers: [
      const SliverToBoxAdapter(child: ViewTitle('Places')),
      SliverStatus(child: child),
    ],
  );

  Widget _places(List<Map<String, dynamic>> markers) {
    final theme = Theme.of(context);
    final selected = markers.where((row) => row['id'] == _selected).firstOrNull;
    return Column(
      children: [
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.only(bottom: 16),
            itemCount: markers.length + 1,
            itemBuilder: (context, index) {
              if (index == 0) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const ViewTitle('Places'),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Text(
                          'The map is not available in this build. '
                          'Your saved places are listed here.',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }
              return _marker(markers[index - 1]);
            },
          ),
        ),
        if (selected != null) _preview(selected),
      ],
    );
  }

  Widget _marker(Map<String, dynamic> row) {
    final colors = Theme.of(context).colorScheme;
    final selected = row['id'] == _selected;
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        selected: selected,
        selectedColor: colors.onSurface,
        leading: Icon(
          selected ? Icons.place : Icons.place_outlined,
          color: selected ? colors.primary : colors.onSurfaceVariant,
        ),
        title: Text(placeLabel(row['location'] as Map?)!),
        onTap: () =>
            setState(() => _selected = selected ? null : row['id'] as String),
      ),
    );
  }

  Widget _preview(Map<String, dynamic> row) {
    final thumbnail = row['thumbnail_id'] as String?;
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surface,
      child: Padding(
        // Leaves room for the compose button.
        padding: const EdgeInsets.fromLTRB(16, 12, 88, 12),
        child: Row(
          children: [
            if (thumbnail != null) ...[
              SquircleClip(
                child: SizedBox.square(
                  dimension: 64,
                  child: MemoryMedia(
                    space: widget.space,
                    asset: {'id': thumbnail},
                    controls: MediaControls.none,
                  ),
                ),
              ),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    placeLabel(row['location'] as Map?)!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall,
                  ),
                  TextButton(
                    style: TextButton.styleFrom(padding: EdgeInsets.zero),
                    onPressed: () =>
                        openMemory(context, widget.space, row['id'] as String),
                    child: const Text('Open memory'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
