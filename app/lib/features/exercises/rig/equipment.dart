import 'math3d.dart';

/// Equipment drawn with the body. Positions follow the hands where needed.
sealed class Equip {
  const Equip();
}

class Barbell extends Equip {
  const Barbell({this.plates = true, this.length = 1.9});
  final bool plates;

  /// Bar length in metres. 1.9 is a short Olympic-style bar; 1.25 is an EZ bar.
  final double length;
}

class Dumbbells extends Equip {
  const Dumbbells({this.neutral = true});

  /// True when palms face each other, so the handle runs front to back.
  final bool neutral;
}

/// One weight held in both hands, like a goblet squat or kettlebell swing.
class HeldWeight extends Equip {
  const HeldWeight();
}

class PullUpBar extends Equip {
  const PullUpBar(this.height);
  final double height;
}

class DipBars extends Equip {
  const DipBars(this.height);
  final double height;
}

/// A cable from a fixed anchor to the hands.
class Cable extends Equip {
  const Cable(this.anchor, {this.hand});
  final V3 anchor;

  /// 'l' or 'r' for a one-hand cable. Null attaches to both hands.
  final String? hand;
}

/// A box shape, such as a bench, a seat, or a step.
class Block extends Equip {
  const Block(this.center, this.size, {this.tilt = 0, this.pad = true});
  final V3 center;

  /// Width (x), height (y), and length (z).
  final V3 size;

  /// Tilt about the x axis in degrees, for an incline bench.
  final double tilt;
  final bool pad;
}

class Mat extends Equip {
  const Mat();
}
