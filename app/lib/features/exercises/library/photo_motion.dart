import 'package:flutter/material.dart';

import '../../../core/chalk.dart';
import '../../../core/icons.dart';
import '../../../core/motion.dart';
import '../../../core/palette.dart';
import '../../../core/tokens.dart';

/// One part of a rep: how long it takes, and the blend between the start (0)
/// and the end (1) photo.
const _rep = <(double seconds, double from, double to)>[
  (1.0, 0, 0),
  (1.3, 0, 1),
  (0.9, 1, 1),
  (2.3, 1, 0),
];

final double _repSeconds = _rep.fold(0.0, (a, p) => a + p.$1);

/// The start and the end of a movement, played as a slow, steady rep. Tap to
/// stop it. With reduced motion it stands still, and a tap shows the other
/// position.
class PhotoMotion extends StatefulWidget {
  const PhotoMotion({super.key, required this.photos, required this.name});
  final (String, String) photos;
  final String name;

  @override
  State<PhotoMotion> createState() => _PhotoMotionState();
}

class _PhotoMotionState extends State<PhotoMotion> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: (_repSeconds * 1000).round()),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (!reduceMotion(context)) _c.repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  static double _blend(double v) {
    var t = v * _repSeconds;
    for (final (s, a, b) in _rep) {
      if (t <= s) return a + (b - a) * Curves.easeInOut.transform(t / s);
      t -= s;
    }
    return 0;
  }

  void _tap() {
    if (reduceMotion(context)) {
      // The middle of the hold at the end, or the start.
      final end = (_rep[0].$1 + _rep[1].$1 + 0.1) / _repSeconds;
      setState(() => _c.value = _blend(_c.value) > 0.5 ? 0 : end);
    } else {
      _c.isAnimating ? _c.stop() : _c.repeat();
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal, still = reduceMotion(context);
    Widget photo(String path) => Image.asset(
      path,
      fit: BoxFit.cover,
      gaplessPlayback: true,
      errorBuilder: (_, _, _) => ColoredBox(color: p.surfaceAlt),
    );
    // The app is black, white, and steel, so the photos are too. A saturation
    // of zero, with the usual luminance weights.
    const grey = ColorFilter.matrix([
      0.2126, 0.7152, 0.0722, 0, 0, //
      0.2126, 0.7152, 0.0722, 0, 0, //
      0.2126, 0.7152, 0.0722, 0, 0, //
      0, 0, 0, 1, 0, //
    ]);
    return Semantics(
      image: true,
      button: true,
      label: '${widget.name}, start and end position',
      excludeSemantics: true,
      onTap: _tap,
      child: GestureDetector(
        onTap: _tap,
        child: ClipRRect(
          borderRadius: Radii.medium,
          child: AspectRatio(
            aspectRatio: 1.5,
            child: Stack(
              fit: StackFit.expand,
              children: [
                ColorFiltered(
                  colorFilter: grey,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      photo(widget.photos.$1),
                      FadeTransition(
                        opacity: _c.drive(_Blend()),
                        child: photo(widget.photos.$2),
                      ),
                    ],
                  ),
                ),
                Positioned(
                  right: 10,
                  bottom: 10,
                  child: PillButton(
                    label: still ? 'Other position' : (_c.isAnimating ? 'Pause' : 'Play'),
                    glyph: still ? AppGlyph.swap : (_c.isAnimating ? AppGlyph.pause : AppGlyph.play),
                    onTap: _tap,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Blend extends Animatable<double> {
  @override
  double transform(double t) => _PhotoMotionState._blend(t);
}
