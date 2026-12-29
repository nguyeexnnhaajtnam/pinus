import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pinus_mobile/app/squircle.dart';

void main() {
  test('the outline is a squircle that fills its square', () {
    const rect = Rect.fromLTWH(10, 20, 120, 120);
    final path = const SquircleBorder().getOuterPath(rect);
    final bounds = path.getBounds();
    expect(bounds.left, moreOrLessEquals(rect.left, epsilon: 0.01));
    expect(bounds.bottom, moreOrLessEquals(rect.bottom, epsilon: 0.01));
    for (var degrees = 1; degrees < 360; degrees += 7) {
      final angle = degrees * pi / 180;
      final edge = Offset.fromDirection(angle, SquircleBorder.reach(angle));
      final x2 = edge.dx * edge.dx, y2 = edge.dy * edge.dy;
      expect(
        x2 + y2 - SquircleBorder.squareness * x2 * y2,
        moreOrLessEquals(1, epsilon: 1e-9),
      );
      expect(path.contains(rect.center + edge * 59.7), isTrue);
      expect(path.contains(rect.center + edge * 60.3), isFalse);
    }
  });
}
