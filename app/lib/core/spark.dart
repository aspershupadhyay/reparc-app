import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'palette.dart';
import 'steel.dart';

/// The small picture beside a number: the last days as bars or as a line, or
/// a dashed line when there is nothing to draw. The number and its text say
/// the same, so a screen reader skips it.
class Spark extends StatelessWidget {
  const Spark.bars(this.values, {super.key}) : line = false;
  const Spark.line(this.values, {super.key}) : line = true;
  const Spark.none({super.key}) : values = const [], line = false;

  final List<double> values;
  final bool line;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: RepaintBoundary(
      child: CustomPaint(size: const Size(64, 44), painter: _SparkPainter(values, line, context.pal)),
    ),
  );
}

class _SparkPainter extends CustomPainter {
  _SparkPainter(this.values, this.line, this.pal);
  final List<double> values;
  final bool line;
  final Palette pal;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty) {
      drawDashed(
        canvas,
        Path()
          ..moveTo(3, 38)
          ..lineTo(61, 38),
        Paint()
          ..color = pal.inkSoft
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
      return;
    }
    if (!line) {
      final hi = values.fold(1.0, math.max);
      for (final (i, v) in values.indexed) {
        final h = math.max(2.0, 42 * v / hi);
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(i * 9.3 + 0.5, 43 - h, 6, h), const Radius.circular(2)),
          Paint()..color = i == values.length - 1 ? pal.ink : pal.bar,
        );
      }
      return;
    }
    final lo = values.reduce(math.min), hi = values.reduce(math.max);
    final at = [
      for (final (i, v) in values.indexed)
        Offset(3 + 58 * i / math.max(1, values.length - 1), 38 - 32 * (v - lo) / (hi == lo ? 1 : hi - lo)),
    ];
    canvas
      ..drawPath(
        Path()..addPolygon(at, false),
        Paint()
          ..color = pal.bar
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      )
      ..drawCircle(at.last, 3.6, Paint()..color = pal.ink);
  }

  @override
  bool shouldRepaint(_SparkPainter o) => o.values != values || o.line != line || o.pal != pal;
}
