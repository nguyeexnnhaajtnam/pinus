import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:pinus_mobile/app/squircle.dart';

/// Room around the pin for its shadow.
const pinMargin = 6.0;
const _tail = 7.0;

/// Draws a framed squircle with a small tail that points at the place, holding
/// [photo] or, without one, [icon]. The answer is a PNG at [ratio] pixels per
/// logical pixel.
Future<Uint8List> drawPin({
  required double size,
  required double ratio,
  required Color frame,
  required Color fill,
  required Color mark,
  required Color shadow,
  required IconData icon,
  ui.Image? photo,
}) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)..scale(ratio);
  final box = Rect.fromLTWH(pinMargin, pinMargin, size, size);
  final x = box.center.dx;
  final outline = Path.combine(
    PathOperation.union,
    const SquircleBorder().getOuterPath(box),
    Path()
      ..moveTo(x - _tail, box.bottom - 2)
      ..lineTo(x, box.bottom + _tail)
      ..lineTo(x + _tail, box.bottom - 2)
      ..close(),
  );
  canvas
    ..drawPath(
      outline.shift(const Offset(0, 1.5)),
      Paint()
        ..color = shadow.withValues(alpha: 0.3)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5),
    )
    ..drawPath(outline, Paint()..color = frame);
  final inner = box.deflate(3);
  canvas
    ..save()
    ..clipPath(const SquircleBorder().getOuterPath(inner))
    ..drawRect(inner, Paint()..color = fill);
  if (photo != null) {
    paintImage(
      canvas: canvas,
      rect: inner,
      image: photo,
      fit: BoxFit.cover,
      filterQuality: FilterQuality.medium,
    );
  } else {
    final glyph = TextPainter(
      textDirection: TextDirection.ltr,
      text: TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(
          fontFamily: icon.fontFamily,
          package: icon.fontPackage,
          fontSize: size * 0.5,
          color: mark,
        ),
      ),
    )..layout();
    glyph
      ..paint(canvas, inner.center - Offset(glyph.width / 2, glyph.height / 2))
      ..dispose();
  }
  canvas.restore();
  final picture = recorder.endRecording();
  final image = await picture.toImage(
    ((size + pinMargin * 2) * ratio).ceil(),
    ((size + _tail + pinMargin * 2) * ratio).ceil(),
  );
  picture.dispose();
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return bytes!.buffer.asUint8List();
}
