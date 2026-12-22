import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'palette.dart';

/// The light on real gym steel, shared by every drawing of a bar or a plate
/// (handbook 3.8). A round thing needs shading to look round; these shaders
/// draw an object, never a background or a button.
abstract final class Steel {
  static Paint rod(Rect r) =>
      Paint()..shader = ui.Gradient.linear(r.topLeft, r.bottomLeft, PlateColors.rod, PlateColors.rodStops);

  /// Shade across a plate seen from its edge.
  static Paint edge(Rect r) => Paint()
    ..shader = ui.Gradient.linear(
      r.topLeft,
      r.bottomLeft,
      const [
        Color.fromRGBO(0, 0, 0, 0.34),
        Color.fromRGBO(255, 255, 255, 0.2),
        Color.fromRGBO(255, 255, 255, 0.04),
        Color.fromRGBO(0, 0, 0, 0.12),
        Color.fromRGBO(0, 0, 0, 0.42),
      ],
      const [0, 0.16, 0.34, 0.72, 1],
    );

  /// Shade across a round face, from the upper left.
  static Paint face(Rect r) => Paint()
    ..shader = ui.Gradient.linear(
      r.topLeft,
      r.bottomRight,
      const [Color.fromRGBO(255, 255, 255, 0.22), Color.fromRGBO(255, 255, 255, 0), Color.fromRGBO(0, 0, 0, 0.22)],
      const [0, 0.5, 1],
    );

  static void drawRod(Canvas canvas, Rect r, [double radius = 0]) =>
      canvas.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(radius)), rod(r));
}

/// Draws [path] as dashes, for a plate that is not there yet.
void drawDashed(Canvas canvas, Path path, Paint paint, {double on = 4, double off = 5}) {
  for (final m in path.computeMetrics()) {
    for (var d = 0.0; d < m.length; d += on + off) {
      canvas.drawPath(m.extractPath(d, math.min(d + on, m.length)), paint);
    }
  }
}

/// One plate seen at an angle. [x] is the middle of its near face. A [ghost]
/// is only an outline.
void drawDisc(Canvas canvas, double x, double cy, double r, Color color, {double thick = 24, Color? ghost}) {
  final rx = r * 0.2;
  final back = Path()
    ..moveTo(x - thick, cy - r)
    ..arcToPoint(Offset(x - thick, cy + r), radius: Radius.elliptical(rx, r), clockwise: false)
    ..lineTo(x, cy + r);
  if (ghost != null) {
    final line = Paint()
      ..color = ghost
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final top = Path()
      ..moveTo(x - thick, cy - r)
      ..lineTo(x, cy - r);
    drawDashed(canvas, back, line);
    drawDashed(canvas, top, line);
    drawDashed(
      canvas,
      Path()..addOval(Rect.fromCenter(center: Offset(x, cy), width: rx * 2, height: r * 2)),
      line,
    );
    return;
  }
  back
    ..lineTo(x, cy - r)
    ..close();
  final side = Rect.fromLTRB(x - thick - rx, cy - r, x, cy + r);
  Rect oval(double k) => Rect.fromCenter(center: Offset(x, cy), width: rx * 2 * k, height: r * 2 * k);
  canvas
    ..drawPath(back, Paint()..color = color)
    ..drawPath(back, Steel.edge(side))
    ..drawOval(oval(1), Paint()..color = color)
    ..drawOval(oval(1), Steel.face(oval(1)))
    ..drawOval(
      oval(0.86),
      Paint()
        ..color = const Color.fromRGBO(0, 0, 0, 0.22)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    )
    ..drawOval(oval(0.4), Paint()..color = const Color.fromRGBO(0, 0, 0, 0.16))
    ..drawOval(oval(0.26), Steel.rod(oval(0.26)));
}
