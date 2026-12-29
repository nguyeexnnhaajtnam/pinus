import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

final appearanceProvider = NotifierProvider<Appearance, ThemeMode>(
  Appearance.new,
);

/// Remembers the chosen theme on this device. Storage failures fall back to
/// the device setting and never block the app.
class Appearance extends Notifier<ThemeMode> {
  static const _key = 'pinus.appearance';
  static const _storage = FlutterSecureStorage();
  bool _chosen = false;

  @override
  ThemeMode build() {
    _restore();
    return ThemeMode.system;
  }

  Future<void> _restore() async {
    try {
      final saved = ThemeMode.values
          .asNameMap()[await _storage.read(key: _key)];
      if (ref.mounted && !_chosen && saved != null) state = saved;
    } on Object {
      return;
    }
  }

  Future<void> select(ThemeMode mode) async {
    _chosen = true;
    state = mode;
    try {
      await _storage.write(key: _key, value: mode.name);
    } on Object {
      return;
    }
  }
}
