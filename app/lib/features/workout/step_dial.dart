import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/motion.dart';
import '../../core/palette.dart';
import '../../core/theme.dart';

/// A number the thumb turns, like a tape under a marker (handbook 4.15).
///
/// - Drag or flick to turn it. Each stop ticks in the hand.
/// - Tap a number beside the middle to step to it.
/// - Tap the middle to type an exact value.
/// - A screen reader changes it with the usual swipe up and down.
///
/// It sits on the dark workout panel, in both modes.
class StepDial extends StatefulWidget {
  const StepDial({
    super.key,
    required this.label,
    required this.value,
    required this.stops,
    required this.start,
    required this.format,
    required this.speak,
    required this.onChanged,
    required this.onSettled,
    required this.onType,
    this.spacing = 68,
  });

  /// "Weight, kg".
  final String label;

  /// Null shows a dash: the app does not know a value yet.
  final double? value;

  /// Every value the dial stops at, lowest first. A [value] between two
  /// stops gets its own stop.
  final List<double> stops;

  /// Where the dial starts from when there is no value.
  final double start;
  final String Function(double) format;
  final String Function(double) speak;

  /// Each stop passed while it turns.
  final ValueChanged<double> onChanged;

  /// The stop it comes to rest on.
  final ValueChanged<double> onSettled;
  final VoidCallback onType;

  /// Distance between two stops.
  final double spacing;

  @override
  State<StepDial> createState() => _StepDialState();
}

class _StepDialState extends State<StepDial> with SingleTickerProviderStateMixin {
  late final _c = AnimationController.unbounded(vsync: this)..addListener(_onTick);
  late List<double> _stops;

  /// The stop last told to the parent.
  int _at = 0;
  bool _held = false;
  bool _touched = false;

  @override
  void initState() {
    super.initState();
    _place();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(StepDial old) {
    super.didUpdateWidget(old);
    // The value on screen is the value the user turned to. Only a change
    // from somewhere else moves the dial.
    if (_held || _c.isAnimating) return;
    final shown = _touched || old.value != null ? _stops[_at] : null;
    if (widget.value != shown || !identical(widget.stops, old.stops)) _place();
  }

  void _place() {
    final v = widget.value ?? widget.start;
    _stops = widget.stops;
    if (!_stops.contains(v)) _stops = [...widget.stops, v]..sort();
    _at = _stops.indexOf(v);
    _touched = widget.value != null;
    _c.value = _at.toDouble();
  }

  double get _last => _stops.length - 1.0;

  void _onTick() {
    final i = _c.value.round().clamp(0, _stops.length - 1);
    if (i != _at) {
      _at = i;
      _touched = true;
      HapticFeedback.selectionClick();
      widget.onChanged(_stops[i]);
    }
    setState(() {});
  }

  Future<void> _settle(double to) async {
    final target = to.roundToDouble().clamp(0.0, _last);
    if (reduceMotion(context)) {
      _c.value = target;
    } else {
      final far = (target - _c.value).abs();
      try {
        await _c
            .animateTo(
              target,
              duration: Duration(milliseconds: (160 + far * 40).clamp(160, 640).round()),
              curve: Curves.easeOutCubic,
            )
            .orCancel;
      } on TickerCanceled {
        return;
      }
    }
    if (!mounted) return;
    if (_touched) widget.onSettled(_stops[_at]);
  }

  void _step(int by) {
    if (!_touched) {
      // The first touch on an empty dial takes the start value.
      setState(() => _touched = true);
      HapticFeedback.selectionClick();
      widget.onChanged(_stops[_at]);
      widget.onSettled(_stops[_at]);
      return;
    }
    _settle(_at + by.toDouble());
  }

  @override
  Widget build(BuildContext context) {
    const p = Palette.dark;
    final t = Theme.of(context).textTheme;
    final empty = !_touched && widget.value == null;
    final big = t.displaySmall!.tabular.copyWith(height: 1.1);
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.3);
    final row = 42.0 * scale;
    final spoken = empty ? 'not set' : widget.speak(_stops[_at]);
    return Semantics(
      container: true,
      label: widget.label,
      value: spoken,
      increasedValue: _at < _last ? widget.speak(_stops[_at + 1]) : spoken,
      decreasedValue: _at > 0 ? widget.speak(_stops[_at - 1]) : spoken,
      onIncrease: () => _step(1),
      onDecrease: () => _step(-1),
      onTap: widget.onType,
      onTapHint: 'type a number',
      excludeSemantics: true,
      child: LayoutBuilder(
        builder: (context, box) {
          final mid = box.maxWidth / 2;
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragStart: (_) {
              _held = true;
              _c.stop();
              if (!_touched) _step(0);
            },
            onHorizontalDragUpdate: (d) => _c.value = (_c.value - d.delta.dx / widget.spacing).clamp(-0.4, _last + 0.4),
            onHorizontalDragEnd: (d) {
              _held = false;
              final v = d.velocity.pixelsPerSecond.dx;
              final throwBy = (v.abs() < 200 ? 0.0 : -v * 0.16 / widget.spacing).clamp(-14.0, 14.0);
              _settle(_c.value + throwBy);
            },
            onHorizontalDragCancel: () {
              if (_held) _settle(_c.value);
              _held = false;
            },
            onTapUp: (d) {
              final off = ((d.localPosition.dx - mid) / widget.spacing).round();
              off == 0 ? widget.onType() : _step(off.sign);
            },
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  widget.label,
                  style: t.labelSmall?.copyWith(color: p.onPanelSoft),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                SizedBox(
                  height: row,
                  width: box.maxWidth,
                  child: ClipRect(
                    child: Stack(
                      children: [
                        for (
                          var i = math.max(0, _c.value.floor() - 2);
                          i <= math.min(_stops.length - 1, _c.value.ceil() + 2);
                          i++
                        )
                          _number(i, mid, row, big, empty),
                      ],
                    ),
                  ),
                ),
                CustomPaint(
                  size: Size(box.maxWidth, 12),
                  painter: _TapePainter(
                    pos: _c.value,
                    last: _last,
                    spacing: widget.spacing,
                    tick: p.onPanelSoft,
                    mark: empty ? p.onPanelSoft : p.energy,
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _number(int i, double mid, double row, TextStyle big, bool empty) {
    const p = Palette.dark;
    final off = i - _c.value;
    final near = (1 - off.abs()).clamp(0.0, 1.0);
    final text = empty ? (i == _at ? '–' : '') : widget.format(_stops[i]);
    // The middle is large and bright; the rest fall back.
    final color = Color.lerp(p.onPanelSoft, empty ? p.onPanelSoft : p.onPanel, near)!;
    return Positioned(
      left: mid + off * widget.spacing - 60,
      width: 120,
      top: 0,
      height: row,
      child: Opacity(
        opacity: (1.15 - off.abs() * 0.5).clamp(0.0, 1.0),
        child: Transform.scale(
          scale: 0.5 + 0.5 * near,
          child: Center(
            child: Text(
              text,
              style: big.copyWith(color: color),
              maxLines: 1,
              softWrap: false,
              textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3),
            ),
          ),
        ),
      ),
    );
  }
}

/// The tape's ticks, and the marker that reads it.
class _TapePainter extends CustomPainter {
  _TapePainter({required this.pos, required this.last, required this.spacing, required this.tick, required this.mark});
  final double pos;
  final double last;
  final double spacing;
  final Color tick;
  final Color mark;

  @override
  void paint(Canvas canvas, Size size) {
    final mid = size.width / 2;
    final minor = spacing / 4;
    final n = (mid / minor).ceil();
    final first = (pos * 4).round() - n;
    final paint = Paint()..strokeWidth = 1.5;
    for (var k = first; k <= first + 2 * n; k++) {
      if (k < 0 || k > last * 4) continue;
      final x = mid + (k / 4 - pos) * spacing;
      final fade = (1 - (x - mid).abs() / mid).clamp(0.0, 1.0);
      canvas.drawLine(
        Offset(x, 2),
        Offset(x, k % 4 == 0 ? 10 : 6),
        paint..color = tick.withValues(alpha: 0.7 * fade),
      );
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(mid, 6), width: 3, height: 12), const Radius.circular(2)),
      Paint()..color = mark,
    );
  }

  @override
  bool shouldRepaint(_TapePainter old) =>
      old.pos != pos || old.last != last || old.spacing != spacing || old.mark != mark;
}
