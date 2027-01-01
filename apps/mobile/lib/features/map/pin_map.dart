import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:pinus_mobile/app/cherry_milk.dart';
import 'package:pinus_mobile/core/config/app_config.dart';
import 'package:pinus_mobile/core/device_location.dart';
import 'package:pinus_mobile/features/content/content_api.dart';
import 'package:pinus_mobile/features/map/map_style.dart';
import 'package:pinus_mobile/features/map/pin_image.dart';
import 'package:url_launcher/url_launcher.dart';

/// One memory on the map, compared by value.
typedef MapPin = ({
  String id,
  double latitude,
  double longitude,
  String? thumbnail,
});

/// A request to show a point. A new number repeats it.
typedef MapFocus = ({MapPoint at, int number});

/// A flat map that shows [pins], or that only reports where its center is.
class PinMap extends ConsumerWidget {
  const PinMap({
    super.key,
    required this.space,
    this.pins = const [],
    this.around = const [],
    this.focus,
    this.showPerson = false,
    this.selected,
    this.bottom = 0,
    this.onSelected,
    this.onGroup,
    this.onCenter,
  });
  final String space;
  final List<MapPin> pins;

  /// The points the map first shows. Empty shows the world.
  final List<MapPoint> around;
  final MapFocus? focus;

  /// Marks where the person is. Needs the location permission.
  final bool showPerson;
  final String? selected;

  /// How much of the map's lower edge is covered.
  final double bottom;

  /// A tapped pin, or null when the ground was tapped.
  final ValueChanged<String?>? onSelected;

  /// Tapped pins that are too close together to come apart.
  final ValueChanged<List<String>>? onGroup;

  /// The center, each time the map comes to rest somewhere new.
  final ValueChanged<MapPoint>? onCenter;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Stack(
      children: [
        Positioned.fill(child: ref.watch(pinMapRendererProvider)(this)),
        const Positioned(top: 0, left: 8, right: 72, child: _Credits()),
      ],
    );
  }
}

/// Who made the map. The text folds away after five seconds, as OpenStreetMap
/// allows, and the button shows it again. MapTiler's logo has to stay.
class _Credits extends ConsumerStatefulWidget {
  const _Credits();

  @override
  ConsumerState<_Credits> createState() => _CreditsState();
}

class _CreditsState extends ConsumerState<_Credits> {
  bool _open = true;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _foldLater();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _foldLater() {
    _timer?.cancel();
    _timer = Timer(const Duration(seconds: 5), () {
      if (mounted) setState(() => _open = false);
    });
  }

  void _toggle() {
    setState(() => _open = !_open);
    _open ? _foldLater() : _timer?.cancel();
  }

  Widget _link(String page, {String? label, required Widget child}) =>
      Semantics(
        link: true,
        label: label,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () =>
              launchUrl(Uri.parse(page), mode: LaunchMode.externalApplication),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            child: Center(widthFactor: 1, heightFactor: 1, child: child),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = CherryMilk.map(theme.brightness);
    final config = ref.watch(appConfigProvider);
    final owners = Wrap(
      children: [
        // Each owner links to its own terms.
        for (final owner in config.mapAttribution.split(RegExp(r'\s+(?=©)')))
          _link(
            owner.contains('MapTiler')
                ? 'https://www.maptiler.com/copyright/'
                : owner.contains('OpenFreeMap')
                ? 'https://openfreemap.org'
                : 'https://www.openstreetmap.org/copyright',
            child: Container(
              margin: const EdgeInsets.only(left: 4),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: ShapeDecoration(
                color: colors.land.withValues(alpha: 0.85),
                shape: const StadiumBorder(),
              ),
              child: Text(
                owner,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontSize: 10,
                  letterSpacing: 0,
                  color: colors.label,
                ),
              ),
            ),
          ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (config.showMapTilerLogo)
              _link(
                'https://www.maptiler.com',
                label: 'MapTiler',
                child: Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: Image.asset(
                    'assets/images/maptiler.png',
                    width: 67,
                    height: 20,
                    excludeFromSemantics: true,
                  ),
                ),
              ),
            IconButton(
              tooltip: 'Map credits',
              onPressed: _toggle,
              icon: Icon(
                Icons.info_outline_rounded,
                size: 18,
                color: colors.label,
              ),
            ),
          ],
        ),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 250),
          child: _open ? owners : const SizedBox.shrink(),
        ),
      ],
    );
  }
}

/// Draws a [PinMap]. Tests replace it, because the map is a native view.
final pinMapRendererProvider = Provider<Widget Function(PinMap)>(
  (ref) => _NativeMap.new,
);

/// How many photos are kept in the map at once.
const _photoSlots = 64;
const _photoBatch = 8;
const _maxZoom = 18.0;
const _closeZoom = 14.0;

class _NativeMap extends ConsumerStatefulWidget {
  const _NativeMap(this.map);
  final PinMap map;

  @override
  ConsumerState<_NativeMap> createState() => _NativeMapState();
}

class _NativeMapState extends ConsumerState<_NativeMap> {
  MapLibreMapController? _controller;

  /// Counts loaded styles. A new style, as after a theme change, drops all
  /// images and layers, and work begun for the old one stops.
  int _style = 0;
  bool _ready = false;
  bool _placed = false;
  bool _filling = false;
  LatLng? _start;
  MapFocus? _focused;

  /// The pin that was last tapped on the map itself.
  String? _tappedId;

  /// Which slot holds which photo, least recently seen first.
  final _photos = <String, int>{};
  final _failed = <String>{};

  PinMap get _map => widget.map;

  /// Pixels per logical pixel, for images and the map alike.
  late double _ratio;

  bool _stale(int style) => !mounted || style != _style;

  @override
  void didUpdateWidget(_NativeMap old) {
    super.didUpdateWidget(old);
    if (!_ready) return;
    if (!listEquals(old.map.pins, _map.pins)) {
      _failed.clear();
      _run(_updatePins);
    }
    if (old.map.selected != _map.selected) _run(_showSelected);
    if (old.map.focus != _map.focus) _run(_goToFocus);
  }

  /// Runs native map work, which fails when the map closes in the middle.
  Future<void> _run(Future<void> Function() work) async {
    try {
      await work();
    } catch (error) {
      if (kDebugMode && mounted) debugPrint('Map: ${error.runtimeType}');
    }
  }

  Future<Uint8List> _pin(
    double size,
    IconData icon, {
    ui.Image? photo,
    bool selected = false,
  }) {
    final colors = Theme.of(context).colorScheme;
    final accent = CherryMilk.accent(context);
    // A light frame in both themes sets photos apart from the map.
    final frame = Theme.of(context).brightness == Brightness.dark
        ? colors.onSurface
        : colors.surface;
    return drawPin(
      size: size,
      ratio: _ratio,
      frame: selected ? accent : frame,
      fill: colors.surfaceContainerHighest,
      mark: selected ? colors.onSurface : accent,
      shadow: colors.shadow,
      icon: icon,
      photo: photo,
    );
  }

  Future<void> _addImage(String name, Uint8List bytes) =>
      _controller!.addImage(name, bytes, false, _ratio);

  static const _noFeatures = {
    'type': 'FeatureCollection',
    'features': <Object>[],
  };

  Map<String, dynamic> _feature(MapPin pin, String icon) => {
    'type': 'Feature',
    'properties': {'id': pin.id, 'icon': icon},
    'geometry': {
      'type': 'Point',
      'coordinates': [pin.longitude, pin.latitude],
    },
  };

  Map<String, dynamic> _features() => {
    'type': 'FeatureCollection',
    'features': [
      for (final pin in _map.pins)
        _feature(pin, switch (pin.thumbnail) {
          null => 'place',
          final photo => switch (_photos[photo]) {
            null => 'photo',
            final slot => 'photo-$slot',
          },
        }),
    ],
  };

  Future<void> _styleLoaded() async {
    final style = ++_style;
    final map = _controller!;
    _ready = false;
    _photos.clear();
    _failed.clear();
    if (_map.onSelected != null) {
      final colors = Theme.of(context).colorScheme;
      final accent = mapColor(CherryMilk.accent(context));
      final [place, photo] = await Future.wait([
        _pin(40, Icons.place_rounded),
        _pin(52, Icons.photo_outlined),
      ]);
      if (_stale(style)) return;
      await _addImage('place', place);
      if (_stale(style)) return;
      await _addImage('photo', photo);
      if (_stale(style)) return;
      await map.addSource(
        'pins',
        GeojsonSourceProperties(
          data: _features(),
          cluster: true,
          clusterRadius: 52,
          // Pins that still touch at the closest zoom stay one group.
          clusterMaxZoom: _maxZoom,
          maxzoom: _maxZoom + 1,
        ),
      );
      await map.addGeoJsonSource('selected', _noFeatures);
      await map.addCircleLayer(
        'pins',
        'groups',
        CircleLayerProperties(
          circleColor: mapColor(colors.surface),
          circleRadius: [
            'step',
            ['get', 'point_count'],
            22,
            10,
            26,
            100,
            32,
          ],
          circleStrokeColor: accent,
          circleStrokeWidth: 2.5,
        ),
        filter: ['has', 'point_count'],
        enableInteraction: false,
      );
      if (_stale(style)) return;
      await map.addSymbolLayer(
        'pins',
        'group-sizes',
        SymbolLayerProperties(
          textField: ['get', 'point_count_abbreviated'],
          textFont: mapBoldFont,
          textSize: 15,
          textColor: mapColor(colors.onSurface),
          textAllowOverlap: true,
          textIgnorePlacement: true,
        ),
        filter: ['has', 'point_count'],
        enableInteraction: false,
      );
      const pin = SymbolLayerProperties(
        iconImage: ['get', 'icon'],
        iconAnchor: 'bottom',
        iconOffset: [0, pinMargin],
        iconAllowOverlap: true,
        iconIgnorePlacement: true,
      );
      await map.addSymbolLayer(
        'pins',
        'pins',
        pin,
        filter: [
          '!',
          ['has', 'point_count'],
        ],
        enableInteraction: false,
      );
      await map.addSymbolLayer(
        'selected',
        'selected',
        pin,
        enableInteraction: false,
      );
      if (_stale(style)) return;
    }
    _ready = true;
    // The pins may have changed while the style loaded.
    if (_map.onSelected != null) {
      await map.setGeoJsonSource('pins', _features());
      if (_stale(style)) return;
    }
    await _place();
    if (_stale(style)) return;
    if (_map.focus != _focused) await _goToFocus();
    if (_stale(style)) return;
    if (_map.selected != null) await _showSelected();
  }

  Future<void> _goToFocus() async {
    final focus = _focused = _map.focus;
    if (focus == null) return;
    final zoom = (await _controller!.queryCameraPosition())?.zoom ?? 0;
    if (!mounted) return;
    await _controller!.animateCamera(
      CameraUpdate.newLatLngZoom(
        LatLng(focus.at.latitude, focus.at.longitude),
        max(zoom, _closeZoom),
      ),
    );
  }

  Future<void> _updatePins() async {
    final style = _style;
    await _controller!.setGeoJsonSource('pins', _features());
    if (!_stale(style) && _map.selected != null) await _showSelected();
  }

  /// Shows all of [PinMap.around] the first time.
  Future<void> _place() async {
    final points = _map.around;
    if (_placed || points.length < 2) return;
    _placed = true;
    final latitudes = points.map((point) => point.latitude);
    final longitudes = points.map((point) => point.longitude);
    final south = latitudes.reduce(min), north = latitudes.reduce(max);
    final west = longitudes.reduce(min), east = longitudes.reduce(max);
    if (north - south < 0.01 && east - west < 0.01) {
      await _controller!.moveCamera(
        CameraUpdate.newLatLngZoom(
          LatLng((south + north) / 2, (west + east) / 2),
          _closeZoom,
        ),
      );
      return;
    }
    await _controller!.moveCamera(
      CameraUpdate.newLatLngBounds(
        LatLngBounds(
          southwest: LatLng(south, west),
          northeast: LatLng(north, east),
        ),
        left: 56,
        right: 56,
        top: 96,
        bottom: _map.bottom + 24,
      ),
    );
  }

  Future<void> _showSelected() async {
    final style = _style;
    final map = _controller!;
    final id = _map.selected;
    final pin = _map.pins.where((pin) => pin.id == id).firstOrNull;
    if (pin == null) {
      await map.setGeoJsonSource('selected', _noFeatures);
      return;
    }
    bool gone() => _stale(style) || _map.selected != id;
    final thumbnail = pin.thumbnail;
    final size = thumbnail == null ? 52.0 : 68.0;
    final icon = thumbnail == null ? Icons.place_rounded : Icons.photo_outlined;
    final plain = await _pin(size, icon, selected: true);
    if (gone()) return;
    await _addImage('selected', plain);
    if (gone()) return;
    await map.setGeoJsonSource('selected', {
      'type': 'FeatureCollection',
      'features': [_feature(pin, 'selected')],
    });
    if (gone()) return;
    unawaited(_run(() => _reveal(pin)));
    if (thumbnail == null) return;
    final photo = await _photo(thumbnail);
    if (photo == null) return;
    try {
      if (gone()) return;
      final framed = await _pin(size, icon, photo: photo, selected: true);
      if (!gone()) await _addImage('selected', framed);
    } finally {
      photo.dispose();
    }
  }

  /// Goes to a pin chosen from a list. A tapped pin stays where it is unless
  /// the preview would cover it.
  Future<void> _reveal(MapPin pin) async {
    final map = _controller!;
    final at = LatLng(pin.latitude, pin.longitude);
    if (pin.id != _tappedId) {
      final zoom = (await map.queryCameraPosition())?.zoom ?? 0;
      if (!mounted) return;
      await map.animateCamera(
        CameraUpdate.newLatLngZoom(at, max(zoom, _closeZoom)),
      );
      return;
    }
    final size = context.size;
    final point = await map.toScreenLocation(at);
    if (!mounted || size == null) return;
    final visible = Rect.fromLTRB(
      32,
      80,
      size.width - 32,
      size.height - _map.bottom - 112,
    );
    if (visible.contains(Offset(point.x.toDouble(), point.y.toDouble()))) {
      return;
    }
    await map.animateCamera(CameraUpdate.newLatLng(at));
  }

  Future<ui.Image?> _photo(String thumbnail) async {
    try {
      final url = await ref
          .read(contentApiProvider)
          .access(_map.space, thumbnail);
      final done = Completer<ui.Image>();
      final stream = ResizeImage(
        NetworkImage(url),
        width: 240,
      ).resolve(ImageConfiguration.empty);
      late final ImageStreamListener listener;
      listener = ImageStreamListener(
        (info, _) {
          if (!done.isCompleted) done.complete(info.image.clone());
          info.dispose();
          stream.removeListener(listener);
        },
        onError: (error, _) {
          if (!done.isCompleted) done.completeError(error);
          stream.removeListener(listener);
        },
      );
      stream.addListener(listener);
      return await done.future;
    } catch (_) {
      return null;
    }
  }

  /// Gives the pins on screen their photos, a few at a time.
  Future<void> _fillPhotos() async {
    if (!_ready || _filling || _map.pins.isEmpty) return;
    _filling = true;
    final style = _style;
    try {
      final size = context.size;
      if (size == null) return;
      final rows = await _controller!.queryRenderedFeaturesInRect(
        Offset.zero & size,
        ['pins'],
        null,
      );
      if (_stale(style)) return;
      final shown = {for (final row in rows) (row as Map)['properties']?['id']};
      final wanted = <String>[];
      for (final pin in _map.pins) {
        final photo = pin.thumbnail;
        if (photo == null || !shown.contains(pin.id)) continue;
        if (_photos.remove(photo) case final slot?) {
          _photos[photo] = slot;
        } else if (!_failed.contains(photo) && !wanted.contains(photo)) {
          wanted.add(photo);
        }
      }
      for (final batch in wanted.take(_photoSlots).slices(_photoBatch)) {
        final images = await Future.wait(batch.map(_photo));
        var added = false;
        for (final (index, image) in images.indexed) {
          if (image == null) {
            _failed.add(batch[index]);
            continue;
          }
          if (!_stale(style)) {
            final bytes = await _pin(52, Icons.photo_outlined, photo: image);
            if (!_stale(style)) {
              final slot = _photos.length < _photoSlots
                  ? _photos.length
                  : _photos.remove(_photos.keys.first)!;
              await _addImage('photo-$slot', bytes);
              if (!_stale(style)) _photos[batch[index]] = slot;
              added = true;
            }
          }
          image.dispose();
        }
        if (_stale(style)) return;
        if (added) await _controller!.setGeoJsonSource('pins', _features());
        if (_stale(style)) return;
      }
    } finally {
      _filling = false;
    }
  }

  Future<void> _tapped(Point<double> point) async {
    final style = _style;
    final map = _controller!;
    final rows = await map.queryRenderedFeatures(point, [
      'selected',
      'pins',
      'groups',
    ], null);
    if (_stale(style)) return;
    _tappedId = null;
    if (rows.isEmpty) return _map.onSelected!(null);
    final row = rows.first as Map;
    final properties = row['properties'] as Map;
    if (properties['cluster_id'] case final num cluster) {
      final zoom = await map.getClusterExpansionZoom('pins', cluster.toInt());
      if (_stale(style)) return;
      if (zoom > _maxZoom) {
        final leaves = await map.getClusterLeaves(
          'pins',
          cluster.toInt(),
          limit: (properties['point_count'] as num).toInt(),
        );
        if (_stale(style)) return;
        _map.onGroup?.call([
          for (final leaf in leaves)
            (leaf['properties'] as Map)['id'] as String,
        ]);
        return;
      }
      final at = (row['geometry'] as Map)['coordinates'] as List;
      await map.animateCamera(
        CameraUpdate.newLatLngZoom(
          LatLng((at[1] as num).toDouble(), (at[0] as num).toDouble()),
          min(zoom + 0.4, _maxZoom),
        ),
      );
      return;
    }
    _tappedId = properties['id'] as String;
    _map.onSelected!(_tappedId);
  }

  Future<void> _rested() async {
    final center = (await _controller!.queryCameraPosition())?.target;
    if (!mounted || center == null) return;
    final start = _start!;
    if ((center.latitude - start.latitude).abs() < 1e-6 &&
        (center.longitude - start.longitude).abs() < 1e-6) {
      return;
    }
    _map.onCenter!((latitude: center.latitude, longitude: center.longitude));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _ratio = MediaQuery.devicePixelRatioOf(context);
  }

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final around = _map.around;
    final start = _start ??= around.isEmpty
        ? const LatLng(16, 20)
        : LatLng(around.first.latitude, around.first.longitude);
    return Semantics(
      label: 'Map',
      child: MapLibreMap(
        initialCameraPosition: CameraPosition(
          target: start,
          zoom: around.isEmpty ? 1 : _closeZoom,
        ),
        styleString: mapStyle(
          brightness,
          tiles: ref.watch(appConfigProvider).mapTiles,
          language: Localizations.localeOf(context).languageCode,
        ),
        foregroundLoadColor: CherryMilk.map(brightness).land,
        minMaxZoomPreference: const MinMaxZoomPreference(0, _maxZoom),
        rotateGesturesEnabled: false,
        tiltGesturesEnabled: false,
        compassEnabled: false,
        // PinMap shows the attribution as text. The button of the library
        // opens an empty dialog on Android.
        attributionEnabled: false,
        annotationOrder: const [],
        myLocationEnabled: _map.showPerson,
        myLocationStyle: MyLocationStyle(
          fillColor: CherryMilk.accent(context),
          accuracyColor: CherryMilk.accent(context),
        ),
        onMapCreated: (controller) => _controller = controller,
        onStyleLoadedCallback: () => _run(_styleLoaded),
        onMapIdle: () => _run(_fillPhotos),
        onCameraIdle: _map.onCenter == null ? null : () => _run(_rested),
        onMapClick: _map.onSelected == null
            ? null
            : (point, _) => _run(() => _tapped(point)),
      ),
    );
  }
}

extension on Iterable<String> {
  Iterable<List<String>> slices(int length) sync* {
    final all = toList();
    for (var start = 0; start < all.length; start += length) {
      yield all.sublist(start, min(start + length, all.length));
    }
  }
}
