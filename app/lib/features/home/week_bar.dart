import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/motion.dart';
import '../../core/palette.dart';
import '../../core/steel.dart';
import '../../core/theme.dart';

/// One planned workout of the week.
class WeekPlate {
  const WeekPlate(this.label, {required this.done, this.now = false, this.fresh = false});

  /// The day, for example "Mon" or "Today".
  final String label;
  final bool done, now;

  /// Finished since the bar was last seen: this plate slides on.
  final bool fresh;
}

/// The week as one end of a loaded bar: a plate for each workout done, an
/// outline for each one still to do. Drawn 390 wide, from one screen edge to
/// the other.
class WeekBar extends StatefulWidget {
  const WeekBar(this.days, {super.key});
  final List<WeekPlate> days;

  @override
  State<WeekBar> createState() => _WeekBarState();
}

class _WeekBarState extends State<WeekBar> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 750), value: 1);
  bool _played = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_played) _play();
  }

  @override
  void didUpdateWidget(WeekBar old) {
    super.didUpdateWidget(old);
    final was = {
      for (final (i, d) in old.days.indexed)
        if (d.fresh) i,
    };
    if (widget.days.indexed.any((e) => e.$2.fresh && !was.contains(e.$1))) _play();
  }

  void _play() {
    if (!widget.days.any((d) => d.fresh)) return;
    _played = true;
    if (!reduceMotion(context)) _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal, days = widget.days;
    return Semantics(
      image: true,
      label: '${days.where((d) => d.done).length} of ${days.length} workouts done this week',
      child: AspectRatio(
        aspectRatio: 390 / 214,
        child: RepaintBoundary(
          child: CustomPaint(
            painter: _WeekPainter(
              days,
              pal: p,
              style: Theme.of(context).textTheme.labelSmall!.sized(13),
              scaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.35),
              load: _c,
            ),
          ),
        ),
      ),
    );
  }
}

class _WeekPainter extends CustomPainter {
  _WeekPainter(this.days, {required this.pal, required this.style, required this.scaler, required this.load})
    : super(repaint: load);
  final List<WeekPlate> days;
  final Palette pal;
  final TextStyle style;
  final TextScaler scaler;
  final Animation<double> load;

  /// The plate shoots a little past its place and seats.
  static const _seat = Cubic(0.22, 1.2, 0.36, 1);

  @override
  void paint(Canvas canvas, Size size) {
    if (days.isEmpty) return;
    canvas.scale(size.width / 390);
    const w = 390.0, h = 214.0, cy = h / 2 - 12;
    final r = math.min(88.0, cy - 4), n = days.length;
    const x0 = 86.0;
    final pitch = n > 4 ? (w - x0 - 34) / (n - 1) : math.min(74.0, (w - x0 - 30) / math.max(1, n - 1));
    final thick = n > 5 ? 18.0 : 24.0;
    Steel.drawRod(canvas, const Rect.fromLTWH(-10, cy - 8, 60, 16));
    Steel.drawRod(canvas, const Rect.fromLTWH(44, cy - 26, 12, 52), 3);
    Steel.drawRod(canvas, const Rect.fromLTWH(54, cy - 11, w - 54 - 12, 22), 4);
    for (final (i, d) in days.indexed) {
      final x = x0 + i * pitch;
      canvas.save();
      if (d.fresh) canvas.translate(300 * (1 - _seat.transform(load.value)), 0);
      drawDisc(
        canvas,
        x,
        cy,
        r,
        PlateColors.week[i % PlateColors.week.length],
        thick: thick,
        ghost: d.done ? null : pal.inkSoft.withValues(alpha: 0.62),
      );
      if (d.done) {
        // The bar comes out of the plate's hole again.
        final to = math.min(w - 12, x + pitch - thick - r * 0.2);
        final path = Path()
          ..moveTo(x, cy - 11)
          ..lineTo(math.max(x, to), cy - 11)
          ..lineTo(math.max(x, to), cy + 11)
          ..lineTo(x, cy + 11)
          ..arcToPoint(Offset(x, cy - 11), radius: const Radius.elliptical(4.5, 11));
        canvas.drawPath(path, Steel.rod(Rect.fromLTRB(x, cy - 11, to, cy + 11)));
      }
      canvas.restore();
      final t = TextPainter(
        text: TextSpan(
          text: d.label,
          style: style.weight(d.now ? FontWeight.w700 : FontWeight.w500).copyWith(color: d.now ? pal.ink : pal.inkSoft),
        ),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      t.paint(
        canvas,
        Offset(
          (x - thick / 2 - t.width / 2).clamp(4, w - 4 - t.width),
          h - 6 - t.computeDistanceToActualBaseline(TextBaseline.alphabetic),
        ),
      );
      t.dispose();
    }
  }

  @override
  bool shouldRepaint(_WeekPainter o) => o.days != days || o.pal != pal || o.style != style || o.scaler != scaler;
}
