import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../../core/motion.dart';
import '../../../core/palette.dart';
import '../rig/anatomy.dart';
import 'clay_model.dart';
import 'clay_paint.dart';

/// The 3D body. Drag sideways to turn it; tap a muscle to pick it. Lit
/// muscles, the turn, the height, and the change from one body to the other
/// all glide to their new value.
class ClayBody extends StatefulWidget {
  const ClayBody({
    super.key,
    required this.female,
    required this.label,
    this.lit = const {},
    this.yaw = -0.45,
    this.cy = 0.9,
    this.ch = 1.96,
    this.turn = true,
    this.onPick,
    this.shape,
  });

  final bool female;

  /// 0 is the male body, 1 the female one, and between them a mix. Null
  /// follows [female].
  final double? shape;
  double get _shape => shape ?? (female ? 1 : 0);

  /// What the picture shows, for a screen reader.
  final String label;

  /// 0 to 1 for each muscle.
  final Map<Muscle, double> lit;
  final double yaw, cy, ch;
  final bool turn;
  final ValueChanged<Muscle>? onPick;

  @override
  State<ClayBody> createState() => _ClayBodyState();
}

class _ClayBodyState extends State<ClayBody> with SingleTickerProviderStateMixin {
  late final _s = _Scene();
  Ticker? _ticker;
  Duration _last = Duration.zero;
  ClayPainter? _painter = ClayMesh.cached == null ? null : ClayPainter(ClayMesh.cached!);

  /// Where the body is going, and its spin after a flick.
  late double _yaw = widget.yaw;
  double _spin = 0;
  bool _held = false;

  @override
  void initState() {
    super.initState();
    _s
      ..yaw = _yaw
      ..sex = widget._shape
      ..cy = widget.cy
      ..ch = widget.ch;
    _s.lit = _goal();
    if (_painter == null) {
      ClayMesh.load().then(
        (m) {
          if (mounted) setState(() => _painter = ClayPainter(m));
        },
        // Without the mesh the page still works: every choice on the body
        // is also a row or a word.
        onError: (Object _) {},
      );
    }
  }

  List<double> _goal() => [for (final m in mapMuscles) widget.lit[m] ?? 0];

  @override
  void didUpdateWidget(ClayBody old) {
    super.didUpdateWidget(old);
    if (old.yaw != widget.yaw) {
      // The short way round.
      _yaw = widget.yaw + ((_s.yaw - widget.yaw) / (2 * math.pi)).round() * 2 * math.pi;
      _spin = 0;
    }
    if (reduceMotion(context)) {
      _s
        ..yaw = _yaw
        ..sex = widget._shape
        ..cy = widget.cy
        ..ch = widget.ch
        ..lit = _goal()
        ..changed();
      return;
    }
    _wake();
  }

  @override
  void dispose() {
    _ticker?.dispose();
    _s.dispose();
    super.dispose();
  }

  void _wake() {
    final t = _ticker ??= createTicker(_frame);
    if (t.isActive) return;
    _last = Duration.zero;
    t.start();
  }

  void _frame(Duration now) {
    final dt = math.min(0.05, _last == Duration.zero ? 0.016 : (now - _last).inMicroseconds / 1e6);
    _last = now;
    var busy = false;
    if (_spin != 0 && !_held) {
      _yaw += _spin * dt;
      _spin *= math.exp(-dt * 3.2);
      if (_spin.abs() < 0.05) _spin = 0;
      _s.yaw = _yaw;
      busy = true;
    }
    final k = 1 - math.exp(-dt * 9);
    double go(double from, double to, [double close = 0.0008]) {
      if ((to - from).abs() <= close) return to;
      busy = true;
      return from + (to - from) * k;
    }

    _s
      ..yaw = _held ? _yaw : go(_s.yaw, _yaw)
      ..sex = go(_s.sex, widget._shape)
      ..cy = go(_s.cy, widget.cy)
      ..ch = go(_s.ch, widget.ch);
    for (final (i, m) in mapMuscles.indexed) {
      _s.lit[i] = go(_s.lit[i], widget.lit[m] ?? 0, 0.004);
    }
    _s.changed();
    if (!busy) _ticker?.stop();
  }

  void _drag(DragUpdateDetails d) {
    _spin = 0;
    _yaw += d.delta.dx * 0.011;
    _s
      ..yaw = _yaw
      ..changed();
  }

  void _release([double velocity = 0]) {
    setState(() => _held = false);
    if (velocity.abs() < 40 || reduceMotion(context)) return;
    _spin = (velocity * 0.011).clamp(-9.0, 9.0);
    _wake();
  }

  void _tap(TapUpDetails d) {
    final i = _painter?.pick(d.localPosition);
    if (i != null) widget.onPick?.call(mapMuscles[i]);
  }

  /// A quarter turn, for a screen reader's swipe.
  void _quarter(double by) {
    // The build says which side shows now.
    setState(() => _yaw += by * math.pi / 2);
    if (reduceMotion(context)) {
      _s
        ..yaw = _yaw
        ..changed();
    } else {
      _wake();
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal, dark = p.bg.computeLuminance() < 0.2;
    final painter = _painter;
    return Semantics(
      image: true,
      label: widget.label,
      onIncrease: widget.turn ? () => _quarter(1) : null,
      onDecrease: widget.turn ? () => _quarter(-1) : null,
      value: widget.turn ? _facing : null,
      increasedValue: widget.turn ? 'Turned' : null,
      decreasedValue: widget.turn ? 'Turned' : null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onHorizontalDragStart: widget.turn ? (_) => _held = true : null,
        onHorizontalDragUpdate: widget.turn ? _drag : null,
        onHorizontalDragEnd: widget.turn ? (d) => _release(d.velocity.pixelsPerSecond.dx) : null,
        onHorizontalDragCancel: widget.turn ? _release : null,
        onTapUp: widget.onPick == null ? null : _tap,
        child: RepaintBoundary(
          child: AnimatedOpacity(
            opacity: painter == null ? 0 : 1,
            duration: motionOf(context, const Duration(milliseconds: 500)),
            child: CustomPaint(
              size: Size.infinite,
              isComplex: _painter != null,
              painter: painter == null ? null : _BodyPainter(painter, _s, dark ? Clay.dark : Clay.light),
            ),
          ),
        ),
      ),
    );
  }

  String get _facing {
    final y = _yaw % (2 * math.pi);
    if (y < math.pi / 4 || y > 7 * math.pi / 4) return 'Front';
    return y > 3 * math.pi / 4 && y < 5 * math.pi / 4 ? 'Back' : 'Side';
  }
}

/// What the next frame shows. Changing it repaints only the body.
class _Scene extends ChangeNotifier {
  double yaw = 0, sex = 0, cy = 0.9, ch = 1.96;
  List<double> lit = const [];
  void changed() => notifyListeners();
}

class _BodyPainter extends CustomPainter {
  _BodyPainter(this.body, this.s, this.look) : super(repaint: s);
  final ClayPainter body;
  final _Scene s;
  final ClayColors look;

  @override
  void paint(Canvas canvas, Size size) =>
      body.paint(canvas, size, ClayPose(yaw: s.yaw, sex: s.sex, cy: s.cy, ch: s.ch), s.lit, look);

  @override
  bool shouldRepaint(_BodyPainter o) => o.body != body || o.look != look;
}
