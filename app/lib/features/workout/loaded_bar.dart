import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/motion.dart';
import '../../core/palette.dart';
import '../../core/steel.dart';
import '../../core/theme.dart';
import '../../domain/plates.dart';

/// The weight as the real thing: a bar with the plates on it, a dumbbell, or
/// a weight stack (handbook 4.15). Drawn as in the accepted prototype, on a
/// picture 390 wide.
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
    this.height = 168,
    this.bend,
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

  /// Degrees each side hangs down. Worked out from [effort] when null; the
  /// end of a workout lets the bar swing with it.
  final double? bend;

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
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 420), value: 1);

  /// No move is running: everything is in its place.
  bool _still = true;
  List<_Plate> _plates = const [];
  double _room = 0;
  double _bend0 = 0;
  double _bend1 = 0;
  double _size0 = 0;
  double _size1 = 0;

  /// Plates shoot a little past their place and seat.
  double get _t => _still ? 1 : const Cubic(0.22, 1.25, 0.36, 1).transform(_c.value);

  static double _bendFor(double effort) {
    // Flat to half of the user's best, then more and more.
    final e = ((effort - 0.5) / 0.5).clamp(0.0, 1.0);
    return 3.6 * math.pi / 180 * e * e;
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
        next.add(_Plate(p.weight, animate ? p.x + 70 : p.x, p.x, p.w, p.w, animate ? 0 : 1, 1));
        continue;
      }
      for (final gone in now.sublist(i, j)) {
        next.add(_Plate(gone.weight, gone.x, gone.x + 64, gone.w, gone.w, gone.a, 0));
      }
      final n = now[j];
      next.add(_Plate(p.weight, n.x, p.x, n.w, p.w, n.a, 1));
      i = j + 1;
    }
    if (animate) {
      for (final gone in now.sublist(math.min(i, now.length))) {
        next.add(_Plate(gone.weight, gone.x, gone.x + 64, gone.w, gone.w, gone.a, 0));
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
    final widths = [for (final p in perSide) plateThickness(p, unit)];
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

  /// Head size of a dumbbell, 0 to 1, from its weight.
  static double _dumbbellSize(double? w, String unit) {
    if (w == null) return 0.35;
    final kg = unit == 'lb' ? w * 0.4536 : w;
    return math.pow((kg / 50).clamp(0.0, 1.0), 0.45).toDouble();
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
            // The picture is 390 wide whatever the screen; the clock's gap is
            // given in screen pixels.
            final k = box.maxWidth / 390, gap = k <= 0 ? 0.0 : widget.gap / k;
            final room = _BarPainter.plateRoom(gap);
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
                    gap: gap,
                    weight: widget.weight ?? 0,
                    soft: context.pal.inkSoft,
                    plates: [
                      for (final p in _plates) (weight: p.weight, x: p.x(t), w: p.w(t), a: p.a(t)),
                    ],
                    bend: widget.bend == null ? _bend0 + (_bend1 - _bend0) * t : widget.bend! * math.pi / 180,
                    size01: _size0 + (_size1 - _size0) * t,
                    number: widget.kind == LoadKind.dumbbell && widget.weight != null ? fmtNum(widget.weight) : null,
                    style: Theme.of(context).textTheme.labelLarge!.weight(FontWeight.w700).tabular,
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
    if (widget.kind == LoadKind.dumbbell || widget.kind == LoadKind.stack) {
      final what = widget.kind == LoadKind.stack ? 'Weight stack' : 'Dumbbell';
      return widget.weight == null ? what : '$what, ${speakWithUnit(widget.weight, widget.unit)}';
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
    required this.weight,
    required this.plates,
    required this.bend,
    required this.size01,
    required this.number,
    required this.style,
    required this.soft,
  });

  final LoadKind kind;
  final String unit;
  final double gap, weight;
  final List<({double weight, double x, double w, double a})> plates;

  /// Droop of each side, in radians.
  final double bend;
  final double size01;
  final String? number;
  final TextStyle style;
  final Color soft;

  /// Where the sleeves start, from the middle.
  static double reach(double gap) => math.max(84, gap > 0 ? gap / 2 + 14 : 84);
  static double plateRoom(double gap) => math.max(8, 195 - reach(gap) - 36);

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 390;
    if (k <= 0) return;
    canvas.scale(k);
    final h = size.height / k;
    canvas.translate(195, h / 2);
    switch (kind) {
      case LoadKind.dumbbell:
        _dumbbell(canvas);
      case LoadKind.stack:
        _stack(canvas, h);
      case LoadKind.barbell || LoadKind.ezBar:
        _bar(canvas, h);
      case LoadKind.none:
    }
  }

  void _bar(Canvas canvas, double h) {
    // The bar curves down from the middle; each sleeve then carries on
    // straight, so the plates lean out with it.
    final r = reach(gap), drop = r * math.tan(bend) / 2, g2 = gap / 2;
    final curve = Path();
    if (gap > 4) {
      curve
        ..moveTo(g2, drop * (g2 / r) * (g2 / r))
        ..lineTo(r, drop);
    } else if (kind == LoadKind.ezBar) {
      // The bent grip of an EZ bar.
      curve
        ..moveTo(0, 0)
        ..lineTo(r * 0.16, 0)
        ..lineTo(r * 0.38, 9)
        ..lineTo(r * 0.62, -3)
        ..lineTo(r * 0.8, drop)
        ..lineTo(r, drop);
    } else {
      curve
        ..moveTo(0, 0)
        ..quadraticBezierTo(r / 2, 0, r, drop);
    }
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round;
    for (final side in const [1.0, -1.0]) {
      canvas
        ..save()
        ..translate(0, -drop / 2)
        ..scale(side, 1)
        ..drawPath(
          curve,
          line
            ..color = PlateColors.rod.first
            ..strokeWidth = 7,
        )
        ..drawPath(
          curve.shift(const Offset(0, -1)),
          line
            ..color = PlateColors.shine
            ..strokeWidth = 2.4,
        )
        ..translate(r, drop)
        ..rotate(bend);
      _sleeve(canvas, h);
      canvas.restore();
    }
  }

  /// One sleeve with its plates, from the collar at x 0 outward.
  void _sleeve(Canvas canvas, double h) {
    final room = plateRoom(gap), tall = math.min(h - 12, 146.0);
    Steel.drawRod(canvas, Rect.fromLTWH(5, -5.5, room + 22, 11), 2.5);
    Steel.drawRod(canvas, const Rect.fromLTWH(0, -12, 6, 24), 2);
    var outer = 6.5;
    for (final p in plates) {
      if (p.a <= 0) continue;
      final hh = tall * plateDiameter(p.weight, unit);
      final box = Rect.fromLTWH(6.5 + p.x, -hh / 2, p.w, hh);
      final r = RRect.fromRectAndRadius(box, Radius.circular(math.min(3.5, p.w / 3)));
      final a = p.a.clamp(0.0, 1.0);
      if (a < 1) canvas.saveLayer(box.inflate(1), Paint()..color = Color.fromRGBO(0, 0, 0, a));
      canvas
        ..drawRRect(r, Paint()..color = PlateColors.of(p.weight, unit))
        ..drawRRect(r, Steel.edge(box));
      if (a < 1) canvas.restore();
      outer = math.max(outer, box.left + (p.w + 1.5) * a);
    }
    // The clip that holds them on.
    if (plates.any((p) => p.a > 0)) Steel.drawRod(canvas, Rect.fromLTWH(outer, -9.5, 9, 19), 2.5);
  }

  void _dumbbell(Canvas canvas) {
    final hh = 64 + 64 * size01, w = math.min(78.0, hh * 0.72), c = hh * 0.2;
    final x0 = (gap > 0 ? gap / 2 + 4 : 14.0) + 10;
    if (gap <= 0) Steel.drawRod(canvas, const Rect.fromLTWH(-14, -5, 28, 10));
    for (final side in const [-1.0, 1.0]) {
      Steel.drawRod(canvas, Rect.fromLTWH(side < 0 ? -x0 : x0 - 14, -6, 14, 12));
      canvas
        ..save()
        ..translate(side < 0 ? -x0 - w : x0, -hh / 2);
      // A hex head from the side: cut corners, light on top, shade below.
      final head = Path()
        ..moveTo(c, 0)
        ..lineTo(w - c, 0)
        ..lineTo(w, c)
        ..lineTo(w, hh - c)
        ..lineTo(w - c, hh)
        ..lineTo(c, hh)
        ..lineTo(0, hh - c)
        ..lineTo(0, c)
        ..close();
      canvas
        ..drawPath(head, Paint()..color = PlateColors.rubber)
        ..save()
        ..clipPath(head)
        ..drawRect(Rect.fromLTWH(0, 0, w, hh * 0.27), Paint()..color = const Color.fromRGBO(255, 255, 255, 0.1))
        ..drawRect(Rect.fromLTRB(0, hh * 0.73, w, hh), Paint()..color = const Color.fromRGBO(0, 0, 0, 0.3))
        ..restore();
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
          ..translate(w / 2, hh / 2)
          ..scale(k);
        tp
          ..paint(canvas, Offset(-tp.width / 2, -tp.height / 2))
          ..dispose();
      }
      canvas.restore();
    }
  }

  /// A weight stack: the plates above the yellow pin are the ones you lift.
  void _stack(Canvas canvas, double h) {
    const n = 13, w = 58.0, up = 9.0;
    final lb = unit == 'lb', each = weight > (lb ? 260 : 130) ? 15 : (weight > (lb ? 130 : 65) ? 10 : 5);
    final lifted = (weight / (lb ? each * 2 : each)).round().clamp(1, n);
    final ph = math.min(8.4, (h - 40) / n), x0 = gap > 0 ? gap / 2 + 22 : 24.0, top = 10 - n * ph / 2;
    final rail = Paint()..color = PlateColors.rod.first, pin = Paint()..color = PlateColors.yellow;
    for (final left in const [true, false]) {
      final x = left ? -x0 - w : x0;
      canvas
        ..drawRect(Rect.fromLTWH(x + 11, top - 34, 3, n * ph + 40), rail)
        ..drawRect(Rect.fromLTWH(x + w - 14, top - 34, 3, n * ph + 40), rail)
        ..drawRect(Rect.fromLTWH(x + w / 2 - 1, top - 34, 2, 34 - up), Paint()..color = soft);
      for (var i = 0; i < n; i++) {
        final on = i < lifted, box = Rect.fromLTWH(x, top + i * ph - (on ? up : 0), w, ph - 1.4);
        canvas.drawRRect(
          RRect.fromRectAndRadius(box, const Radius.circular(1.6)),
          Paint()..color = on ? PlateColors.stackOn : PlateColors.stackOff.withValues(alpha: 0.38),
        );
        if (on) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(Rect.fromLTWH(x, box.top, w, 1.6), const Radius.circular(0.8)),
            Paint()..color = const Color.fromRGBO(255, 255, 255, 0.25),
          );
        }
      }
      final y = top + (lifted - 1) * ph - up + ph / 2 - 0.7;
      canvas
        ..drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(left ? x + w - 4 : x - 12, y - 1.6, 16, 3.2),
            const Radius.circular(1.6),
          ),
          pin,
        )
        ..drawCircle(Offset(left ? x + w + 12 : x - 12, y), 3.8, pin);
    }
  }

  @override
  bool shouldRepaint(_BarPainter old) => true;
}
