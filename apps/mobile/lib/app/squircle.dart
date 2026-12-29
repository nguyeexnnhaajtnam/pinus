import 'dart:math';

import 'package:flutter/material.dart';

/// The memory tile silhouette: a squircle, x² + y² - s·x²y² = 1.
///
/// Its sides bow gently instead of running straight, as in the approved
/// reference. [squareness] was fitted to that image, where this curve is a
/// closer match than ClipRSuperellipse or a plain |x|^n + |y|^n = 1.
class SquircleBorder extends ShapeBorder {
  const SquircleBorder();

  /// Zero gives a circle and one gives a square.
  static const squareness = 0.77;

  /// Distance from the center to the unit curve at [angle].
  static double reach(double angle) {
    final product = pow(sin(angle) * cos(angle), 2) * squareness;
    return product < 1e-9
        ? 1
        : sqrt((1 - sqrt(1 - 4 * product)) / (2 * product));
  }

  // The unit curve, shared by every tile.
  static final List<Offset> _outline = [
    for (var step = 0; step < 144; step++)
      Offset.fromDirection(step * pi / 72, reach(step * pi / 72)),
  ];

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.zero;

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) =>
      Path()..addPolygon([
        for (final point in _outline)
          rect.center +
              Offset(point.dx * rect.width / 2, point.dy * rect.height / 2),
      ], true);

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      getOuterPath(rect, textDirection: textDirection);

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {}

  @override
  ShapeBorder scale(double t) => this;
}

/// Clips a memory thumbnail to the shared tile silhouette.
class SquircleClip extends StatelessWidget {
  const SquircleClip({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => ClipPath(
    clipper: const ShapeBorderClipper(shape: SquircleBorder()),
    child: child,
  );
}
