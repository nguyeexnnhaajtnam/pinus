import 'package:flutter/material.dart';
import 'package:pinus_mobile/app/cherry_milk.dart';

/// Two overlapping glass squircles, one for each person.
class PinusLogo extends StatelessWidget {
  const PinusLogo({super.key, this.width = 110});
  final double width;

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: 'Pinus logo',
    child: CustomPaint(
      size: Size(width, width * 172 / 197),
      painter: const _LogoPainter(),
    ),
  );
}

class _LogoPainter extends CustomPainter {
  const _LogoPainter();

  @override
  void paint(Canvas canvas, Size size) {
    // Drawn on a 197 by 172 grid.
    canvas.scale(size.width / 197);
    const back = Rect.fromLTWH(0, 0, 131, 131);
    final front = back.shift(const Offset(66, 41));
    const shape = RoundedSuperellipseBorder(
      borderRadius: BorderRadius.all(Radius.circular(46)),
    );
    final backPath = shape.getOuterPath(back);
    final frontPath = shape.getOuterPath(front);
    final both = Path.combine(PathOperation.intersect, backPath, frontPath);

    void fill(Path path, Rect area, List<Color> colors, List<double> stops) =>
        canvas.drawPath(
          path,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: colors,
              stops: stops,
            ).createShader(area),
        );
    fill(backPath, back, CherryMilk.logoBack, const [0.08, 0.42, 0.66]);
    fill(frontPath, front, CherryMilk.logoFront, const [0.3, 0.5, 0.9]);
    fill(both, both.getBounds(), CherryMilk.logoShared, const [0.1, 0.9]);

    final edge = Paint()
      ..color = CherryMilk.logoShared.first.withValues(alpha: 0.4)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    for (final area in [back, front]) {
      canvas.drawPath(shape.getOuterPath(area.deflate(0.8)), edge);
    }
  }

  @override
  bool shouldRepaint(_LogoPainter old) => false;
}

/// The lowercase name, drawn because no font has these letters.
class PinusWordmark extends StatelessWidget {
  const PinusWordmark({super.key, this.width = 133});
  final double width;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'pinus.',
      child: CustomPaint(
        size: Size(width, width * 258 / 695),
        painter: _WordmarkPainter(
          CherryMilk.brandText(context),
          CherryMilk.accent(context),
        ),
      ),
    );
  }
}

class _WordmarkPainter extends CustomPainter {
  const _WordmarkPainter(this.color, this.dot);
  final Color color;
  final Color dot;

  @override
  void paint(Canvas canvas, Size size) {
    // Drawn on a 695 by 258 grid. Letters stand on 183 and rise to 77.
    canvas.scale(size.width / 695);
    final letters = Path()
      // p
      ..moveTo(15, 242)
      ..lineTo(15, 130)
      ..addOval(Rect.fromCircle(center: const Offset(69, 130), radius: 54))
      // i
      ..moveTo(177, 77)
      ..lineTo(177, 183)
      // n
      ..moveTo(236, 183)
      ..lineTo(236, 122)
      ..arcToPoint(const Offset(326, 122), radius: const Radius.circular(45))
      ..lineTo(326, 183)
      // u
      ..moveTo(385, 77)
      ..lineTo(385, 137)
      ..arcToPoint(
        const Offset(478, 137),
        radius: const Radius.circular(46.5),
        clockwise: false,
      )
      ..lineTo(478, 77)
      // s
      ..moveTo(600, 92)
      ..cubicTo(591, 82, 580, 77, 567, 77)
      ..cubicTo(548, 77, 534, 87, 534, 103)
      ..cubicTo(534, 120, 549, 125, 570, 129)
      ..cubicTo(592, 133, 606, 140, 606, 157)
      ..cubicTo(606, 174, 590, 183, 569, 183)
      ..cubicTo(553, 183, 540, 178, 531, 168);
    canvas
      ..drawPath(
        letters,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 30
          ..strokeCap = StrokeCap.round,
      )
      ..drawCircle(const Offset(177, 20), 20, Paint()..color = color)
      ..drawCircle(const Offset(671, 179), 23, Paint()..color = dot);
  }

  @override
  bool shouldRepaint(_WordmarkPainter old) =>
      old.color != color || old.dot != dot;
}
