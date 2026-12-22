import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import 'chalk.dart';
import 'motion.dart';
import 'palette.dart';
import 'theme.dart';
import 'tokens.dart';

/// Charts in the Chalk look (handbook 6.4, D-040), as in the accepted
/// prototype. They run from one screen edge to the other, have no grid and
/// no scale, and one rule: the big number above the chart is the reading. At
/// rest it is the latest value or the average; with a finger on the chart it
/// is the day under the finger.

/// One place on the time axis. A null [value] is a gap, never zero.
class ChartPoint {
  const ChartPoint(this.day, this.value, {this.from, this.note});
  final DateTime day;
  final double? value;

  /// Where a floating bar starts, for example the time of falling asleep.
  final double? from;

  /// Extra words for the caption while this point is read.
  final String? note;

  @override
  bool operator ==(Object other) =>
      other is ChartPoint && other.day == day && other.value == value && other.from == from && other.note == note;

  @override
  int get hashCode => Object.hash(day, value, from, note);
}

/// A range that is normal or advised, drawn as a pale band.
typedef ChartBand = ({double low, double high});

enum ChartKind {
  /// Daily or weekly amounts, from zero.
  bars,

  /// A level over time. With [ReadChart.trend] the raw readings are dots
  /// and the line is their average.
  line,

  /// From one clock time to another, later is lower.
  spans,
}

/// Lays its child out wider than the page's margins, so a chart or a bar
/// can touch both screen edges.
class Bleed extends SingleChildRenderObjectWidget {
  const Bleed({super.key, this.by = Space.gutter, required super.child});
  final double by;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderBleed(by);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) => (renderObject as _RenderBleed).by = by;
}

class _RenderBleed extends RenderShiftedBox {
  _RenderBleed(this._by) : super(null);
  double _by;
  set by(double v) {
    if (v == _by) return;
    _by = v;
    markNeedsLayout();
  }

  BoxConstraints _wide(BoxConstraints c) =>
      c.hasBoundedWidth ? c.copyWith(minWidth: c.maxWidth + 2 * _by, maxWidth: c.maxWidth + 2 * _by) : c;

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final s = child?.getDryLayout(_wide(constraints)) ?? Size.zero;
    return constraints.constrain(Size(s.width - 2 * _by, s.height));
  }

  @override
  void performLayout() {
    final c = child;
    if (c == null) {
      size = constraints.smallest;
      return;
    }
    c.layout(_wide(constraints), parentUsesSize: true);
    size = constraints.constrain(Size(c.size.width - 2 * _by, c.size.height));
    (c.parentData! as BoxParentData).offset = Offset(-_by, 0);
  }
}

/// A big number with a chart under it. The number is [value] until a finger
/// is on the chart; then it is the point under the finger.
///
/// Reading a point repaints only the chart and the number, not the page.
class ReadChart extends StatefulWidget {
  const ReadChart({
    super.key,
    required this.points,
    required this.kind,
    required this.format,
    required this.day,
    required this.value,
    this.unit,
    this.caption,
    this.band,
    this.bandLabel,
    this.target,
    this.trend = false,
    this.height,
    this.top = 24,
    this.action,
    this.semanticLabel,
  });

  final List<ChartPoint> points;
  final ChartKind kind;

  /// The number for a value, without its unit.
  final String Function(double v) format;

  /// The words for a point's day or week.
  final String Function(DateTime d) day;

  /// The number at rest. Null shows a dash.
  final String? value;
  final String? unit;
  final String? caption;
  final ChartBand? band;

  /// What the pale band means, under the chart.
  final String? bandLabel;

  /// One dashed line. The caption says what it is.
  final double? target;

  /// Raw readings as dots, and their average as the line.
  final bool trend;

  /// 200 for a line and 180 for bars when null, on a screen 390 px wide.
  final double? height;

  /// Space above the number.
  final double top;

  /// A quiet mark at the end of the number's line.
  final Widget? action;

  /// One sentence for a screen reader. The number and caption when null.
  final String? semanticLabel;

  @override
  State<ReadChart> createState() => _ReadChartState();
}

class _ReadChartState extends State<ReadChart> with TickerProviderStateMixin {
  final _read = ValueNotifier<int?>(null);
  late final _grow = AnimationController(vsync: this, duration: const Duration(milliseconds: 1150));

  /// 0 at rest, 1 while a finger reads.
  late final _reading = AnimationController(vsync: this, duration: Motion.standard);
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _play();
  }

  void _play() => reduceMotion(context) ? _grow.value = 1 : _grow.forward(from: 0);

  @override
  void didUpdateWidget(ReadChart old) {
    super.didUpdateWidget(old);
    if (_same(old.points, widget.points) && old.kind == widget.kind) return;
    _read.value = null;
    _reading.value = 0;
    _play();
  }

  static bool _same(List<ChartPoint> a, List<ChartPoint> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  void dispose() {
    _read.dispose();
    _grow.dispose();
    _reading.dispose();
    super.dispose();
  }

  /// The nearest point with a value, so a finger never lands on a gap.
  void _at(double dx, double width) {
    final xs = _places(widget.points, widget.kind, width);
    int? best;
    for (var i = 0; i < xs.length; i++) {
      if (widget.points[i].value == null) continue;
      if (best == null || (xs[i] - dx).abs() < (xs[best] - dx).abs()) best = i;
    }
    if (best == null || best == _read.value) return;
    HapticFeedback.selectionClick();
    _read.value = best;
    reduceMotion(context) ? _reading.value = 1 : _reading.forward();
  }

  void _off() {
    if (_read.value == null) return;
    _read.value = null;
    reduceMotion(context) ? _reading.value = 0 : _reading.reverse();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final t = Theme.of(context).textTheme;
    final pts = widget.points;
    final small = t.labelSmall!.sized(12.5).copyWith(color: p.inkSoft);
    final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.4);
    final drawn = pts.where((e) => e.value != null).length;
    // One reading is a number, not a chart.
    final chart = drawn > 1 || (widget.kind != ChartKind.line && drawn > 0);
    return Semantics(
      container: true,
      label: widget.semanticLabel,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(height: widget.top),
          Stack(
            clipBehavior: Clip.none,
            children: [
              SizedBox(
                width: double.infinity,
                child: ValueListenableBuilder(
                  valueListenable: _read,
                  builder: (context, i, _) {
                    final pt = i == null || i >= pts.length ? null : pts[i];
                    return BigNumber(
                      value: pt == null ? widget.value ?? '–' : widget.format(pt.value!),
                      unit: pt == null && widget.value == null ? null : widget.unit,
                      caption: pt == null ? widget.caption ?? '' : [widget.day(pt.day), ?pt.note].join(', '),
                      inset: widget.action == null ? 0 : 40,
                    );
                  },
                ),
              ),
              if (widget.action != null)
                Positioned(top: 0, right: -12, child: SizedBox.square(dimension: 48, child: widget.action)),
            ],
          ),
          if (chart) ...[
            const SizedBox(height: 10),
            Bleed(
              child: ExcludeSemantics(
                child: LayoutBuilder(
                  builder: (context, box) {
                    final w = box.maxWidth;
                    final k = (w / 390).clamp(0.9, 1.2);
                    return GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapDown: (d) => _at(d.localPosition.dx, w),
                      onTapUp: (_) => _off(),
                      onTapCancel: _off,
                      // A drag ends the tap first. It reads at once, so the number
                      // does not go back to rest for a moment.
                      onHorizontalDragStart: (d) => _at(d.localPosition.dx, w),
                      onHorizontalDragUpdate: (d) => _at(d.localPosition.dx, w),
                      onHorizontalDragEnd: (_) => _off(),
                      onHorizontalDragCancel: _off,
                      child: RepaintBoundary(
                        child: CustomPaint(
                          size: Size(w, (widget.height ?? (widget.kind == ChartKind.line ? 200 : 180)) * k),
                          painter: _ChartPainter(
                            points: pts,
                            kind: widget.kind,
                            trend: widget.trend,
                            band: widget.band,
                            target: widget.target,
                            first: widget.day(pts.first.day),
                            last: widget.day(pts.last.day),
                            axis: widget.format,
                            pal: p,
                            style: small,
                            scaler: scaler,
                            grow: _grow,
                            read: _read,
                            reading: _reading,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            if (widget.band != null && widget.bandLabel != null)
              Padding(
                padding: const EdgeInsets.only(top: Space.s),
                child: Row(
                  children: [
                    Container(
                      width: 16,
                      height: 10,
                      decoration: BoxDecoration(color: p.track, borderRadius: BorderRadius.circular(3)),
                    ),
                    const SizedBox(width: Space.s),
                    Expanded(child: Text(widget.bandLabel!, style: small)),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}

/// Where each point stands across a chart [w] wide. A line runs by date
/// from the left screen edge; bars stand between the page's margins.
List<double> _places(List<ChartPoint> pts, ChartKind kind, double w) {
  final n = pts.length;
  if (n == 0) return const [];
  if (kind != ChartKind.line) {
    final step = (w - 2 * Space.gutter) / n;
    return [for (var i = 0; i < n; i++) Space.gutter + step * (i + 0.5)];
  }
  final t0 = pts.first.day, all = pts.last.day.difference(t0).inHours;
  return [for (final p in pts) all <= 0 ? w - 24 : (w - 24) * p.day.difference(t0).inHours / all];
}

void _dashed(Canvas canvas, double from, double to, double y, Color color) {
  final q = Paint()
    ..color = color
    ..strokeWidth = 1.5
    ..strokeCap = StrokeCap.round;
  for (var x = from; x < to; x += 7) {
    canvas.drawLine(Offset(x, y), Offset(math.min(x + 2, to), y), q);
  }
}

class _ChartPainter extends CustomPainter {
  _ChartPainter({
    required this.points,
    required this.kind,
    required this.trend,
    required this.band,
    required this.target,
    required this.first,
    required this.last,
    required this.axis,
    required this.pal,
    required this.style,
    required this.scaler,
    required this.grow,
    required this.read,
    required this.reading,
  }) : super(repaint: Listenable.merge([grow, read, reading]));

  final List<ChartPoint> points;
  final ChartKind kind;
  final bool trend;
  final ChartBand? band;
  final double? target;
  final String first, last;
  final String Function(double) axis;
  final Palette pal;
  final TextStyle style;
  final TextScaler scaler;
  final Animation<double> grow, reading;
  final ValueNotifier<int?> read;

  /// The point last read, so it can fade out after the finger left.
  int? _held;

  TextPainter _words(String s) => TextPainter(
    text: TextSpan(text: s, style: style),
    textDirection: TextDirection.ltr,
    textScaler: scaler,
    maxLines: 1,
  )..layout();

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;
    _held = read.value ?? _held;
    final a = _words(first), b = _words(last);
    // The words stand 6 px above the lower edge, as in the prototype.
    final base = size.height - 6;
    a.paint(canvas, Offset(Space.gutter, base - a.computeDistanceToActualBaseline(TextBaseline.alphabetic)));
    if (points.length > 1) {
      b.paint(
        canvas,
        Offset(
          size.width - Space.gutter - b.width,
          base - b.computeDistanceToActualBaseline(TextBaseline.alphabetic),
        ),
      );
    }
    a.dispose();
    b.dispose();
    final xs = _places(points, kind, size.width);
    switch (kind) {
      case ChartKind.line:
        _line(canvas, size, xs);
      case ChartKind.bars:
        _bars(canvas, size, xs);
      case ChartKind.spans:
        _spans(canvas, size, xs);
    }
  }

  void _band(Canvas canvas, Size size, double Function(double) y) {
    if (band case final b?) {
      canvas.drawRect(
        Rect.fromLTRB(0, y(b.high), size.width, y(b.low)),
        Paint()..color = pal.track.withValues(alpha: 0.6),
      );
    }
  }

  void _line(Canvas canvas, Size size, List<double> xs) {
    final h = size.height;
    final v = [for (final p in points) ?p.value];
    if (v.isEmpty) return;
    final all = [...v, ?band?.low, ?band?.high, ?target];
    final lo0 = all.reduce(math.min), hi0 = all.reduce(math.max);
    final pad = [(hi0 - lo0) * 0.16, hi0.abs() * 0.01, hi0.abs() > 20 ? 0.5 : 1e-3].reduce(math.max);
    final lo = lo0 - pad, hi = hi0 + pad;
    double y(double v) => h - 34 - (v - lo) / (hi - lo) * (h - 52);
    _band(canvas, size, y);
    final at = [
      for (final (i, p) in points.indexed)
        if (p.value case final v?) Offset(xs[i], y(v)),
    ];
    final line = trend ? _smooth(at) : at;
    if (trend) {
      final dot = Paint()..color = pal.bar;
      for (final o in at) {
        canvas.drawCircle(o, at.length > 60 ? 1.8 : 2.6, dot);
      }
    }
    final ms = grow.value * 1150;
    final drawn = Motion.glide.transform((ms / 1000).clamp(0.0, 1.0));
    canvas.save();
    if (drawn < 1) canvas.clipRect(Rect.fromLTRB(-4, -8, line.last.dx * drawn, h + 8));
    canvas.drawPath(
      curveThrough(line),
      Paint()
        ..color = pal.ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
    canvas.restore();
    if (target case final v?) _dashed(canvas, Space.gutter, size.width - Space.gutter, y(v), pal.ink);
    final end = ((ms - 850) / 300).clamp(0.0, 1.0) * (1 - reading.value);
    if (end > 0) _mark(canvas, line.last, 6, end);
    if (_held case final i? when reading.value > 0 && i < points.length && points[i].value != null) {
      canvas.drawLine(
        Offset(xs[i], 4),
        Offset(xs[i], h - 26),
        Paint()..color = pal.ink.withValues(alpha: 0.35 * reading.value),
      );
      _mark(canvas, Offset(xs[i], y(points[i].value!)), 7, reading.value);
    }
  }

  /// A dot with a ring in the page's colour.
  void _mark(Canvas canvas, Offset o, double r, double alpha) {
    canvas.drawCircle(o, r + 1.5, Paint()..color = pal.bg.withValues(alpha: alpha));
    canvas.drawCircle(o, r - 1.5, Paint()..color = pal.ink.withValues(alpha: alpha));
  }

  /// How far bar [i] of [n] has grown: each starts a little after the one
  /// before it.
  double _grown(int i, int n) => Motion.glide.transform(((grow.value * 1150 - 260 * i / n) / 550).clamp(0.0, 1.0));

  Paint _fill(int i, int newest) {
    final dim = 1 - 0.65 * reading.value;
    final color = i == newest ? pal.ink : pal.bar;
    return Paint()
      ..color = i == _held && reading.value > 0
          ? Color.lerp(color, pal.ink, reading.value)!
          : color.withValues(alpha: dim);
  }

  void _bars(Canvas canvas, Size size, List<double> xs) {
    final h = size.height, n = points.length, floor = h - 26;
    final v = [for (final p in points) ?p.value];
    final top = [...v, ?target, ?band?.high, 0.0].reduce(math.max) * 1.08;
    final hi = top <= 0 ? 1.0 : top;
    double y(double v) => floor - v / hi * (h - 40);
    _band(canvas, size, y);
    final step = (size.width - 2 * Space.gutter) / n;
    final w = math.max(n > 60 ? 1.6 : 3.0, step * (n > 20 ? 0.6 : 0.68));
    final r = Radius.circular(math.min(4, w / 3));
    for (final (i, p) in points.indexed) {
      if ((p.value ?? 0) <= 0) {
        canvas.drawCircle(Offset(xs[i], h - 28), n > 60 ? 0.8 : 1.5, Paint()..color = pal.inkSoft);
        continue;
      }
      final full = floor - y(p.value!), tall = full * _grown(i, n);
      if (tall <= 0) continue;
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(xs[i] - w / 2, floor - tall, w, tall), r),
        _fill(i, n - 1),
      );
    }
    if (target case final v?) _dashed(canvas, Space.gutter, size.width - Space.gutter, y(v), pal.ink);
  }

  void _spans(Canvas canvas, Size size, List<double> xs) {
    final n = points.length, floor = size.height - 30;
    final v = [
      for (final p in points) ...[?p.value, ?p.from],
    ];
    if (v.isEmpty) return;
    // Whole hours, in minutes. Later is lower.
    final lo = (v.reduce(math.min) / 60).floor() * 60.0, hi = (v.reduce(math.max) / 60).ceil() * 60.0;
    double y(double v) => 14 + (v - lo) / math.max(1, hi - lo) * (floor - 22);
    // Clock times have no zero to start from, so this one chart names two.
    for (final at in [lo, hi]) {
      final yy = y(at), words = _words(axis(at));
      canvas.drawLine(Offset(0, yy), Offset(size.width, yy), Paint()..color = pal.line);
      words.paint(
        canvas,
        Offset(size.width - Space.gutter - words.width, at == lo ? yy - words.height : yy - words.height - 1),
      );
      words.dispose();
    }
    final step = (size.width - 2 * Space.gutter) / n;
    final w = math.max(n > 60 ? 1.6 : 3.0, step * (n > 20 ? 0.6 : 0.5));
    for (final (i, p) in points.indexed) {
      if (p.value == null) continue;
      final a = y(p.from ?? lo), b = y(p.value!), mid = (a + b) / 2, k = _grown(i, n);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(xs[i] - w / 2, mid - (mid - a) * k, xs[i] + w / 2, mid + (b - mid) * k),
          Radius.circular(math.min(4, w / 3)),
        ),
        _fill(i, n - 1),
      );
    }
  }

  /// Each point averaged with the two before and the two after it.
  static List<Offset> _smooth(List<Offset> at) => [
    for (var i = 0; i < at.length; i++)
      () {
        final a = math.max(0, i - 2), b = math.min(at.length, i + 3);
        var s = 0.0;
        for (var j = a; j < b; j++) {
          s += at[j].dy;
        }
        return Offset(at[i].dx, s / (b - a));
      }(),
  ];

  @override
  bool shouldRepaint(_ChartPainter o) =>
      !identical(o.points, points) ||
      o.pal != pal ||
      o.band != band ||
      o.target != target ||
      o.trend != trend ||
      o.first != first ||
      o.last != last ||
      o.style != style;
}

/// A smooth line through [at] that never swings past a point: a monotone
/// cubic (harmonic mean of the slopes), so the curve cannot show a peak that no
/// reading had.
Path curveThrough(List<Offset> at) {
  final path = Path();
  if (at.isEmpty) return path;
  path.moveTo(at.first.dx, at.first.dy);
  final n = at.length;
  if (n == 1) return path..lineTo(at.first.dx + 0.01, at.first.dy);
  final d = [
    for (var i = 0; i < n - 1; i++) (at[i + 1].dy - at[i].dy) / math.max(1e-6, at[i + 1].dx - at[i].dx),
  ];
  final m = List.filled(n, 0.0);
  m[0] = d.first;
  m[n - 1] = d.last;
  for (var i = 1; i < n - 1; i++) {
    m[i] = d[i - 1] * d[i] <= 0 ? 0 : 2 * d[i - 1] * d[i] / (d[i - 1] + d[i]);
  }
  for (var i = 0; i < n - 1; i++) {
    final dx = (at[i + 1].dx - at[i].dx) / 3;
    path.cubicTo(
      at[i].dx + dx,
      at[i].dy + m[i] * dx,
      at[i + 1].dx - dx,
      at[i + 1].dy - m[i + 1] * dx,
      at[i + 1].dx,
      at[i + 1].dy,
    );
  }
  return path;
}

/// Where a value sits against a normal band, on one line.
class BandTrack extends StatelessWidget {
  const BandTrack({
    super.key,
    required this.at,
    required this.low,
    required this.high,
    required this.min,
    required this.max,
    this.care = false,
  });
  final double at, low, high, min, max;

  /// Outside normal in the direction that asks for care.
  final bool care;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    double f(double v) => max <= min ? 0.5 : ((v - min) / (max - min)).clamp(0.0, 1.0);
    return ExcludeSemantics(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: (f(low) + f(high)) / 2, end: f(at)),
        duration: motionOf(context, Motion.draw),
        curve: Motion.glide,
        builder: (context, v, _) => CustomPaint(
          size: const Size(double.infinity, 18),
          painter: _BandPainter(v, f(low), f(high), care ? p.warning : p.ink, p.track, p.bar, p.bg),
        ),
      ),
    );
  }
}

class _BandPainter extends CustomPainter {
  _BandPainter(this.at, this.low, this.high, this.mark, this.track, this.band, this.ring);
  final double at, low, high;
  final Color mark, track, band, ring;

  @override
  void paint(Canvas canvas, Size size) {
    final cy = size.height / 2, w = size.width - 14;
    double x(double f) => 7 + w * f;
    RRect bar(double a, double b, double h) =>
        RRect.fromLTRBR(a, cy - h / 2, math.max(a + 2, b), cy + h / 2, Radius.circular(h / 2));
    canvas.drawRRect(bar(0, size.width, 6), Paint()..color = track);
    canvas.drawRRect(bar(x(low), x(high), 6), Paint()..color = band);
    canvas.drawCircle(Offset(x(at), cy), 9, Paint()..color = ring);
    canvas.drawCircle(Offset(x(at), cy), 7, Paint()..color = mark);
  }

  @override
  bool shouldRepaint(_BandPainter o) =>
      o.at != at || o.low != low || o.high != high || o.mark != mark || o.track != track || o.band != band;
}

/// A name, a bar, and a number: for comparing parts, such as muscles or
/// heart zones. [band] is a good range on the same scale.
class MeterRow extends StatelessWidget {
  const MeterRow({
    super.key,
    required this.label,
    required this.value,
    required this.text,
    this.sub,
    this.band,
    this.onTap,
    this.semanticLabel,
    this.labelWidth = 86,
    this.textWidth = 30,
  });
  final String label;
  final String? sub;

  /// 0 to 1.
  final double value;
  final String text;
  final ({double low, double high})? band;
  final VoidCallback? onTap;
  final String? semanticLabel;
  final double labelWidth, textWidth;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final p = context.pal;
    final big = MediaQuery.textScalerOf(context).scale(10) > 14;
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: t.bodyMedium),
        if (sub != null) Text(sub!, style: t.labelSmall?.copyWith(color: p.inkSoft)),
      ],
    );
    final bar = TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: value.isNaN ? 0 : value.clamp(0.0, 1.0)),
      duration: motionOf(context, Motion.settle),
      curve: Motion.glide,
      builder: (context, v, _) => CustomPaint(
        size: const Size(double.infinity, 10),
        painter: _MeterPainter(v, band, p.ink, p.track, p.bar),
      ),
    );
    final number = Text(
      text,
      textAlign: TextAlign.end,
      style: t.labelMedium?.tabular,
    );
    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 44),
      child: big
          ? Padding(
              padding: const EdgeInsets.symmetric(vertical: Space.s),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(child: words),
                      number,
                    ],
                  ),
                  const SizedBox(height: 6),
                  bar,
                ],
              ),
            )
          : Row(
              children: [
                SizedBox(width: labelWidth, child: words),
                const SizedBox(width: 10),
                Expanded(child: bar),
                const SizedBox(width: 10),
                SizedBox(width: textWidth, child: number),
              ],
            ),
    );
    final label2 = semanticLabel ?? '$label, $text';
    return onTap == null
        ? Semantics(label: label2, excludeSemantics: true, child: row)
        : Pressable(onTap: onTap, label: label2, excludeChild: true, scale: 1, dim: 0.55, child: row);
  }
}

class _MeterPainter extends CustomPainter {
  _MeterPainter(this.v, this.band, this.ink, this.track, this.good);
  final double v;
  final ({double low, double high})? band;
  final Color ink, track, good;

  @override
  void paint(Canvas canvas, Size size) {
    final cy = size.height / 2;
    canvas.drawRRect(
      RRect.fromLTRBR(0, cy - 3, size.width, cy + 3, const Radius.circular(3)),
      Paint()..color = track,
    );
    if (band case final b?) {
      canvas.drawRect(
        Rect.fromLTRB(size.width * b.low, cy - 3, size.width * b.high, cy + 3),
        Paint()..color = good,
      );
    }
    if (v > 0) {
      canvas.drawRRect(
        RRect.fromLTRBR(0, cy - 3, math.max(6, size.width * v), cy + 3, const Radius.circular(3)),
        Paint()..color = ink,
      );
    }
  }

  @override
  bool shouldRepaint(_MeterPainter o) => o.v != v || o.band != band || o.ink != ink || o.track != track;
}
