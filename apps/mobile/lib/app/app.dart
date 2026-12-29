import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pinus_mobile/app/appearance.dart';
import 'package:pinus_mobile/app/cherry_milk.dart';
import 'package:pinus_mobile/app/router.dart';

class PinusApp extends ConsumerWidget {
  const PinusApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      title: 'Pinus',
      debugShowCheckedModeBanner: false,
      theme: CherryMilk.theme(CherryMilk.light),
      darkTheme: CherryMilk.theme(CherryMilk.dark),
      themeMode: ref.watch(appearanceProvider),
      routerConfig: ref.watch(routerProvider),
    );
  }
}
