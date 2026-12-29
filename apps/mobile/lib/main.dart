import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pinus_mobile/app/app.dart';
import 'package:pinus_mobile/app/cherry_milk.dart';
import 'package:pinus_mobile/core/config/app_config.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  PaintingBinding.instance.imageCache.maximumSizeBytes = 32 * 1024 * 1024;
  try {
    final config = AppConfig.fromEnvironment();
    runApp(
      ProviderScope(
        overrides: [appConfigProvider.overrideWithValue(config)],
        child: const PinusApp(),
      ),
    );
  } on FormatException catch (error) {
    runApp(ConfigurationErrorApp(message: error.message));
  }
}

class ConfigurationErrorApp extends StatelessWidget {
  const ConfigurationErrorApp({required this.message, super.key});
  final String message;

  @override
  Widget build(BuildContext context) => MaterialApp(
    theme: CherryMilk.theme(CherryMilk.light),
    darkTheme: CherryMilk.theme(CherryMilk.dark),
    home: Scaffold(body: Center(child: Text('Configuration error: $message'))),
  );
}
