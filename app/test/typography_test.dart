import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reparc/core/palette.dart';
import 'package:reparc/core/theme.dart';

/// The type of the accepted Chalk prototype
/// (handbook/reviews/2026-12-22-chalk-prototype/app.css): one typeface on
/// every phone, and its sizes, line heights, weights, and letter spacing.
void main() {
  double axis(TextStyle s, String tag) => s.fontVariations!.firstWhere((v) => v.axis == tag).value;

  test('each size matches the prototype', () {
    final t = buildTheme(Palette.light).textTheme;
    // Name, size, line height, letter spacing in px, weight.
    final spec = {
      'number': (t.displayLarge!, 44.0, 1.05, -0.04 * 44, FontWeight.w700),
      'title': (t.displaySmall!, 34.0, 1.1, -0.032 * 34, FontWeight.w700),
      'small number': (t.headlineSmall!, 28.0, 1.12, -0.03 * 28, FontWeight.w700),
      'section': (t.titleLarge!, 22.0, 1.2, -0.022 * 22, FontWeight.w700),
      'choice': (t.headlineMedium!, 21.0, 1.2, -0.02 * 21, FontWeight.w600),
    };
    for (final MapEntry(key: name, value: (s, size, height, tracking, weight)) in spec.entries) {
      expect(s.fontFamily, 'Inter', reason: name);
      expect(s.fontSize, size, reason: name);
      expect(s.height, closeTo(height, 0.001), reason: name);
      expect(s.letterSpacing, closeTo(tracking, 0.01), reason: name);
      expect(s.fontWeight, weight, reason: name);
    }
    expect(t.bodyLarge!.fontSize, 16);
    expect(t.bodySmall!.fontSize, 14);
    // Text without its own spacing inherits the body's, as in CSS.
    for (final s in [t.bodyLarge!, t.bodyMedium!, t.bodySmall!]) {
      expect(s.letterSpacing, closeTo(-0.011 * 16, 0.001));
    }
  });

  test('the optical size follows the text size, from 14 to 32', () {
    expect(axis(appText(12, FontWeight.w400), 'opsz'), 14);
    expect(axis(appText(22, FontWeight.w700), 'opsz'), 22);
    expect(axis(appText(44, FontWeight.w700), 'opsz'), 32);
    expect(axis(appText(16, FontWeight.w400).sized(38), 'opsz'), 32);
  });

  test('the weight axis follows the weight', () {
    expect(axis(appText(16, FontWeight.w600), 'wght'), 600);
    expect(axis(appText(16, FontWeight.w400).weight(FontWeight.w700), 'wght'), 700);
    // A size change keeps the weight.
    expect(axis(appText(16, FontWeight.w600).sized(20), 'wght'), 600);
  });
}
