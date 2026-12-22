import 'package:flutter/material.dart';

/// Colour roles for one brightness, the Chalk palette: black, white, and
/// steel. Screens read colours only from here.
///
/// Colour comes from real things: weight plates ([PlateColors]) and food
/// ([FoodColors]). Everything the app itself draws is ink, a grey, or a
/// status colour (handbook 3.8, D-040).
@immutable
class Palette extends ThemeExtension<Palette> {
  const Palette({
    required this.bg,
    required this.surface,
    required this.surfaceAlt,
    required this.line,
    required this.track,
    required this.bar,
    required this.ink,
    required this.inkSoft,
    required this.inverse,
    required this.sheet,
    required this.dish,
    required this.well,
    required this.panel,
    required this.panelRaised,
    required this.panelTrack,
    required this.onPanel,
    required this.onPanelSoft,
    required this.success,
    required this.warning,
    required this.error,
    required this.tone1,
    required this.tone2,
    required this.tone3,
    required this.tone4,
  });

  final Color bg;

  /// A raised group on [bg], such as a settings list.
  final Color surface;

  /// Fills a quiet button, a field, or a segmented control.
  final Color surfaceAlt;
  final Color line;

  /// The empty part of a bar, a ring, or a switch.
  final Color track;

  /// Chart marks that are not the newest one.
  final Color bar;
  final Color ink;
  final Color inkSoft;

  /// Text on [ink].
  final Color inverse;

  /// A bottom sheet, one step above [bg].
  final Color sheet;

  /// The dinner plate and its middle.
  final Color dish;
  final Color well;

  /// The live workout while you lift, and the 3D views: black in both modes.
  final Color panel;
  final Color panelRaised;
  final Color panelTrack;
  final Color onPanel;
  final Color onPanelSoft;

  /// Status only, always with an icon or a word next to it.
  final Color success;
  final Color warning;
  final Color error;

  /// Data in one chart that needs more than one shade, from the most to
  /// the least important. Each meets 3:1 on [bg] and [surface].
  final Color tone1;
  final Color tone2;
  final Color tone3;
  final Color tone4;

  /// Selection, links, and the main button: ink in both modes.
  Color get brand => ink;
  Color get onBrand => inverse;
  Color get brandSoft => surfaceAlt;
  Color get toneSoft => surfaceAlt;
  Color get action => ink;
  Color get onAction => inverse;

  /// The accent on [panel].
  Color get energy => onPanel;
  Color get onEnergy => const Color(0xFF111214);

  Brightness get brightness => bg.computeLuminance() > 0.5 ? Brightness.light : Brightness.dark;

  static const light = Palette(
    bg: Color(0xFFF6F6F7),
    surface: Color(0xFFFFFFFF),
    surfaceAlt: Color(0xFFEAEBED),
    line: Color(0xFFE1E2E5),
    track: Color(0xFFDDDEE2),
    bar: Color(0xFFC6C8CE),
    ink: Color(0xFF111214),
    inkSoft: Color(0xFF62656B),
    inverse: Color(0xFFFFFFFF),
    sheet: Color(0xFFFBFBFC),
    dish: Color(0xFFFFFFFF),
    well: Color(0xFFF0F0F2),
    panel: Color(0xFF050506),
    panelRaised: Color(0xFF1D1F22),
    panelTrack: Color(0xFF2A2C31),
    onPanel: Color(0xFFFFFFFF),
    onPanelSoft: Color(0xFFA0A3AA),
    success: Color(0xFF1E7B3C),
    warning: Color(0xFF9A5B00),
    error: Color(0xFFC4161C),
    tone1: Color(0xFF111214),
    tone2: Color(0xFF4A4D53),
    tone3: Color(0xFF6B6E75),
    tone4: Color(0xFF85888F),
  );

  static const dark = Palette(
    bg: Color(0xFF0E0F11),
    surface: Color(0xFF17181B),
    surfaceAlt: Color(0xFF1E2023),
    line: Color(0xFF25272B),
    track: Color(0xFF2A2C31),
    bar: Color(0xFF45484F),
    ink: Color(0xFFF4F5F6),
    inkSoft: Color(0xFF9A9DA4),
    inverse: Color(0xFF111214),
    sheet: Color(0xFF17181B),
    dish: Color(0xFF303238),
    well: Color(0xFF26282D),
    panel: Color(0xFF050506),
    panelRaised: Color(0xFF1D1F22),
    panelTrack: Color(0xFF2A2C31),
    onPanel: Color(0xFFFFFFFF),
    onPanelSoft: Color(0xFFA0A3AA),
    success: Color(0xFF4CC26B),
    warning: Color(0xFFE5A73B),
    error: Color(0xFFFF6B62),
    tone1: Color(0xFFF4F5F6),
    tone2: Color(0xFFB7BAC0),
    tone3: Color(0xFF8F9299),
    tone4: Color(0xFF6E7178),
  );

  /// The live workout while you lift: black in both modes.
  static const work = Palette(
    bg: Color(0xFF050506),
    surface: Color(0xFF141517),
    surfaceAlt: Color(0xFF1D1F22),
    line: Color(0xFF222428),
    track: Color(0xFF2A2C31),
    bar: Color(0xFF45484F),
    ink: Color(0xFFFFFFFF),
    inkSoft: Color(0xFFA0A3AA),
    inverse: Color(0xFF111214),
    sheet: Color(0xFF141517),
    dish: Color(0xFF303238),
    well: Color(0xFF26282D),
    panel: Color(0xFF050506),
    panelRaised: Color(0xFF1D1F22),
    panelTrack: Color(0xFF2A2C31),
    onPanel: Color(0xFFFFFFFF),
    onPanelSoft: Color(0xFFA0A3AA),
    success: Color(0xFF4CC26B),
    warning: Color(0xFFE5A73B),
    error: Color(0xFFFF6B62),
    tone1: Color(0xFFFFFFFF),
    tone2: Color(0xFFB7BAC0),
    tone3: Color(0xFF8F9299),
    tone4: Color(0xFF6E7178),
  );

  /// Rest in dark mode: one clear step lighter than [work], so the change
  /// of phase shows across a room. In light mode rest is [light].
  static const restDark = Palette(
    bg: Color(0xFF2B2D32),
    surface: Color(0xFF33353B),
    surfaceAlt: Color(0xFF3B3E44),
    line: Color(0xFF3E4147),
    track: Color(0xFF474A51),
    bar: Color(0xFF63666E),
    ink: Color(0xFFFFFFFF),
    inkSoft: Color(0xFFB4B7BE),
    inverse: Color(0xFF111214),
    sheet: Color(0xFF33353B),
    dish: Color(0xFF3B3E44),
    well: Color(0xFF33353B),
    panel: Color(0xFF050506),
    panelRaised: Color(0xFF1D1F22),
    panelTrack: Color(0xFF2A2C31),
    onPanel: Color(0xFFFFFFFF),
    onPanelSoft: Color(0xFFA0A3AA),
    success: Color(0xFF6FD98B),
    warning: Color(0xFFF0B858),
    error: Color(0xFFFF9B94),
    tone1: Color(0xFFFFFFFF),
    tone2: Color(0xFFC9CCD2),
    tone3: Color(0xFFA9ACB3),
    tone4: Color(0xFF94979E),
  );

  /// Readable glyph colour on [c]: white or ink, whichever has more contrast.
  Color on(Color c) => contrast(c, const Color(0xFFFFFFFF)) >= 4.5 ? const Color(0xFFFFFFFF) : const Color(0xFF111214);

  @override
  Palette copyWith() => this;

  /// Blends every role, so a change of look or phase fades instead of
  /// jumping.
  @override
  Palette lerp(Palette? other, double t) {
    if (other == null || identical(this, other) || t <= 0) return this;
    if (t >= 1) return other;
    Color m(Color a, Color b) => Color.lerp(a, b, t)!;
    return Palette(
      bg: m(bg, other.bg),
      surface: m(surface, other.surface),
      surfaceAlt: m(surfaceAlt, other.surfaceAlt),
      line: m(line, other.line),
      track: m(track, other.track),
      bar: m(bar, other.bar),
      ink: m(ink, other.ink),
      inkSoft: m(inkSoft, other.inkSoft),
      inverse: m(inverse, other.inverse),
      sheet: m(sheet, other.sheet),
      dish: m(dish, other.dish),
      well: m(well, other.well),
      panel: m(panel, other.panel),
      panelRaised: m(panelRaised, other.panelRaised),
      panelTrack: m(panelTrack, other.panelTrack),
      onPanel: m(onPanel, other.onPanel),
      onPanelSoft: m(onPanelSoft, other.onPanelSoft),
      success: m(success, other.success),
      warning: m(warning, other.warning),
      error: m(error, other.error),
      tone1: m(tone1, other.tone1),
      tone2: m(tone2, other.tone2),
      tone3: m(tone3, other.tone3),
      tone4: m(tone4, other.tone4),
    );
  }
}

/// WCAG contrast ratio between two colours.
double contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  final hi = la > lb ? la : lb, lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

extension PaletteOf on BuildContext {
  Palette get pal => Theme.of(this).extension<Palette>()!;
}

/// Weight plates, in the colours lifters know from competition: red 25,
/// blue 20, yellow 15, green 10 kg (blue 45, yellow 35, green 25 lb), white
/// and steel for the small ones.
///
/// These draw a real object, not a status or a category (handbook 3.8). The
/// plates are always listed as text too, so no one has to know the colours.
abstract final class PlateColors {
  static const red = Color(0xFFDB4A42);
  static const blue = Color(0xFF3F7FE8);
  static const yellow = Color(0xFFE9B93B);
  static const green = Color(0xFF3DA35D);
  static const white = Color(0xFFE6E7EA);
  static const steelPlate = Color(0xFF94969F);
  static const chrome = Color(0xFFB4B6BD);

  static Color of(double weight, String unit) => switch ((unit, weight)) {
    ('kg', 25) => red,
    ('kg', 20) || ('lb', 45) => blue,
    ('kg', 15) || ('lb', 35) => yellow,
    ('kg', 10) || ('lb', 25) => green,
    ('kg', 5) || ('lb', 10) => white,
    ('kg', 1.25) || ('lb', 2.5) => chrome,
    _ => steelPlate,
  };

  /// One plate for each workout of the week, in rack order.
  static const week = [red, blue, yellow, green, red, blue, yellow];

  /// Text on a plate.
  static Color inkOn(Color plate) =>
      plate == red || plate == blue || plate == green ? const Color(0xFFFFFFFF) : const Color(0xFF111214);

  /// The bar, its collars, and a dumbbell's rubber heads.
  static const steel = Color(0xFFC9CBD2);
  static const collar = Color(0xFF85878F);
  static const rubber = Color(0xFF46484F);
  static const rubberEdge = Color(0xFF85878F);

  /// Steel from light to shade, for the round bar.
  static const rod = [Color(0xFF8B8D96), Color(0xFFECEEF1), Color(0xFFB9BBC3), Color(0xFF6F717A)];
  static const rodStops = [0.0, 0.3, 0.55, 1.0];
  static const shine = Color(0xFFDFE1E6);

  /// The plates of a weight stack: lifted, and left behind.
  static const stackOn = Color(0xFF5A5D65);
  static const stackOff = Color(0xFF8F929A);

  static const all = [red, blue, yellow, green, white, steelPlate, chrome, steel, collar, rubberEdge];
}

/// The 3D body's own greys: the clay, the muscles that are lit, and the
/// light on its outline. From the accepted prototype.
abstract final class Clay {
  static const light = (
    clay: Color(0xFFD9DADE),
    lit: Color(0xFF17181B),
    rim: Color.from(alpha: 1, red: 0.05, green: 0.05, blue: 0.055),
    dark: false,
  );
  static const dark = (
    clay: Color(0xFF8B8E96),
    lit: Color(0xFFF4F5F6),
    rim: Color.from(alpha: 1, red: 0.16, green: 0.165, blue: 0.18),
    dark: true,
  );
}
