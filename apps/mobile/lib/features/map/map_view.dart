import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pinus_mobile/app/cherry_milk.dart';
import 'package:pinus_mobile/app/squircle.dart';
import 'package:pinus_mobile/app/widgets.dart';
import 'package:pinus_mobile/features/content/content_api.dart';
import 'package:pinus_mobile/features/content/memory_media.dart';
import 'package:pinus_mobile/features/content/memory_screen.dart';
import 'package:pinus_mobile/core/device_location.dart';
import 'package:pinus_mobile/features/map/locate_button.dart';
import 'package:pinus_mobile/features/map/pin_map.dart';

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

List<MapPin> mapPins(List<Map<String, dynamic>> markers) => [
  for (final row in markers)
    (
      id: row['id'] as String,
      latitude: ((row['location'] as Map)['latitude'] as num).toDouble(),
      longitude: ((row['location'] as Map)['longitude'] as num).toDouble(),
      thumbnail: row['thumbnail_id'] as String?,
    ),
];

/// The Map destination: every memory with a location, as a pin. The same
/// places are also offered as a list, which screen readers can use.
class MapView extends ConsumerStatefulWidget {
  const MapView(this.space, {super.key, this.active = true});
  final String space;

  /// False while another view is showing, which stops following the person.
  final bool active;

  @override
  ConsumerState<MapView> createState() => _MapViewState();
}

class _MapViewState extends ConsumerState<MapView> {
  String? _selected;
  MapFocus? _focus;

  @override
  void initState() {
    super.initState();
    _askOnce();
  }

  /// Asks for the location when the map is first opened, and starts there
  /// unless something on the map was chosen in the meantime.
  Future<void> _askOnce() async {
    final device = ref.read(deviceLocationProvider);
    final location = ref.read(locationAllowedProvider.notifier);
    try {
      if (!await device.shouldAsk() && !await device.allowed()) return;
    } on Object {
      return;
    }
    if (!mounted) return;
    final (_, point) = await location.locate();
    if (point != null && mounted && _focus == null && _selected == null) {
      _goTo(point);
    }
  }

  void _goTo(MapPoint point) =>
      setState(() => _focus = (at: point, number: (_focus?.number ?? 0) + 1));

  @override
  Widget build(BuildContext context) {
    final provider = markersProvider(widget.space);
    final places = ref.watch(provider);
    void retry() => ref.invalidate(provider);
    return places.when(
      skipLoadingOnReload: true,
      // A failed refresh keeps the map and says so on it.
      skipError: true,
      loading: () => _status(
        const CircularProgressIndicator(semanticsLabel: 'Loading places'),
      ),
      error: (error, _) => _status(
        StatusView(
          icon: Icons.cloud_off_outlined,
          title: 'Places could not be loaded',
          message: contentError(error),
          onRetry: retry,
        ),
      ),
      data: (markers) => _places(markers, places.hasError ? retry : null),
    );
  }

  Widget _status(Widget child) => CustomScrollView(
    slivers: [
      const SliverToBoxAdapter(child: ViewTitle('Places')),
      SliverStatus(child: child),
    ],
  );

  Widget _places(List<Map<String, dynamic>> markers, VoidCallback? retry) {
    final selected = markers.where((row) => row['id'] == _selected).firstOrNull;
    final bottom = MediaQuery.paddingOf(context).bottom;
    final pins = mapPins(markers);
    return Stack(
      children: [
        Positioned.fill(
          child: PinMap(
            space: widget.space,
            pins: pins,
            around: [
              for (final pin in pins)
                (latitude: pin.latitude, longitude: pin.longitude),
            ],
            focus: _focus,
            showPerson: widget.active && ref.watch(locationAllowedProvider),
            selected: selected?['id'] as String?,
            bottom: bottom,
            onSelected: _select,
            onGroup: (ids) => _list('At this place', [
              for (final row in markers)
                if (ids.contains(row['id'])) row,
            ]),
          ),
        ),
        Positioned(
          top: 12,
          right: 16,
          child: Column(
            children: [
              if (markers.isNotEmpty) ...[
                MapSurface(
                  shape: const CircleBorder(),
                  child: IconButton(
                    tooltip: 'Show as a list',
                    onPressed: () => _list('Places', markers),
                    icon: const Icon(Icons.format_list_bulleted_rounded),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              LocateButton(onLocated: _goTo),
            ],
          ),
        ),
        Positioned(
          left: 16,
          right: 16,
          bottom: bottom,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (retry != null)
                MapSurface(
                  shape: const StadiumBorder(),
                  child: Padding(
                    padding: const EdgeInsets.only(left: 20, right: 8),
                    child: Row(
                      children: [
                        const Expanded(
                          child: Text('Places could not be updated'),
                        ),
                        TextButton(
                          onPressed: retry,
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                ),
              if (markers.isEmpty)
                MapSurface(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(28),
                  ),
                  child: const ListTile(
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 8,
                    ),
                    leading: Icon(Icons.place_outlined),
                    title: Text('No places yet'),
                    subtitle: Text(
                      'Memories with a location will appear here.',
                    ),
                  ),
                ),
              if (selected != null) ...[
                const SizedBox(height: 8),
                _preview(selected),
              ],
            ],
          ),
        ),
      ],
    );
  }

  void _select(String? id) => setState(() => _selected = id);

  Widget _thumbnail(Map<String, dynamic> row, double size) {
    final colors = Theme.of(context).colorScheme;
    final thumbnail = row['thumbnail_id'] as String?;
    return SquircleClip(
      child: SizedBox.square(
        dimension: size,
        child: thumbnail == null
            ? ColoredBox(
                color: colors.surfaceContainerHighest,
                child: Icon(
                  Icons.place_rounded,
                  color: CherryMilk.accent(context),
                ),
              )
            : MemoryMedia(
                space: widget.space,
                asset: {'id': thumbnail},
                controls: MediaControls.none,
              ),
      ),
    );
  }

  Widget _preview(Map<String, dynamic> row) {
    final theme = Theme.of(context);
    void open() => openMemory(context, widget.space, row['id'] as String);
    return MapSurface(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            _thumbnail(row, 72),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    placeLabel(row['location'] as Map?)!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium,
                  ),
                  TextButton(
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      foregroundColor: CherryMilk.accent(context),
                    ),
                    onPressed: open,
                    child: const Text('Open memory'),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Close',
              onPressed: () => _select(null),
              icon: const Icon(Icons.close_rounded),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _list(String title, List<Map<String, dynamic>> rows) async {
    final theme = Theme.of(context);
    final id = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      backgroundColor: Color.alphaBlend(
        CherryMilk.panel(context),
        theme.scaffoldBackgroundColor,
      ),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (context) => ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.7,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ViewTitle(title),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                padding: EdgeInsets.only(
                  bottom: MediaQuery.paddingOf(context).bottom + 12,
                ),
                itemCount: rows.length,
                itemBuilder: (context, index) => ListTile(
                  leading: _thumbnail(rows[index], 48),
                  minTileHeight: 68,
                  title: Text(
                    placeLabel(rows[index]['location'] as Map?)!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onTap: () => Navigator.pop(context, rows[index]['id']),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    if (id != null && mounted) _select(id);
  }
}
