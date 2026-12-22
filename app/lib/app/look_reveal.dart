import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../core/flood.dart';
import '../core/motion.dart';

/// Opens the new light or dark look as a circle from the control that was
/// tapped. It takes one picture of the old look, lets the app switch under
/// it, and cuts a growing hole in the picture.
///
/// With reduced motion, or if the picture cannot be taken, the look simply
/// changes.
class LookReveal extends StatefulWidget {
  const LookReveal({super.key, required this.child});
  final Widget child;

  static LookRevealState? maybeOf(BuildContext context) => context.findAncestorStateOfType<LookRevealState>();

  @override
  State<LookReveal> createState() => LookRevealState();
}

class LookRevealState extends State<LookReveal> with SingleTickerProviderStateMixin {
  final _key = GlobalKey();
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 620))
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

  /// Runs [change] and reveals its result from the middle of [from].
  Future<void> run(BuildContext from, Future<void> Function() change) async {
    if (reduceMotion(context)) return change();
    final box = from.findRenderObject();
    final boundary = _key.currentContext?.findRenderObject();
    if (box is RenderBox && boundary is RenderRepaintBoundary && boundary.hasSize) {
      try {
        // Lower than the screen's own density: the picture shows for half a
        // second, and a full one can take 15 MB.
        final image = boundary.toImageSync(pixelRatio: math.min(2, MediaQuery.devicePixelRatioOf(context)));
        _clear();
        setState(() {
          _old = image;
          _from = box.localToGlobal(box.size.center(Offset.zero), ancestor: boundary);
        });
      } catch (_) {
        _clear();
      }
    }
    await change();
    if (_old == null || !mounted) return;
    // Two frames, so the new look is painted before the hole opens.
    await WidgetsBinding.instance.endOfFrame;
    await WidgetsBinding.instance.endOfFrame;
    if (mounted) _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    _old?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    textDirection: TextDirection.ltr,
    fit: StackFit.expand,
    children: [
      RepaintBoundary(key: _key, child: widget.child),
      if (_old case final image?)
        Positioned.fill(
          child: AbsorbPointer(child: CustomPaint(painter: HolePainter(image, _c, _from, Curves.easeInOutCubic))),
        ),
    ],
  );
}
