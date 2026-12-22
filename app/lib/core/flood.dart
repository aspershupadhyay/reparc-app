import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'motion.dart';
import 'under_sheet.dart';

/// Where the last finger went down. A new colour or a new screen opens from
/// there, so the change starts at the thing that caused it.
abstract final class LastTouch {
  static Offset? _at;
  static final _since = Stopwatch();

  static void down(PointerDownEvent e) {
    _at = e.position;
    _since
      ..reset()
      ..start();
  }

  /// The spot, or null when the last touch was not just now.
  static Offset? get recent => _at != null && _since.isRunning && _since.elapsedMilliseconds < 1500 ? _at : null;
}

/// How long a flood takes, and its curve.
const floodTime = Duration(milliseconds: 560);
const floodCurve = Cubic(0.45, 0, 0.15, 1);

/// The distance from [from] to the farthest corner of [size].
double floodReach(Offset from, Size size) => [
  Offset.zero,
  size.topRight(Offset.zero),
  size.bottomLeft(Offset.zero),
  size.bottomRight(Offset.zero),
].map((c) => (c - from).distance).reduce(math.max);

/// Clips to a circle that grows from 24 px to the whole screen.
class FloodClipper extends CustomClipper<Path> {
  FloodClipper(this.t, this.from) : super(reclip: t);
  final Animation<double> t;
  final Offset from;

  @override
  Path getClip(Size size) {
    final v = floodCurve.transform(t.value.clamp(0.0, 1.0));
    return Path()..addOval(Rect.fromCircle(center: from, radius: 24 + (floodReach(from, size) - 24) * v));
  }

  @override
  bool shouldReclip(FloodClipper old) => old.from != from || old.t != t;
}

/// When [id] changes, the new look floods out as a circle over the old one.
///
/// It keeps one picture of the old look and cuts a growing hole in it, so
/// the new screen itself is drawn as usual. With reduced motion the look
/// simply changes.
class Flood extends StatefulWidget {
  const Flood({super.key, required this.id, required this.from, required this.child});
  final Object id;

  /// The middle of the circle, in screen pixels, asked for at the change.
  final Offset Function(Size size) from;
  final Widget child;

  @override
  State<Flood> createState() => _FloodState();
}

class _FloodState extends State<Flood> with SingleTickerProviderStateMixin {
  final _snap = GlobalKey();
  late final _c = AnimationController(vsync: this, duration: floodTime)
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) _clear();
    });
  ui.Image? _old;
  Offset _from = Offset.zero;

  void _clear() {
    final o = _old;
    if (o == null) return;
    if (mounted) setState(() => _old = null);
    o.dispose();
  }

  @override
  void didUpdateWidget(Flood old) {
    super.didUpdateWidget(old);
    if (old.id == widget.id || reduceMotion(context)) return;
    final box = _snap.currentContext?.findRenderObject();
    if (box is! _RenderSnap || !box.hasSize) return;
    // Lower than the screen's own density: it shows for half a second.
    final image = box.snap(math.min(2, MediaQuery.devicePixelRatioOf(context)));
    if (image == null) return;
    _old?.dispose();
    _old = image;
    _from = widget.from(box.size);
    _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    _old?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      _Snap(key: _snap, child: widget.child),
      if (_old case final image?)
        Positioned.fill(
          child: IgnorePointer(child: CustomPaint(painter: HolePainter(image, _c, _from, floodCurve))),
        ),
    ],
  );
}

/// Holds its child on a layer of its own, so its last frame can be kept.
class _Snap extends SingleChildRenderObjectWidget {
  const _Snap({super.key, super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderSnap();
}

class _RenderSnap extends RenderProxyBox {
  @override
  bool get isRepaintBoundary => true;

  /// The last frame that was painted, or null before the first one.
  ui.Image? snap(double ratio) {
    final l = layer;
    if (l is! OffsetLayer || size.isEmpty) return null;
    try {
      return l.toImageSync(Offset.zero & size, pixelRatio: ratio);
    } catch (_) {
      return null;
    }
  }
}

/// The old picture, with a growing hole that shows what is under it.
class HolePainter extends CustomPainter {
  HolePainter(this.image, this.t, this.from, this.curve) : super(repaint: t);
  final ui.Image image;
  final Animation<double> t;
  final Offset from;
  final Curve curve;

  @override
  void paint(Canvas canvas, Size size) {
    final r = floodReach(from, size) * curve.transform(t.value.clamp(0.0, 1.0));
    canvas.save();
    canvas.clipPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(Offset.zero & size)
        ..addOval(Rect.fromCircle(center: from, radius: r)),
    );
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      Offset.zero & size,
      Paint()..filterQuality = FilterQuality.medium,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(HolePainter o) => o.image != image || o.from != from;
}

/// A full-screen page that opens as a circle from the finger, and slides
/// down when it closes. The live workout and a recorded run open this way.
class FloodPage<T> extends Page<T> {
  const FloodPage({super.key, required this.child});
  final Widget child;

  @override
  Route<T> createRoute(BuildContext context) => _FloodRoute<T>(this);
}

class _FloodRoute<T> extends PageRoute<T> {
  _FloodRoute(FloodPage<T> page) : super(settings: page, fullscreenDialog: true);

  final _from = LastTouch.recent;

  @override
  Duration get transitionDuration => floodTime;
  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 440);
  @override
  bool get maintainState => true;
  @override
  bool get opaque => true;
  @override
  Color? get barrierColor => null;
  @override
  String? get barrierLabel => null;

  @override
  Widget buildPage(BuildContext context, Animation<double> a, Animation<double> b) =>
      Semantics(scopesRoute: true, explicitChildNodes: true, child: (settings as FloodPage<T>).child);

  @override
  Widget buildTransitions(BuildContext context, Animation<double> a, Animation<double> b, Widget child) {
    final page = UnderSheet(route: this, child: child);
    if (reduceMotion(context)) return page;
    return _FloodTransition(animation: a, from: _from, child: page);
  }
}

class _FloodTransition extends StatelessWidget {
  const _FloodTransition({required this.animation, required this.from, required this.child});
  final Animation<double> animation;
  final Offset? from;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: animation,
    child: RepaintBoundary(child: child),
    builder: (context, child) {
      final out = animation.status == AnimationStatus.reverse;
      final size = MediaQuery.sizeOf(context);
      // One tree for both ways, so the page keeps its state.
      return FractionalTranslation(
        translation: Offset(0, out ? const Cubic(0.4, 0, 0.2, 1).transform(1 - animation.value) : 0),
        child: ClipPath(
          clipBehavior: out || animation.isCompleted ? Clip.none : Clip.antiAlias,
          clipper: FloodClipper(
            out ? kAlwaysCompleteAnimation : animation,
            from ?? Offset(size.width / 2, size.height - 60),
          ),
          child: child,
        ),
      );
    },
  );
}
