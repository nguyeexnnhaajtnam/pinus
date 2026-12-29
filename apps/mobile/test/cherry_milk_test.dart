import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pinus_mobile/app/cherry_milk.dart';

double _contrast(Color a, Color b) {
  final first = a.computeLuminance() + 0.05;
  final second = b.computeLuminance() + 0.05;
  return first > second ? first / second : second / first;
}

void main() {
  for (final (name, colors) in [
    ('light', CherryMilk.light),
    ('dark', CherryMilk.dark),
  ]) {
    test('$name text and control colors meet WCAG AA', () {
      final grounds = {
        'surface': colors.surface,
        'background': colors.surfaceContainer,
      };
      for (final MapEntry(key: ground, value: background) in grounds.entries) {
        for (final (role, color) in [
          ('primary text', colors.onSurface),
          ('secondary text', colors.onSurfaceVariant),
          ('brand', colors.primary),
          ('destructive', colors.error),
        ]) {
          expect(
            _contrast(color, background),
            greaterThanOrEqualTo(4.5),
            reason: '$role on $ground',
          );
        }
        expect(_contrast(colors.outline, background), greaterThanOrEqualTo(3));
      }
      for (final (role, foreground, background) in [
        ('on accent', colors.onPrimary, colors.primary),
        ('on error', colors.onError, colors.error),
        ('snack bar', colors.surface, colors.onSurface),
        ('avatar', colors.onSurface, colors.surfaceContainerHighest),
      ]) {
        expect(
          _contrast(foreground, background),
          greaterThanOrEqualTo(4.5),
          reason: role,
        );
      }
      expect(colors.error, isNot(colors.primary));
    });

    testWidgets('$name destructive buttons differ until disabled', (
      tester,
    ) async {
      Color? textColor(String label) => tester
          .renderObject<RenderParagraph>(find.text(label))
          .text
          .style!
          .color;
      await tester.pumpWidget(
        MaterialApp(
          theme: CherryMilk.theme(colors),
          home: Scaffold(
            body: Builder(
              builder: (context) => Column(
                children: [
                  TextButton(
                    style: CherryMilk.destructive(context),
                    onPressed: () {},
                    child: const Text('Delete'),
                  ),
                  TextButton(
                    style: CherryMilk.destructive(context),
                    onPressed: null,
                    child: const Text('Delete off'),
                  ),
                  const TextButton(onPressed: null, child: Text('Plain off')),
                ],
              ),
            ),
          ),
        ),
      );
      expect(textColor('Delete'), colors.error);
      expect(textColor('Delete off'), textColor('Plain off'));
    });
  }

  test('colors are defined only in the theme', () {
    final literal = RegExp(r'Color\(0x|Color\.from|\bColors\.(?!transparent)');
    final offenders = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.endsWith('.dart'))
        .where((file) => !file.path.endsWith('cherry_milk.dart'))
        .where((file) => literal.hasMatch(file.readAsStringSync()))
        .map((file) => file.path);
    expect(offenders, isEmpty);
  });
}
