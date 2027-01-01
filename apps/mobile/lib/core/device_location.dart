import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:geolocator/geolocator.dart';

typedef MapPoint = ({double latitude, double longitude});

enum LocationAccess {
  granted,

  /// Refused this time. Asking again may show the system dialog.
  denied,

  /// Refused for good. Only the system settings can change it.
  blocked,

  /// The device's location service is switched off.
  off,
}

/// Where this device is, while the app is open. The position stays on the
/// device: it is never stored or sent to Pinus.
class DeviceLocation {
  const DeviceLocation();

  static const _askedKey = 'pinus.location-asked';
  static const _limit = Duration(seconds: 10);
  static const _storage = FlutterSecureStorage();

  Future<bool> allowed() async =>
      _usable(await Geolocator.checkPermission()) &&
      await Geolocator.isLocationServiceEnabled();

  /// Shows the system's permission dialog when it can still be shown.
  Future<LocationAccess> request() async {
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.deniedForever) {
      return LocationAccess.blocked;
    }
    if (!_usable(permission)) return LocationAccess.denied;
    return await Geolocator.isLocationServiceEnabled()
        ? LocationAccess.granted
        : LocationAccess.off;
  }

  /// True the first time only, so that opening the map asks once.
  Future<bool> shouldAsk() async {
    try {
      if (await _storage.read(key: _askedKey) != null) return false;
      await _storage.write(key: _askedKey, value: 'true');
      return true;
    } on Object {
      return false;
    }
  }

  Future<MapPoint?> current() async {
    Position? position = await Geolocator.getLastKnownPosition(
      forceAndroidLocationManager: true,
    );
    if (position == null ||
        DateTime.now().difference(position.timestamp).inMinutes.abs() >= 2) {
      try {
        position = await Geolocator.getCurrentPosition(
          locationSettings: defaultTargetPlatform == TargetPlatform.android
              // Android's own service. Google's first asks people to turn on
              // its Location Accuracy.
              ? AndroidSettings(forceLocationManager: true, timeLimit: _limit)
              : const LocationSettings(timeLimit: _limit),
        );
      } on Object {
        // An older position is still a better start than none.
      }
    }
    return position == null
        ? null
        : (latitude: position.latitude, longitude: position.longitude);
  }

  Future<void> openSettings(LocationAccess access) =>
      access == LocationAccess.off
      ? Geolocator.openLocationSettings()
      : Geolocator.openAppSettings();

  static bool _usable(LocationPermission permission) =>
      permission == LocationPermission.whileInUse ||
      permission == LocationPermission.always;
}

final deviceLocationProvider = Provider<DeviceLocation>(
  (ref) => const DeviceLocation(),
);

/// Whether the map may show where the person is.
final locationAllowedProvider = NotifierProvider<LocationAllowed, bool>(
  LocationAllowed.new,
);

class LocationAllowed extends Notifier<bool> {
  @override
  bool build() {
    _check();
    return false;
  }

  Future<void> _check() async {
    try {
      final allowed = await ref.read(deviceLocationProvider).allowed();
      if (ref.mounted) state = allowed;
    } on Object {
      return;
    }
  }

  /// Asks if needed, and answers with the position when it is allowed.
  Future<(LocationAccess, MapPoint?)> locate() async {
    final device = ref.read(deviceLocationProvider);
    try {
      final access = await device.request();
      if (!ref.mounted) return (access, null);
      state = access == LocationAccess.granted;
      return (access, state ? await device.current() : null);
    } on Object {
      return (LocationAccess.granted, null);
    }
  }
}
