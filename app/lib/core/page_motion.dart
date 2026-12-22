import 'package:flutter/material.dart';

import 'tokens.dart';

/// How a page opens over another on Android: it slides in from the right,
/// and the page below moves back a little and dims (handbook 3.11).
///
/// While the finger swipes back, Android's own predictive back preview runs
/// instead.
class ChalkPushBuilder extends PageTransitionsBuilder {
  const ChalkPushBuilder();

  @override
  Duration get transitionDuration => Motion.push;

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 380);

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => const PredictiveBackPageTransitionsBuilder().buildTransitions(
    route,
    context,
    // The system's own motion only sees this page while a gesture runs.
    _InGesture(animation, route, 1),
    _InGesture(secondaryAnimation, route, 0),
    _Push(route: route, animation: animation, secondary: secondaryAnimation, child: child),
  );
}

/// The parent's value during a back gesture, and [rest] at other times.
class _InGesture extends Animation<double> with AnimationWithParentMixin<double> {
  _InGesture(this.parent, this.route, this.rest);
  @override
  final Animation<double> parent;
  final PageRoute<Object?> route;
  final double rest;

  @override
  double get value => route.popGestureInProgress ? parent.value : rest;
}

class _Push extends StatefulWidget {
  const _Push({required this.route, required this.animation, required this.secondary, required this.child});
  final PageRoute<Object?> route;
  final Animation<double> animation, secondary;
  final Widget child;

  @override
  State<_Push> createState() => _PushState();
}

class _PushState extends State<_Push> {
  late CurvedAnimation _in, _under;

  void _curves() {
    _in = CurvedAnimation(parent: widget.animation, curve: Motion.glide, reverseCurve: Motion.glide.flipped);
    _under = CurvedAnimation(parent: widget.secondary, curve: Motion.glide, reverseCurve: Motion.glide.flipped);
  }

  @override
  void initState() {
    super.initState();
    _curves();
  }

  @override
  void didUpdateWidget(_Push old) {
    super.didUpdateWidget(old);
    if (old.animation == widget.animation && old.secondary == widget.secondary) return;
    _in.dispose();
    _under.dispose();
    _curves();
  }

  @override
  void dispose() {
    _in.dispose();
    _under.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: Listenable.merge([_in, _under]),
    child: RepaintBoundary(child: widget.child),
    builder: (context, child) {
      final gesture = widget.route.popGestureInProgress;
      final x = gesture ? 0.0 : 1 - _in.value, back = gesture ? 0.0 : _under.value;
      return FractionalTranslation(
        translation: Offset(x - 0.28 * back, 0),
        child: DecoratedBox(
          decoration: BoxDecoration(
            boxShadow: x == 0
                ? null
                : [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.6),
                      offset: const Offset(-20, 0),
                      blurRadius: 40,
                      spreadRadius: -30,
                    ),
                  ],
          ),
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(color: back == 0 ? null : Colors.black.withValues(alpha: 0.18 * back)),
            child: child,
          ),
        ),
      );
    },
  );
}
