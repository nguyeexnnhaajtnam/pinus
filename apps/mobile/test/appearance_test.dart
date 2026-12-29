import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pinus_mobile/app/appearance.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<ThemeMode> launch([ThemeMode? choose]) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(appearanceProvider);
    if (choose != null) {
      await container.read(appearanceProvider.notifier).select(choose);
    }
    await pumpEventQueue();
    return container.read(appearanceProvider);
  }

  test('the chosen theme survives a restart', () async {
    FlutterSecureStorage.setMockInitialValues({});
    expect(await launch(), ThemeMode.system);
    expect(await launch(ThemeMode.dark), ThemeMode.dark);
    expect(await launch(), ThemeMode.dark);
  });

  test('an unknown saved value uses the device setting', () async {
    FlutterSecureStorage.setMockInitialValues({'pinus.appearance': 'sepia'});
    expect(await launch(), ThemeMode.system);
  });
}
