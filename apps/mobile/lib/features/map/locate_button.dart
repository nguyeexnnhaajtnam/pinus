import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pinus_mobile/app/cherry_milk.dart';
import 'package:pinus_mobile/core/device_location.dart';

/// A surface above the map, which needs an opaque ground.
class MapSurface extends StatelessWidget {
  const MapSurface({super.key, required this.shape, required this.child});
  final ShapeBorder shape;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: Color.alphaBlend(
        CherryMilk.panel(context),
        theme.scaffoldBackgroundColor,
      ),
      elevation: 4,
      shadowColor: theme.colorScheme.shadow.withValues(alpha: 0.4),
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }
}

/// Goes to where the person is, asking for permission when needed.
class LocateButton extends ConsumerStatefulWidget {
  const LocateButton({super.key, required this.onLocated});
  final ValueChanged<MapPoint> onLocated;

  @override
  ConsumerState<LocateButton> createState() => _LocateButtonState();
}

class _LocateButtonState extends ConsumerState<LocateButton> {
  bool _busy = false;

  Future<void> _locate() async {
    setState(() => _busy = true);
    final (access, point) = await ref
        .read(locationAllowedProvider.notifier)
        .locate();
    if (!mounted) return;
    setState(() => _busy = false);
    if (point != null) return widget.onLocated(point);
    final device = ref.read(deviceLocationProvider);
    final messenger = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(switch (access) {
          LocationAccess.granted => 'Your location could not be found.',
          LocationAccess.denied => 'Allow location to see where you are.',
          LocationAccess.blocked =>
            'Allow location for Pinus in your device settings.',
          LocationAccess.off => 'Location is turned off on this device.',
        }),
        action: switch (access) {
          LocationAccess.blocked || LocationAccess.off => SnackBarAction(
            label: 'Settings',
            onPressed: () => device.openSettings(access),
          ),
          _ => null,
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) => MapSurface(
    shape: const CircleBorder(),
    child: IconButton(
      tooltip: 'My location',
      onPressed: _busy ? null : _locate,
      icon: Icon(
        ref.watch(locationAllowedProvider)
            ? Icons.my_location_rounded
            : Icons.location_searching_rounded,
      ),
    ),
  );
}
