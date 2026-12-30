import 'package:flutter/material.dart';
import 'package:pinus_mobile/app/cherry_milk.dart';

export 'package:pinus_mobile/features/auth/domain/social_login.dart'
    show SocialLoginProvider;

/// The Google button from the approved mockup. Google's branding guidelines
/// allow only their own white, black, or gray fills, so check this before the
/// app is submitted for review.
class GoogleButton extends StatelessWidget {
  const GoogleButton({
    super.key,
    required this.onPressed,
    this.loading = false,
  });
  final VoidCallback? onPressed;
  final bool loading;

  @override
  Widget build(BuildContext context) => FilledButton(
    style: FilledButton.styleFrom(
      foregroundColor: CherryMilk.googleText,
      disabledForegroundColor: CherryMilk.googleText,
      backgroundColor: Colors.transparent,
      disabledBackgroundColor: Colors.transparent,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      backgroundBuilder: (context, states, child) => DecoratedBox(
        decoration: const ShapeDecoration(
          shape: StadiumBorder(),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment(-0.92, 2.9),
            colors: CherryMilk.googleFill,
          ),
        ),
        child: child,
      ),
    ),
    onPressed: onPressed,
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        SizedBox.square(
          dimension: 29,
          child: loading
              ? const Padding(
                  padding: EdgeInsets.all(4),
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: CherryMilk.googleText,
                    semanticsLabel: 'Signing in',
                  ),
                )
              : const CustomPaint(painter: _GooglePainter()),
        ),
        const SizedBox(width: 22),
        const Flexible(child: Text('Continue with Google')),
      ],
    ),
  );
}

class _GooglePainter extends CustomPainter {
  const _GooglePainter();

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
      canvas.drawPath(part, Paint()..color = CherryMilk.googleMark[index]);
    }
  }

  @override
  bool shouldRepaint(_GooglePainter old) => false;
}
