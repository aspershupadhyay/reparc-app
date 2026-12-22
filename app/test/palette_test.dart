import 'package:flutter_test/flutter_test.dart';
import 'package:reparc/core/palette.dart';

/// Calculated contrast for the main colour pairs of the Chalk palette. A
/// rendered review on devices is still required (handbook 3.8).
void main() {
  final looks = [
    ('light', Palette.light),
    ('dark', Palette.dark),
    ('work', Palette.work),
    ('rest', Palette.restDark),
  ];

  test('plates and the bar meet 3:1 on both dark panels, and none is the error red', () {
    for (final (_, p) in looks) {
      for (final c in PlateColors.all) {
        expect(contrast(c, p.panel), greaterThanOrEqualTo(3), reason: '$c on ${p.panel}');
        expect(c, isNot(p.error));
      }
    }
  });

  for (final (name, p) in looks) {
    test('$name text pairs meet 4.5:1', () {
      for (final bg in [p.bg, p.surface, p.surfaceAlt, p.sheet]) {
        expect(contrast(p.ink, bg), greaterThanOrEqualTo(4.5), reason: 'ink on $bg');
        expect(contrast(p.inkSoft, bg), greaterThanOrEqualTo(4.5), reason: 'soft ink on $bg');
      }
      expect(contrast(p.inverse, p.ink), greaterThanOrEqualTo(4.5));
      expect(contrast(p.onAction, p.action), greaterThanOrEqualTo(4.5));
      expect(contrast(p.onEnergy, p.energy), greaterThanOrEqualTo(4.5));
      expect(contrast(p.onPanel, p.panel), greaterThanOrEqualTo(4.5));
      expect(contrast(p.onPanelSoft, p.panel), greaterThanOrEqualTo(4.5));
      expect(contrast(p.ink, p.toneSoft), greaterThanOrEqualTo(4.5));
    });

    test('$name data tones meet 3:1 on the page and on a group', () {
      for (final c in [p.tone1, p.tone2, p.tone3, p.tone4]) {
        expect(contrast(c, p.bg), greaterThanOrEqualTo(3), reason: '$c on bg');
        expect(contrast(c, p.surface), greaterThanOrEqualTo(3), reason: '$c on surface');
      }
    });

    test('$name status words meet 4.5:1 on the page', () {
      for (final c in [p.success, p.warning, p.error]) {
        expect(contrast(c, p.bg), greaterThanOrEqualTo(4.5), reason: '$c on bg');
      }
    });

    // HIG Color: one colour, one meaning. Red means error and Delete, so no
    // data colour may be the error colour (platform design audit, 2026-11-09).
    test('$name data tones are greys, and never the error colour', () {
      for (final c in [p.tone1, p.tone2, p.tone3, p.tone4]) {
        expect(c, isNot(p.error));
        final parts = [c.r, c.g, c.b]..sort();
        expect(parts.last - parts.first, lessThan(0.06), reason: '$c has a hue');
      }
    });

    test('$name text on any tone is readable', () {
      for (final c in [p.tone1, p.tone2, p.tone3, p.tone4]) {
        expect(contrast(p.on(c), c), greaterThanOrEqualTo(4.5));
      }
    });
  }
}
