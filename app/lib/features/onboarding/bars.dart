import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/motion.dart';
import '../../core/palette.dart';
import '../../core/steel.dart';
import '../../core/tokens.dart';
import '../../domain/plates.dart';

/// The seven plates of setup, heaviest first: one for each question.
final setupPlates = plateSets['kg']!;

Color _color(int i) => PlateColors.of(setupPlates[i], 'kg');
double _tall(int i) => plateDiameter(setupPlates[i], 'kg');
double _thick(int i) => plateThickness(setupPlates[i], 'kg');

/// The first page: seven plates slide onto a bar, one after the other. The
/// bar gives a little as each one lands.
class WelcomeBar extends StatefulWidget {
  const WelcomeBar({super.key});

  @override
  State<WelcomeBar> createState() => _WelcomeBarState();
}

class _WelcomeBarState extends State<WelcomeBar> with SingleTickerProviderStateMixin {
  /// 180 ms of quiet, a plate every 105 ms, 700 ms for each to slide on, and
  /// time for the bar to come to rest.
  static const _ms = 1900;
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: _ms),
  );
  int _landed = 0;

  static double landing(int i) => 180 + i * 105 + 420;

  @override
  void initState() {
    super.initState();
    _c.addListener(() {
      final n = List.generate(7, landing).where((at) => at <= _c.value * _ms).length;
      if (n > _landed) HapticFeedback.selectionClick();
      _landed = n;
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c.status != AnimationStatus.dismissed) return;
    if (reduceMotion(context)) {
      _landed = 7;
      _c.value = 1;
    } else {
      _c.forward();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: AspectRatio(
      aspectRatio: 390 / 214,
      child: RepaintBoundary(child: CustomPaint(painter: _WelcomePainter(_c))),
    ),
  );
}

class _WelcomePainter extends CustomPainter {
  _WelcomePainter(this.t) : super(repaint: t);
  final Animation<double> t;

  static const _x = [96.0, 148.0, 200.0, 250.0, 296.0, 336.0, 368.0];
  static const _r = [92.0, 88.0, 80.0, 68.0, 54.0, 44.0, 36.0];
  static const _w = [26.0, 24.0, 22.0, 20.0, 17.0, 15.0, 13.0];
  static const _curve = Cubic(0.22, 1.1, 0.36, 1);

  @override
  void paint(Canvas canvas, Size size) {
    const cy = 99.0;
    final ms = t.value * _WelcomeBarState._ms;
    canvas.scale(size.width / 390);
    // Each plate pushes the bar down; it springs back and settles.
    if (t.value < 1) {
      var dip = 0.0;
      for (var i = 0; i < 7; i++) {
        final s = (ms - _WelcomeBarState.landing(i)) / 1000;
        if (s > 0) dip += 2.6 * _tall(i) * math.exp(-9 * s) * math.sin(26 * s);
      }
      canvas.translate(0, dip);
    }
    Steel.drawRod(canvas, const Rect.fromLTWH(-10, cy - 8, 60, 16));
    Steel.drawRod(canvas, const Rect.fromLTWH(50, cy - 26, 12, 52), 3);
    Steel.drawRod(canvas, const Rect.fromLTWH(60, cy - 11, 340, 22), 4);
    for (var i = 0; i < 7; i++) {
      final v = _curve.transform(((ms - 180 - i * 105) / 700).clamp(0.0, 1.0));
      if (v == 0) continue;
      final x = _x[i];
      canvas
        ..save()
        ..translate(380 * (1 - v), 0);
      drawDisc(canvas, x, cy, _r[i], _color(i), thick: _w[i]);
      final to = i == 6 ? 400.0 : _x[i + 1] - _w[i + 1] - _r[i + 1] * 0.19;
      canvas
        ..drawPath(
          Path()
            ..moveTo(x, cy - 11)
            ..lineTo(to, cy - 11)
            ..lineTo(to, cy + 11)
            ..lineTo(x, cy + 11)
            ..arcToPoint(Offset(x, cy - 11), radius: const Radius.elliptical(4.5, 11)),
          Steel.rod(Rect.fromLTRB(x, cy - 11, to, cy + 11)),
        )
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_WelcomePainter o) => o.t != t;
}

/// Progress through the questions: the sleeve of a barbell with a plate for
/// each answer. A new answer slides its plate on, and going back takes one
/// off.
class SleeveBar extends StatefulWidget {
  const SleeveBar({super.key, required this.plates, required this.label});

  /// Questions answered, 0 to 7.
  final int plates;

  /// What a screen reader says.
  final String label;

  @override
  State<SleeveBar> createState() => _SleeveBarState();
}

class _SleeveBarState extends State<SleeveBar> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, value: 1);
  late int _from = widget.plates;

  @override
  void didUpdateWidget(SleeveBar old) {
    super.didUpdateWidget(old);
    if (old.plates == widget.plates) return;
    _from = old.plates;
    final on = widget.plates > old.plates;
    if (reduceMotion(context)) {
      _c.value = 1;
      return;
    }
    if (on) HapticFeedback.lightImpact();
    _c
      ..duration = Duration(milliseconds: on ? 420 : 240)
      ..forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: widget.label,
    child: SizedBox(
      height: 76,
      child: RepaintBoundary(
        child: CustomPaint(size: Size.infinite, painter: _SleevePainter(_c, _from, widget.plates)),
      ),
    ),
  );
}

class _SleevePainter extends CustomPainter {
  _SleevePainter(this.t, this.from, this.to) : super(repaint: t);
  final Animation<double> t;
  final int from, to;

  static const _off = Cubic(0.5, 0, 0.9, 0.4);

  @override
  void paint(Canvas canvas, Size size) {
    final k = math.min(size.width / 280, size.height / 74);
    canvas
      ..translate(0, (size.height - 74 * k) / 2)
      ..scale(k);
    Steel.drawRod(canvas, const Rect.fromLTWH(0, 33, 26, 8));
    Steel.drawRod(canvas, const Rect.fromLTWH(24, 24, 7, 26), 2);
    Steel.drawRod(canvas, const Rect.fromLTWH(30, 31.5, 236, 11), 3);
    var x = 34.0;
    for (var i = 0; i < math.max(from, to); i++) {
      final w = _thick(i) * 1.5;
      // On: from 70 to the right, a little too far, and back. Off: 64 to the
      // right.
      final (dx, a) = i < from && i < to
          ? (0.0, 1.0)
          : i < to
          ? (70 * (1 - Motion.seat.transform(t.value)), t.value)
          : (64 * _off.transform(t.value), 1 - t.value);
      if (a > 0) _plate(canvas, i, Rect.fromLTWH(x + dx, 37 - 36 * _tall(i), w, 72 * _tall(i)), 4, a);
      x += w + 2.5;
    }
  }

  @override
  bool shouldRepaint(_SleevePainter o) => o.from != from || o.to != to || o.t != t;
}

void _plate(Canvas canvas, int i, Rect box, double radius, [double opacity = 1]) {
  final r = RRect.fromRectAndRadius(box, Radius.circular(radius));
  if (opacity < 1) canvas.saveLayer(box.inflate(1), Paint()..color = Color.fromRGBO(0, 0, 0, opacity));
  canvas
    ..drawRRect(r, Paint()..color = _color(i))
    ..drawRRect(r, Steel.edge(box));
  if (opacity < 1) canvas.restore();
}

/// The end of setup: the loaded bar leaves the floor, and its middle rises
/// into the arc of the RepArc mark.
class LiftBar extends StatefulWidget {
  const LiftBar({super.key});

  @override
  State<LiftBar> createState() => _LiftBarState();
}

class _LiftBarState extends State<LiftBar> with SingleTickerProviderStateMixin {
  static const _seconds = 1.8;
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800));
  bool _up = false;

  @override
  void initState() {
    super.initState();
    _c.addListener(() {
      if (_up || _c.value * _seconds < 0.68) return;
      _up = true;
      HapticFeedback.mediumImpact();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c.status != AnimationStatus.dismissed) return;
    if (reduceMotion(context)) {
      _up = true;
      _c.value = 1;
    } else {
      _c.forward();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: AspectRatio(
      aspectRatio: 390 / 190,
      child: RepaintBoundary(child: CustomPaint(painter: _LiftPainter(_c))),
    ),
  );
}

class _LiftPainter extends CustomPainter {
  _LiftPainter(this.t) : super(repaint: t);
  final Animation<double> t;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 390);
    final u = t.value * _LiftBarState._seconds;
    final lift = ((u - 0.25) / 0.45).clamp(0.0, 1.0), e = lift * lift * (3 - 2 * lift);
    final late = math.max(0.0, u - 0.55);
    final arc = 44 * e + (t.value == 1 ? 0 : math.sin(late * 16) * math.exp(-late * 7) * 6);
    final y = 128 - 26 * e;
    Path bar(double y) => Path()
      ..moveTo(96, y)
      ..cubicTo(150, y, 150, y - arc, 195, y - arc)
      ..cubicTo(240, y - arc, 240, y, 294, y);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    canvas
      ..drawPath(
        bar(y),
        line
          ..color = PlateColors.rod.first
          ..strokeWidth = 9,
      )
      ..drawPath(
        bar(y - 1),
        line
          ..color = PlateColors.shine
          ..strokeWidth = 3,
      );
    for (final side in const [-1.0, 1.0]) {
      canvas
        ..save()
        ..translate(195, 0)
        ..scale(side, 1);
      Steel.drawRod(canvas, Rect.fromLTWH(98, y - 5.5, 97, 11), 2.5);
      var x = 100.0;
      for (var i = 0; i < setupPlates.length; i++) {
        final h = 118 * _tall(i), w = _thick(i) * 0.84;
        _plate(canvas, i, Rect.fromLTWH(x, y - h / 2, w, h), 3);
        x += w + 1.3;
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_LiftPainter o) => o.t != t;
}
