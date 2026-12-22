import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'format.dart';
import 'motion.dart';
import 'palette.dart';
import 'theme.dart';
import 'tokens.dart';
import 'widgets.dart';

/// A number the thumb turns, like a tape under a marker (handbook 4.15).
///
/// - Drag or flick to turn it. Each stop ticks in the hand.
/// - Tap a number beside the middle to step to it.
/// - Tap the middle to type an exact value.
/// - A screen reader changes it with the usual swipe up and down.
///
/// It is the app's one way to set a number: weight, reps, portions, height.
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
    this.onType,
    this.parse,
    this.min,
    this.max,
    this.round = 0.01,
    this.spacing = 78,
    this.onPanel = false,
  });

  /// The lowest and highest number a person may type. The first and the last
  /// stop when null.
  final double? min, max;

  /// A typed number is rounded to this.
  final double round;

  /// It sits on the dark workout panel, in both modes.
  final bool onPanel;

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

  /// Null types in place, on the dial itself.
  final VoidCallback? onType;

  /// Reads typed text, for a value that is not one plain number.
  final double? Function(String)? parse;

  /// Distance between two stops.
  final double spacing;

  @override
  State<StepDial> createState() => _StepDialState();
}

class _StepDialState extends State<StepDial> with SingleTickerProviderStateMixin {
  late final _c = AnimationController.unbounded(vsync: this)..addListener(_onTick);
  late List<double> _stops;

  /// The field that takes the dial's place while a number is typed.
  TextEditingController? _text;
  final _focus = FocusNode();

  /// The stop last told to the parent.
  int _at = 0;
  bool _held = false;
  bool _touched = false;

  @override
  void initState() {
    super.initState();
    _place();
    _focus.addListener(() {
      if (!_focus.hasFocus) _typed();
    });
  }

  /// Opens the number for typing.
  void _type() {
    if (widget.onType case final f?) return f();
    if (_text != null) return;
    _c.stop();
    final v = !_touched
        ? ''
        : widget.parse != null
        ? widget.format(_stops[_at])
        : fmtNum(_stops[_at], maxDecimals: 2).replaceAll(',', '');
    setState(() {
      _text = TextEditingController(text: v)..selection = TextSelection(baseOffset: 0, extentOffset: v.length);
    });
    _focus.requestFocus();
  }

  /// Takes what was typed. A number out of range changes nothing.
  void _typed() {
    final text = _text;
    if (text == null || !mounted) return;
    final v = (widget.parse ?? parseDecimal)(text.text);
    setState(() => _text = null);
    WidgetsBinding.instance.addPostFrameCallback((_) => text.dispose());
    final lo = widget.min ?? widget.stops.first, hi = widget.max ?? widget.stops.last;
    if (v == null || v.isNaN || v < lo || v > hi) return;
    final w = ((v / widget.round).round() * widget.round * 1000).round() / 1000;
    if (_touched && w == _stops[_at]) return;
    if (!_stops.contains(w)) _stops = [..._stops, w]..sort();
    _at = _stops.indexOf(w);
    _touched = true;
    _c.value = _at.toDouble();
    widget.onChanged(w);
    widget.onSettled(w);
  }

  @override
  void dispose() {
    _focus.dispose();
    _text?.dispose();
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

  ({Color ink, Color soft}) _tones(BuildContext context) {
    final p = context.pal;
    return widget.onPanel ? (ink: p.onPanel, soft: p.onPanelSoft) : (ink: p.ink, soft: p.inkSoft);
  }

  @override
  Widget build(BuildContext context) {
    final c = _tones(context);
    final t = Theme.of(context).textTheme;
    final empty = !_touched && widget.value == null;
    final big = t.displaySmall!.sized(38, em: -0.035, height: 46 / 38).tabular;
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.3);
    final row = 46.0 * scale;
    final spoken = empty ? 'not set' : widget.speak(_stops[_at]);
    if (_text case final text?) {
      final small = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3);
      return SizedBox(
        height: 18 * scale + row + 9,
        child: Column(
          children: [
            Text(
              widget.label,
              style: t.labelSmall!.sized(13, height: 18 / 13).copyWith(color: c.soft),
              textScaler: small,
              maxLines: 1,
            ),
            Expanded(
              child: MediaQuery(
                data: MediaQuery.of(context).copyWith(textScaler: small),
                child: TextField(
                  controller: text,
                  focusNode: _focus,
                  textAlign: TextAlign.center,
                  style: big.copyWith(color: c.ink),
                  cursorColor: c.ink,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  textInputAction: TextInputAction.done,
                  decoration: InputDecoration(
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    contentPadding: EdgeInsets.zero,
                    isCollapsed: true,
                    semanticCounterText: widget.label,
                  ),
                  onSubmitted: (_) => _typed(),
                  onTapOutside: (_) => _focus.unfocus(),
                ),
              ),
            ),
          ],
        ),
      );
    }
    return Semantics(
      container: true,
      label: widget.label,
      value: spoken,
      // On an empty dial the first swipe either way takes the start value.
      increasedValue: empty
          ? widget.speak(_stops[_at])
          : _at < _last
          ? widget.speak(_stops[_at + 1])
          : spoken,
      decreasedValue: empty
          ? widget.speak(_stops[_at])
          : _at > 0
          ? widget.speak(_stops[_at - 1])
          : spoken,
      onIncrease: () => _step(1),
      onDecrease: () => _step(-1),
      onTap: _type,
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
              off == 0 ? _type() : _step(off.sign);
            },
            child: SizedBox(
              height: 18 * scale + row + 9,
              width: box.maxWidth,
              child: Stack(
                clipBehavior: Clip.hardEdge,
                children: [
                  Positioned(
                    left: 0,
                    right: 0,
                    top: 0,
                    height: 18 * scale,
                    child: Text(
                      widget.label,
                      textAlign: TextAlign.center,
                      style: t.labelSmall!.sized(13, height: 18 / 13).copyWith(color: c.soft),
                      textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  for (
                    var i = math.max(0, _c.value.round() - 3);
                    i <= math.min(_stops.length - 1, _c.value.round() + 3);
                    i++
                  )
                    _number(i, mid, 18 * scale, row, big, empty),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    height: 14,
                    child: CustomPaint(
                      painter: _TapePainter(
                        pos: _c.value,
                        spacing: widget.spacing,
                        tick: c.soft,
                        mark: empty ? c.soft : c.ink,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _number(int i, double mid, double top, double row, TextStyle big, bool empty) {
    final c = _tones(context);
    final off = i - _c.value;
    final near = (1 - off.abs()).clamp(0.0, 1.0);
    final text = empty ? (i == _at ? '–' : '') : widget.format(_stops[i]);
    final x = mid + off * widget.spacing;
    // The middle is large and bright; the rest fall back, and fade out
    // towards the edges.
    final alpha = (0.42 + 0.58 * near) * _fadeAt(x, mid * 2);
    return Positioned(
      left: x - 65,
      width: 130,
      top: top,
      height: row,
      child: Transform.scale(
        scale: 0.5 + 0.5 * near,
        child: Center(
          child: Text(
            text,
            style: big.copyWith(color: (empty ? c.soft : c.ink).withValues(alpha: alpha)),
            maxLines: 1,
            softWrap: false,
            textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3),
          ),
        ),
      ),
    );
  }
}

/// The dial fades out over the outer 22% on each side.
double _fadeAt(double x, double width) => math.min(x / (0.22 * width), (width - x) / (0.22 * width)).clamp(0.0, 1.0);

/// The tape's ticks, and the marker that reads it.
class _TapePainter extends CustomPainter {
  _TapePainter({required this.pos, required this.spacing, required this.tick, required this.mark});
  final double pos;
  final double spacing;
  final Color tick;
  final Color mark;

  static const _gap = 12.0;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, mid = w / 2;
    final paint = Paint()..strokeWidth = 1.5;
    // One endless ruler that moves with the numbers.
    for (var x = (mid - pos * spacing) % _gap; x < w; x += _gap) {
      final fade = _fadeAt(x, w);
      if (fade <= 0) continue;
      canvas.drawLine(Offset(x, 5), Offset(x, 14), paint..color = tick.withValues(alpha: 0.6 * fade));
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(mid, 7), width: 3, height: 14), const Radius.circular(2)),
      Paint()..color = mark,
    );
  }

  @override
  bool shouldRepaint(_TapePainter old) =>
      old.pos != pos || old.spacing != spacing || old.mark != mark || old.tick != tick;
}

/// Evenly spaced stops from [from] to [to].
List<double> stopsBetween(double from, double to, double step) => [
  for (var i = 0; from + i * step <= to + step * 1e-6; i++) ((from + i * step) * 1000).round() / 1000,
];

/// Asks for an exact number. Null when the person closes it or types
/// something outside [min]–[max] and gives up.
Future<double?> askNumber(
  BuildContext context, {
  required String title,
  required double? value,
  required double min,
  required double max,
  String? unit,
  bool whole = false,
}) => showAppSheet<double>(
  context,
  (_) => _NumberSheet(title: title, value: value, min: min, max: max, unit: unit, whole: whole),
);

class _NumberSheet extends StatefulWidget {
  const _NumberSheet({
    required this.title,
    required this.value,
    required this.min,
    required this.max,
    required this.unit,
    required this.whole,
  });
  final String title;
  final double? value;
  final double min, max;
  final String? unit;
  final bool whole;

  @override
  State<_NumberSheet> createState() => _NumberSheetState();
}

class _NumberSheetState extends State<_NumberSheet> {
  late final _text = TextEditingController(
    text: widget.value == null ? '' : fmtNum(widget.value, maxDecimals: 2).replaceAll(',', ''),
  );
  String? _error;

  @override
  void initState() {
    super.initState();
    _text.selection = TextSelection(baseOffset: 0, extentOffset: _text.text.length);
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _done() {
    final v = parseDecimal(_text.text);
    if (v == null || v.isNaN || v < widget.min || v > widget.max || (widget.whole && v != v.roundToDouble())) {
      setState(() => _error = 'Enter a number from ${fmtNum(widget.min)} to ${fmtNum(widget.max)}.');
      return;
    }
    Navigator.pop(context, v);
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(Space.gutter, Space.xl, Space.gutter, Space.xl),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _text,
          autofocus: true,
          keyboardType: TextInputType.numberWithOptions(decimal: !widget.whole),
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _done(),
          decoration: InputDecoration(
            labelText: widget.title,
            suffixText: widget.unit,
            errorText: _error,
            errorMaxLines: 2,
          ),
        ),
        const SizedBox(height: Space.l),
        FilledButton(onPressed: _done, child: const Text('Done')),
      ],
    ),
  );
}

/// One number on a dial in a sheet, with one button.
Future<double?> showDialSheet(
  BuildContext context, {
  required String title,

  /// The words over the dial, such as "kg today".
  required String label,
  String? note,
  required double? value,
  required double start,
  required List<double> stops,
  required String unit,
  String button = 'Save',
  int decimals = 1,
  double spacing = 84,
}) => showAppSheet<double>(
  context,
  (_) => _DialSheet(
    title: title,
    label: label,
    note: note,
    value: value,
    start: start,
    stops: stops,
    unit: unit,
    button: button,
    decimals: decimals,
    spacing: spacing,
  ),
);

class _DialSheet extends StatefulWidget {
  const _DialSheet({
    required this.title,
    required this.label,
    required this.note,
    required this.value,
    required this.start,
    required this.stops,
    required this.unit,
    required this.button,
    required this.decimals,
    required this.spacing,
  });
  final String title, label, unit, button;
  final String? note;
  final double? value;
  final double start, spacing;
  final List<double> stops;
  final int decimals;

  @override
  State<_DialSheet> createState() => _DialSheetState();
}

class _DialSheetState extends State<_DialSheet> {
  late double? _v = widget.value;

  @override
  Widget build(BuildContext context) {
    String f(double v) => fmtNum(v, maxDecimals: widget.decimals);
    return SheetBody(
      title: widget.title,
      center: true,
      children: [
        const SizedBox(height: Space.s),
        StepDial(
          label: widget.label,
          value: _v,
          start: widget.start,
          stops: widget.stops,
          format: f,
          speak: (v) => '${f(v)} ${widget.unit}',
          spacing: widget.spacing,
          round: widget.decimals == 0 ? 1 : 0.1,
          onChanged: (v) => setState(() => _v = v),
          onSettled: (v) => setState(() => _v = v),
        ),
        const SizedBox(height: 14),
        if (widget.note != null)
          Text(widget.note!, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 20),
        // A dial that was not touched saves the number it shows.
        FilledButton(onPressed: () => Navigator.pop(context, _v ?? widget.start), child: Text(widget.button)),
      ],
    );
  }
}
