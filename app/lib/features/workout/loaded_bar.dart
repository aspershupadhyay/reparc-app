import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/motion.dart';
import '../../core/palette.dart';
import '../../core/theme.dart';
import '../../core/tokens.dart';
import '../../domain/plates.dart';

/// The weight as the real thing: a bar with the plates on it, or a dumbbell
/// (handbook 4.15).
///
/// - Plate sizes follow real plates, so the drawing matches the rack.
/// - Plates slide on and off when the weight changes.
/// - The bar bends as the weight nears the user's best ([effort] 1).
/// - With a [gap], the middle stays open for the ring clock.
///
/// The drawing never stands alone: the screen also shows the weight and the
/// plates as text.
class LoadedBar extends StatefulWidget {
  const LoadedBar({
    super.key,
    required this.kind,
    required this.unit,
    this.load,
    this.weight,
    this.effort = 0,
    this.gap = 0,
    this.height = 132,
  });

  final LoadKind kind;
  final String unit;

  /// The plates, for a bar.
  final BarLoad? load;

  /// The number on a dumbbell.
  final double? weight;

  /// Weight as a share of the best estimate, 0 to 1. 0 when not known.
  final double effort;

  /// Width kept free in the middle.
  final double gap;
  final double height;

  @override
  State<LoadedBar> createState() => _LoadedBarState();
}

/// One plate on its way from one place to another on the sleeve.
class _Plate {
  const _Plate(this.weight, this.x0, this.x1, this.w0, this.w1, this.a0, this.a1);
  final double weight;

  /// Distance of the inner face from the collar, at the start and the end.
  final double x0, x1;
  final double w0, w1;

  /// Opacity at the start and the end.
  final double a0, a1;

  double x(double t) => x0 + (x1 - x0) * t;
  double w(double t) => w0 + (w1 - w0) * t;
  double a(double t) => a0 + (a1 - a0) * t;
}

class _LoadedBarState extends State<LoadedBar> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: Motion.expanded, value: 1);

  /// No move is running: everything is in its place.
  bool _still = true;
  List<_Plate> _plates = const [];
  double _room = 0;
  double _bend0 = 0;
  double _bend1 = 0;
  double _size0 = 0;
  double _size1 = 0;

  double get _t => _still ? 1 : Motion.enter.transform(_c.value);

  static double _bendFor(double effort) {
    // Flat to half of the user's best, then more and more.
    final e = ((effort - 0.5) / 0.5).clamp(0.0, 1.0);
    return 0.07 * e * e;
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(LoadedBar old) {
    super.didUpdateWidget(old);
    final same =
        old.kind == widget.kind &&
        old.unit == widget.unit &&
        old.weight == widget.weight &&
        old.effort == widget.effort &&
        _sameList(old.load?.perSide, widget.load?.perSide);
    if (!same) _retarget(animate: old.kind == widget.kind && old.unit == widget.unit && !reduceMotion(context));
  }

  static bool _sameList(List<double>? a, List<double>? b) {
    if (a == null || b == null) return a == b;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  /// Plans the move from what is on screen now to the new weight.
  void _retarget({required bool animate}) {
    final t = _t;
    final now = [
      for (final p in _plates)
        if (p.a(t) > 0.02) (weight: p.weight, x: p.x(t), w: p.w(t), a: p.a(t)),
    ];
    final bend = _bend0 + (_bend1 - _bend0) * t;
    final size = _size0 + (_size1 - _size0) * t;
    final to = _layout(widget.load?.perSide ?? const [], widget.unit, _room);
    final next = <_Plate>[];
    // Plates that stay keep their place in line; the rest slide off or on.
    var i = 0;
    for (final p in to) {
      final j = animate ? now.indexWhere((n) => n.weight == p.weight, i) : -1;
      if (j < 0) {
        next.add(_Plate(p.weight, animate ? p.x + 56 : p.x, p.x, p.w, p.w, animate ? 0 : 1, 1));
        continue;
      }
      for (final gone in now.sublist(i, j)) {
        next.add(_Plate(gone.weight, gone.x, gone.x + 56, gone.w, gone.w, gone.a, 0));
      }
      final n = now[j];
      next.add(_Plate(p.weight, n.x, p.x, n.w, p.w, n.a, 1));
      i = j + 1;
    }
    if (animate) {
      for (final gone in now.sublist(math.min(i, now.length))) {
        next.add(_Plate(gone.weight, gone.x, gone.x + 56, gone.w, gone.w, gone.a, 0));
      }
    }
    _plates = next;
    _bend1 = _bendFor(widget.effort);
    _bend0 = animate ? bend : _bend1;
    _size1 = _dumbbellSize(widget.weight, widget.unit);
    _size0 = animate ? size : _size1;
    _still = !animate;
    if (animate) _c.forward(from: 0);
  }

  /// Places plates side by side from the collar out. Many plates get
  /// thinner, so the bar always fits.
  static List<({double weight, double x, double w})> _layout(List<double> perSide, String unit, double room) {
    const gap = 1.5;
    final widths = [for (final p in perSide) _thickness(p, unit)];
    final total = widths.fold(0.0, (a, w) => a + w + gap);
    final k = total > room && total > 0 ? room / total : 1.0;
    final out = <({double weight, double x, double w})>[];
    var x = 0.0;
    for (final (i, p) in perSide.indexed) {
      out.add((weight: p, x: x, w: math.max(widths[i] * k, 2)));
      x += widths[i] * k + gap * k;
    }
    return out;
  }

  /// Drawn thickness in logical pixels, from real steel plates.
  static double _thickness(double p, String unit) {
    final kg = unit == 'lb' ? p * 0.4536 : p;
    if (kg >= 24) return 17;
    if (kg >= 18) return 15;
    if (kg >= 14) return 14;
    if (kg >= 9) return 13;
    if (kg >= 4) return 11;
    return kg >= 2 ? 9 : 7;
  }

  /// Head size of a dumbbell, 0 to 1, from its weight.
  static double _dumbbellSize(double? w, String unit) {
    if (w == null) return 0.35;
    final kg = unit == 'lb' ? w * 0.4536 : w;
    return math.pow((kg / 50).clamp(0.0, 1.0), 0.45).toDouble().clamp(0.22, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.kind == LoadKind.none) return SizedBox(height: widget.height);
    return Semantics(
      image: true,
      label: _semantics(),
      child: SizedBox(
        height: widget.height,
        width: double.infinity,
        child: LayoutBuilder(
          builder: (context, box) {
            final room = _BarPainter.plateRoom(box.maxWidth, widget.gap);
            if (room != _room) {
              // The first layout, or a new width: no slide.
              _room = room;
              _retarget(animate: false);
            }
            return AnimatedBuilder(
              animation: _c,
              builder: (context, _) {
                final t = _t;
                return CustomPaint(
                  painter: _BarPainter(
                    kind: widget.kind,
                    unit: widget.unit,
                    gap: widget.gap,
                    plates: [
                      for (final p in _plates) (weight: p.weight, x: p.x(t), w: p.w(t), a: p.a(t)),
                    ],
                    bend: _bend0 + (_bend1 - _bend0) * t,
                    size01: _size0 + (_size1 - _size0) * t,
                    number: widget.kind == LoadKind.dumbbell && widget.weight != null ? fmtNum(widget.weight) : null,
                    style: Theme.of(context).textTheme.titleSmall!.weight(FontWeight.w700).tabular,
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }

  String _semantics() {
    if (widget.kind == LoadKind.dumbbell) {
      return widget.weight == null ? 'Dumbbell' : 'Dumbbell, ${speakWithUnit(widget.weight, widget.unit)}';
    }
    final b = widget.load;
    if (b == null) return 'Bar';
    final bar = 'Bar ${plateText(b.bar)} ${widget.unit}';
    return b.perSide.isEmpty ? '$bar, no plates' : '$bar, each side ${b.perSide.map(plateText).join(', ')}';
  }
}

class _BarPainter extends CustomPainter {
  _BarPainter({
    required this.kind,
    required this.unit,
    required this.gap,
    required this.plates,
    required this.bend,
    required this.size01,
    required this.number,
    required this.style,
  });

  final LoadKind kind;
  final String unit;
  final double gap;
  final List<({double weight, double x, double w, double a})> plates;

  /// Droop of each side, in radians.
  final double bend;
  final double size01;
  final String? number;
  final TextStyle style;

  static const _shaft = 14.0; // bare bar between the middle and the collar
  static const _collar = 5.0;
  static const _clip = 9.0;
  static const _end = 14.0; // sleeve past the clip
  static const _margin = 10.0;

  static double plateRoom(double width, double gap) {
    final shaft = gap > 0 ? _shaft : width * 0.2;
    return math.max(8, (width - gap) / 2 - shaft - _collar - _clip - _end - _margin);
  }

  /// Drawn height of a plate as a share of the biggest one, from real
  /// calibrated plates (450 mm for 20 and 25 kg).
  static double _diameter(double p, String unit) {
    if (unit == 'lb') {
      return switch (p) {
        >= 45 => 1,
        >= 35 => 0.84,
        >= 25 => 0.7,
        >= 10 => 0.54,
        >= 5 => 0.43,
        _ => 0.35,
      };
    }
    return switch (p) {
      >= 20 => 1,
      >= 15 => 0.89,
      >= 10 => 0.74,
      >= 5 => 0.54,
      >= 2.5 => 0.43,
      _ => 0.35,
    };
  }

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    if (kind == LoadKind.dumbbell) return _dumbbell(canvas, size, c);
    final shaft = gap > 0 ? _shaft : size.width * 0.2;
    // The bar curves down from the middle; each sleeve then carries on
    // straight, so the plates lean out with it.
    final reach = gap / 2 + shaft;
    final drop = reach * math.tan(bend) / 2;
    for (final side in const [1.0, -1.0]) {
      canvas
        ..save()
        ..translate(c.dx, c.dy - drop * 0.5)
        ..scale(side, 1);
      final curve = Path()
        ..moveTo(gap / 2, gap == 0 ? 0 : drop * math.pow(gap / 2 / reach, 2))
        ..quadraticBezierTo((gap / 2 + reach) / 2, gap == 0 ? 0 : drop * 0.86, reach, drop);
      canvas.drawPath(
        curve,
        Paint()
          ..color = PlateColors.steel
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6,
      );
      canvas
        ..translate(reach, drop)
        ..rotate(bend);
      _side(canvas, size, shaft);
      canvas.restore();
    }
  }

  /// One sleeve with its plates, from the collar at x 0 outward.
  void _side(Canvas canvas, Size size, double shaft) {
    final steel = Paint()..color = PlateColors.steel;
    final shade = Paint()..color = PlateColors.collar;
    if (kind == LoadKind.ezBar) {
      // The bent grip of an EZ bar.
      canvas.drawPath(
        Path()
          ..moveTo(-shaft, 0)
          ..lineTo(-shaft * 0.65, -6)
          ..lineTo(-shaft * 0.3, 6)
          ..lineTo(0, 0),
        Paint()
          ..color = PlateColors.steel
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6
          ..strokeJoin = StrokeJoin.round,
      );
    }
    const sleeve = _collar;
    final sleeveEnd = sleeve + plateRoom(size.width, gap) + _clip + _end;
    canvas
      ..drawRRect(
        RRect.fromLTRBAndCorners(
          sleeve,
          -5,
          sleeveEnd,
          5,
          topRight: const Radius.circular(3),
          bottomRight: const Radius.circular(3),
        ),
        steel,
      )
      ..drawRRect(RRect.fromLTRBR(0, -11, sleeve, 11, const Radius.circular(2)), shade);

    // Plates, nearest the collar first.
    final maxH = size.height / math.cos(bend) - 6;
    var outer = sleeve + 1.5;
    for (final p in plates) {
      if (p.a <= 0) continue;
      final h = maxH * _diameter(p.weight, unit);
      final x = sleeve + 1.5 + p.x;
      final r = RRect.fromLTRBR(x, -h / 2, x + p.w, h / 2, Radius.circular(math.min(4, p.w / 3)));
      final color = PlateColors.of(p.weight, unit);
      canvas.drawRRect(r, Paint()..color = color.withValues(alpha: p.a));
      if (p.w >= 6) {
        // The raised rim and hub of a steel plate, seen from the side.
        final line = Paint()
          ..color = Colors.black.withValues(alpha: 0.22 * p.a)
          ..strokeWidth = 1.5;
        canvas
          ..drawLine(Offset(x + p.w * 0.72, -h / 2 + 4), Offset(x + p.w * 0.72, h / 2 - 4), line)
          ..drawLine(
            Offset(x + p.w * 0.3, -h / 2 + 4),
            Offset(x + p.w * 0.3, h / 2 - 4),
            line..color = Colors.white.withValues(alpha: 0.28 * p.a),
          );
      }
      outer = math.max(outer, x + (p.w + 1.5) * p.a);
    }
    // The clip that holds them on.
    if (plates.any((p) => p.a > 0)) {
      canvas.drawRRect(RRect.fromLTRBR(outer, -9, outer + _clip, 9, const Radius.circular(2.5)), shade);
    }
  }

  void _dumbbell(Canvas canvas, Size size, Offset c) {
    final room = (size.width - gap) / 2 - 8;
    final h = (size.height - 8) * (0.36 + 0.64 * size01);
    final w = math.min(room - 14, h * 0.74);
    // The handle, left open in the middle for the clock.
    final steel = Paint()..color = PlateColors.steel;
    canvas
      ..drawRect(Rect.fromLTRB(c.dx - gap / 2 - 16, c.dy - 6, c.dx - gap / 2, c.dy + 6), steel)
      ..drawRect(Rect.fromLTRB(c.dx + gap / 2, c.dy - 6, c.dx + gap / 2 + 16, c.dy + 6), steel);
    if (gap <= 0) canvas.drawRect(Rect.fromCenter(center: c, width: 32, height: 12), steel);
    for (final side in const [1.0, -1.0]) {
      final inner = c.dx + side * (gap / 2 + 12);
      final x0 = side > 0 ? inner : inner - w;
      final rect = Rect.fromLTWH(x0, c.dy - h / 2, w, h);
      // A hex head from the side: cut corners, with the flat faces marked.
      final cut = math.min(w, h) * 0.2;
      final head = Path()
        ..moveTo(rect.left + cut, rect.top)
        ..lineTo(rect.right - cut, rect.top)
        ..lineTo(rect.right, rect.top + cut)
        ..lineTo(rect.right, rect.bottom - cut)
        ..lineTo(rect.right - cut, rect.bottom)
        ..lineTo(rect.left + cut, rect.bottom)
        ..lineTo(rect.left, rect.bottom - cut)
        ..lineTo(rect.left, rect.top + cut)
        ..close();
      canvas
        ..drawPath(head, Paint()..color = PlateColors.rubber)
        ..drawPath(
          head,
          Paint()
            ..color = PlateColors.rubberEdge
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5,
        );
      final face = Paint()
        ..color = PlateColors.rubberEdge.withValues(alpha: 0.45)
        ..strokeWidth = 1;
      for (final y in [rect.top + h * 0.27, rect.bottom - h * 0.27]) {
        canvas.drawLine(Offset(rect.left, y), Offset(rect.right, y), face);
      }
      if (number != null) {
        final tp = TextPainter(
          text: TextSpan(
            text: number,
            style: style.copyWith(color: Colors.white),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        final k = math.min(1.0, (w - 6) / tp.width);
        canvas
          ..save()
          ..translate(rect.center.dx, rect.center.dy)
          ..scale(k);
        tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
        canvas.restore();
        tp.dispose();
      }
    }
  }

  @override
  bool shouldRepaint(_BarPainter old) => true;
}
