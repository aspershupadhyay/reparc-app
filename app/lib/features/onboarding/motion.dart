import 'package:flutter/material.dart';

import '../../core/motion.dart';
import '../../core/tokens.dart';

/// One step of setup after another. The old step leaves to one side while
/// the new one comes in from the other; going back turns both round.
class StepSwitcher extends StatefulWidget {
  const StepSwitcher({
    super.key,
    required this.id,
    required this.child,
    this.back = false,
    this.leaveBy = 40,
    this.leaveIn = const Duration(milliseconds: 200),
  });

  /// A new id is a new step.
  final Object id;
  final Widget child;
  final bool back;
  final double leaveBy;
  final Duration leaveIn;

  @override
  State<StepSwitcher> createState() => _StepSwitcherState();
}

class _Step {
  _Step(this.id, this.child, this.come);
  final Object id;
  Widget child;
  final AnimationController come;
  AnimationController? leave;

  /// 1 when setup moves forward, -1 when it goes back.
  double way = 1;
  final key = UniqueKey();

  void dispose() {
    come.dispose();
    leave?.dispose();
  }
}

class _StepSwitcherState extends State<StepSwitcher> with TickerProviderStateMixin {
  static const _come = Duration(milliseconds: 420);
  late final List<_Step> _steps = [
    _Step(widget.id, widget.child, AnimationController(vsync: this, duration: _come, value: 1)),
  ];

  @override
  void didUpdateWidget(StepSwitcher old) {
    super.didUpdateWidget(old);
    final now = _steps.last;
    if (widget.id == now.id) {
      now.child = widget.child;
      return;
    }
    final way = widget.back ? -1.0 : 1.0;
    final next = _Step(widget.id, widget.child, AnimationController(vsync: this, duration: _come))..way = way;
    if (reduceMotion(context)) {
      for (final s in _steps) {
        s.dispose();
      }
      _steps
        ..clear()
        ..add(next..come.value = 1);
      return;
    }
    now.way = way;
    now.leave ??= AnimationController(vsync: this, duration: widget.leaveIn)
      ..forward().whenComplete(() {
        if (!mounted) return;
        setState(() => _steps.remove(now));
        now.dispose();
      });
    _steps.add(next..come.forward());
  }

  @override
  void dispose() {
    for (final s in _steps) {
      s.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      for (final s in _steps)
        KeyedSubtree(
          key: s.key,
          child: AnimatedBuilder(
            animation: Listenable.merge([s.come, s.leave]),
            child: RepaintBoundary(child: s.child),
            builder: (_, child) {
              final out = s.leave, v = Motion.glide.transform(out?.value ?? s.come.value);
              return IgnorePointer(
                ignoring: out != null,
                child: ExcludeSemantics(
                  excluding: out != null,
                  child: Opacity(
                    opacity: (out == null ? v : 1 - v).clamp(0.0, 1.0),
                    child: Transform.translate(
                      offset: Offset(out == null ? 70 * s.way * (1 - v) : -widget.leaveBy * s.way * v, 0),
                      child: child,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
    ],
  );
}

/// Comes up into place once, after [delay]. Rows with rising delays arrive
/// one after the other.
class Arrive extends StatefulWidget {
  const Arrive({
    super.key,
    required this.child,
    required this.delay,
    this.time = const Duration(milliseconds: 380),
    this.dy = 16,
  });

  /// An answer row of a question: quick, and close behind the one above.
  Arrive.row(int order, {super.key, required this.child})
    : delay = Duration(milliseconds: 60 + 34 * order),
      time = const Duration(milliseconds: 380),
      dy = 16;

  final Widget child;
  final Duration delay, time;
  final double dy;

  @override
  State<Arrive> createState() => _ArriveState();
}

class _ArriveState extends State<Arrive> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: widget.delay + widget.time);
  late final _v = CurvedAnimation(
    parent: _c,
    curve: Interval(widget.delay.inMilliseconds / _c.duration!.inMilliseconds, 1, curve: Motion.glide),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c.status != AnimationStatus.dismissed) return;
    reduceMotion(context) ? _c.value = 1 : _c.forward();
  }

  @override
  void dispose() {
    _v.dispose();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _v,
    child: widget.child,
    builder: (_, child) => Opacity(
      opacity: _v.value.clamp(0.0, 1.0),
      child: Transform.translate(offset: Offset(0, widget.dy * (1 - _v.value)), child: child),
    ),
  );
}
