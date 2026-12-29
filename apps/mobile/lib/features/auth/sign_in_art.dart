import 'package:flutter/material.dart';
import 'package:pinus_mobile/app/cherry_milk.dart';
import 'package:pinus_mobile/app/squircle.dart';

/// Three memories in the Space grid's shape and spacing: a view, the two of
/// you, and a place.
class SignInArt extends StatelessWidget {
  const SignInArt({super.key, required this.width});
  final double width;

  static const _gap = 12.0;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final tile = (width - _gap * 2) / 3;
    Widget square(double size, Color color, Widget child) => SizedBox.square(
      dimension: size,
      child: SquircleClip(
        child: ColoredBox(color: color, child: child),
      ),
    );
    return ExcludeSemantics(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          square(
            tile * 2 + _gap,
            colors.surfaceContainerHighest,
            CustomPaint(painter: _ViewPainter(colors)),
          ),
          const SizedBox(width: _gap),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              square(
                tile,
                colors.surfaceContainerHighest,
                CustomPaint(painter: _PairPainter(colors)),
              ),
              const SizedBox(height: _gap),
              square(
                tile,
                colors.primary,
                Icon(Icons.place, size: tile * 0.4, color: colors.onPrimary),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ViewPainter extends CustomPainter {
  const _ViewPainter(this.colors);
  final ColorScheme colors;

  @override
  void paint(Canvas canvas, Size size) {
    final Size(width: w, height: h) = size;
    final paint = Paint()..color = colors.primary;
    canvas.drawCircle(Offset(w * 0.66, h * 0.36), w * 0.12, paint);
    Color ridge(double strength) =>
        Color.lerp(colors.surfaceContainerHighest, colors.primary, strength)!;
    canvas.drawPath(
      Path()
        ..moveTo(0, h * 0.62)
        ..cubicTo(w * 0.2, h * 0.42, w * 0.36, h * 0.46, w * 0.54, h * 0.62)
        ..cubicTo(w * 0.7, h * 0.74, w * 0.84, h * 0.62, w, h * 0.56)
        ..lineTo(w, h)
        ..lineTo(0, h)
        ..close(),
      paint..color = ridge(0.25),
    );
    canvas.drawPath(
      Path()
        ..moveTo(0, h * 0.84)
        ..cubicTo(w * 0.28, h * 0.84, w * 0.5, h * 0.66, w, h * 0.74)
        ..lineTo(w, h)
        ..lineTo(0, h)
        ..close(),
      paint..color = ridge(0.55),
    );
  }

  @override
  bool shouldRepaint(_ViewPainter old) => old.colors != colors;
}

class _PairPainter extends CustomPainter {
  const _PairPainter(this.colors);
  final ColorScheme colors;

  @override
  void paint(Canvas canvas, Size size) {
    final radius = size.width * 0.17;
    final center = size.center(Offset.zero);
    final offset = Offset(radius * 0.72, 0);
    canvas.drawCircle(
      center + offset,
      radius,
      Paint()..color = colors.onSurface,
    );
    canvas.drawCircle(center - offset, radius, Paint()..color = colors.primary);
  }

  @override
  bool shouldRepaint(_PairPainter old) => old.colors != colors;
}

/// Google's "G" in its own colors, or in the button's color when disabled.
class GoogleMark extends StatelessWidget {
  const GoogleMark({super.key, required this.enabled});
  final bool enabled;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _GooglePainter(enabled ? null : IconTheme.of(context).color),
  );
}

class _GooglePainter extends CustomPainter {
  const _GooglePainter(this.tint);
  final Color? tint;

  // Drawn on a 48-unit square.
  static final _parts = [
    Path()
      ..moveTo(24, 9.5)
      ..relativeCubicTo(3.54, 0, 6.71, 1.22, 9.21, 3.6)
      ..relativeLineTo(6.85, -6.85)
      ..cubicTo(35.9, 2.38, 30.47, 0, 24, 0)
      ..cubicTo(14.62, 0, 6.51, 5.38, 2.56, 13.22)
      ..relativeLineTo(7.98, 6.19)
      ..cubicTo(12.43, 13.72, 17.74, 9.5, 24, 9.5)
      ..close(),
    Path()
      ..moveTo(46.98, 24.55)
      ..relativeCubicTo(0, -1.57, -0.15, -3.09, -0.38, -4.55)
      ..lineTo(24, 20)
      ..relativeLineTo(0, 9.02)
      ..relativeLineTo(12.94, 0)
      ..relativeCubicTo(-0.58, 2.96, -2.26, 5.48, -4.78, 7.18)
      ..relativeLineTo(7.73, 6)
      ..relativeCubicTo(4.51, -4.18, 7.09, -10.36, 7.09, -17.65)
      ..close(),
    Path()
      ..moveTo(10.53, 28.59)
      ..relativeCubicTo(-0.48, -1.45, -0.76, -2.99, -0.76, -4.59)
      ..relativeCubicTo(0, -1.6, 0.27, -3.14, 0.76, -4.59)
      ..relativeLineTo(-7.98, -6.19)
      ..cubicTo(0.92, 16.46, 0, 20.12, 0, 24)
      ..relativeCubicTo(0, 3.88, 0.92, 7.54, 2.56, 10.78)
      ..close(),
    Path()
      ..moveTo(24, 48)
      ..relativeCubicTo(6.48, 0, 11.93, -2.13, 15.89, -5.81)
      ..relativeLineTo(-7.73, -6)
      ..relativeCubicTo(-2.15, 1.45, -4.92, 2.3, -8.16, 2.3)
      ..relativeCubicTo(-6.26, 0, -11.57, -4.22, -13.47, -9.91)
      ..relativeLineTo(-7.98, 6.19)
      ..cubicTo(6.51, 42.62, 14.62, 48, 24, 48)
      ..close(),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 48);
    for (final (index, part) in _parts.indexed) {
      canvas.drawPath(
        part,
        Paint()..color = tint ?? CherryMilk.googleMark[index],
      );
    }
  }

  @override
  bool shouldRepaint(_GooglePainter old) => old.tint != tint;
}
