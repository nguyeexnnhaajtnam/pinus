import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pinus_mobile/app/cherry_milk.dart';
import 'package:pinus_mobile/app/widgets.dart';
import 'package:pinus_mobile/core/device_location.dart';
import 'package:pinus_mobile/features/auth/auth_form.dart';
import 'package:pinus_mobile/features/map/locate_button.dart';
import 'package:pinus_mobile/features/map/map_view.dart';
import 'package:pinus_mobile/features/map/pin_map.dart';

/// Lets the person move the map under a fixed pin. It starts at [current], where
/// the person is, or at the newest saved place.
Future<MapPoint?> pickPlace(
  BuildContext context,
  String space, {
  MapPoint? current,
}) => Navigator.of(context).push(
  MaterialPageRoute<MapPoint>(
    fullscreenDialog: true,
    builder: (context) => _PlacePicker(space, current),
  ),
);

class _PlacePicker extends ConsumerStatefulWidget {
  const _PlacePicker(this.space, this.current);
  final String space;
  final MapPoint? current;

  @override
  ConsumerState<_PlacePicker> createState() => _PlacePickerState();
}

class _PlacePickerState extends ConsumerState<_PlacePicker> {
  late MapPoint? _point = widget.current;
  MapFocus? _focus;

  @override
  void initState() {
    super.initState();
    if (widget.current == null) _startHere();
  }

  Future<void> _startHere() async {
    final (_, point) = await ref
        .read(locationAllowedProvider.notifier)
        .locate();
    // By now the map may have been moved by hand.
    if (mounted && point != null && _point == null) _goTo(point);
  }

  void _goTo(MapPoint point) => setState(() {
    _point = point;
    _focus = (at: point, number: (_focus?.number ?? 0) + 1);
  });

  @override
  Widget build(BuildContext context) => Theme(
    data: CherryMilk.authentication(Theme.of(context)),
    child: Builder(builder: _page),
  );

  Widget _page(BuildContext context) {
    final saved = ref.watch(markersProvider(widget.space));
    final current = widget.current;
    final newest = switch (saved.value) {
      [final row, ...] => (
        latitude: mapPins([row]).single.latitude,
        longitude: mapPins([row]).single.longitude,
      ),
      _ => null,
    };
    return Scaffold(
      appBar: PageBar(
        title: 'Choose a place',
        leading: IconButton(
          tooltip: 'Close',
          style: roundButtonStyle(context),
          icon: const Icon(Icons.close_rounded),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Expanded(
              child: saved.isLoading && current == null
                  ? const Center(
                      child: CircularProgressIndicator(
                        semanticsLabel: 'Loading the map',
                      ),
                    )
                  : Stack(
                      alignment: Alignment.center,
                      children: [
                        PinMap(
                          space: widget.space,
                          around: [?current ?? newest],
                          focus: _focus,
                          showPerson: ref.watch(locationAllowedProvider),
                          onCenter: (point) => setState(() => _point = point),
                        ),
                        Positioned(
                          top: 12,
                          right: 16,
                          child: LocateButton(onLocated: _goTo),
                        ),
                        // The tip of the pin, not its middle, marks the place.
                        IgnorePointer(
                          child: Transform.translate(
                            offset: const Offset(0, -24),
                            child: Icon(
                              Icons.place_rounded,
                              size: 56,
                              color: CherryMilk.accent(context),
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Move the map to put the pin on the place.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 12),
                  PrimaryAction(
                    label: 'Use this place',
                    icon: Icons.check_rounded,
                    onPressed: _point == null
                        ? null
                        : () => Navigator.pop(context, _point),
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
