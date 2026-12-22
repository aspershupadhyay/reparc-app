import 'package:flutter/animation.dart';
import 'package:flutter/painting.dart';

/// Shared size and motion tokens. Colours live in palette.dart.
/// See handbook/02-experience-and-design.md, 3.8 and 3.11.
abstract final class Space {
  static const xs = 4.0;
  static const s = 8.0;
  static const m = 12.0;
  static const l = 16.0;
  static const xl = 24.0;
  static const xxl = 32.0;

  /// Side margin of every page.
  static const gutter = 20.0;

  /// Space above a new section.
  static const section = 44.0;
}

abstract final class Radii {
  // iOS-like corners: grouped lists 10, controls 14, cards 18.
  static const s = 10.0;
  static const m = 14.0;
  static const l = 18.0;

  static const small = BorderRadius.all(Radius.circular(s));
  static const medium = BorderRadius.all(Radius.circular(m));
  static const large = BorderRadius.all(Radius.circular(l));
}

abstract final class IconSizes {
  static const s = 20.0;
  static const m = 24.0;
}

/// Minimum touch target in logical pixels.
const double minTarget = 48;

/// Motion tokens, from the accepted Chalk prototype (handbook 3.11, D-040).
abstract final class Motion {
  /// A press.
  static const quick = Duration(milliseconds: 160);
  static const standard = Duration(milliseconds: 200);
  static const expanded = Duration(milliseconds: 280);
  static const chart = Duration(milliseconds: 220);

  /// A change of tab, a segment, the line under a word.
  static const page = Duration(milliseconds: 340);

  /// A page that opens over another, and a sheet.
  static const push = Duration(milliseconds: 460);

  /// Rolling digits.
  static const settle = Duration(milliseconds: 600);

  /// A bar or a ring that fills.
  static const fill = Duration(milliseconds: 700);

  /// A line that draws itself.
  static const draw = Duration(milliseconds: 1000);

  static const enter = Curves.easeOut;
  static const exit = Curves.easeIn;
  static const change = Curves.easeInOut;

  /// Starts fast and lands softly. The app's own curve for movement.
  static const glide = Cubic(0.2, 0.8, 0.2, 1);

  /// Goes a little too far, then comes back: a plate meeting its collar.
  static const seat = Cubic(0.22, 1.25, 0.36, 1);
}
