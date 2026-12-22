import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/palette.dart';

/// Two rings around one clock (handbook 4.13), on the same picture as the
/// bar, 390 wide.
///
/// The outer ring is the whole workout: one dash for each set, in order,
/// bright when it is done. The inner ring is the set or the rest now.
class ClockRings extends StatelessWidget {
  const ClockRings({super.key, required this.done, required this.part, required this.scale});

  /// Every set of the workout, done or not.
  final List<bool> done;

  /// The inner ring, 0 to 1.
  final Animation<double> part;

  /// Screen pixels for one pixel of the picture.
  final double scale;

  /// Half the width the rings take, on the picture.
  static const reach = 78.5;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return SizedBox.square(
      dimension: reach * 2 * scale,
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _Outer(done: done, scale: scale, ink: p.ink, track: p.track),
          foregroundPainter: _Inner(part: part, scale: scale, ink: p.ink, track: p.track),
        ),
      ),
    );
  }
}

const _top = -math.pi / 2;

class _Outer extends CustomPainter {
  _Outer({required this.done, required this.scale, required this.ink, required this.track});
  final List<bool> done;
  final double scale;
  final Color ink, track;

  @override
  void paint(Canvas canvas, Size size) {
    if (done.isEmpty) return;
    canvas
      ..translate(size.width / 2, size.height / 2)
      ..scale(scale);
    const r = 76.0, around = 2 * math.pi * r;
    final n = done.length, dash = math.max(1.0, around / n - 11) / r;
    final box = Rect.fromCircle(center: Offset.zero, radius: r);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      // With very many sets the dashes would touch, so they get thinner.
      ..strokeWidth = math.min(5, math.max(1.5, around / n * 0.5));
    for (final (i, on) in done.indexed) {
      canvas.drawArc(
        box,
        _top + i / n * 2 * math.pi + 2.4 * math.pi / 180,
        dash,
        false,
        line..color = on ? ink : track,
      );
    }
  }

  @override
  bool shouldRepaint(_Outer o) {
    if (o.ink != ink || o.track != track || o.scale != scale || o.done.length != done.length) return true;
    for (var i = 0; i < done.length; i++) {
      if (o.done[i] != done[i]) return true;
    }
    return false;
  }
}

class _Inner extends CustomPainter {
  _Inner({required this.part, required this.scale, required this.ink, required this.track}) : super(repaint: part);
  final Animation<double> part;
  final double scale;
  final Color ink, track;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..translate(size.width / 2, size.height / 2)
      ..scale(scale);
    const r = 64.0;
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8
      ..color = track;
    canvas.drawCircle(Offset.zero, r, line);
    final v = part.value.clamp(0.0, 1.0);
    if (v <= 0) return;
    canvas.drawArc(
      Rect.fromCircle(center: Offset.zero, radius: r),
      _top,
      2 * math.pi * v,
      false,
      line
        ..color = ink
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_Inner o) => o.ink != ink || o.track != track || o.scale != scale;
}
