import 'package:flutter/material.dart';

import 'svg.dart';

/// The icons the app draws itself, from the Chalk prototype: one line
/// weight, round ends, on a 24 px grid. Other icons come from Lucide, which
/// is drawn the same way.
enum AppGlyph {
  home(['M4 11.2 12 4.5l8 6.7V19a1.5 1.5 0 0 1-1.5 1.5H15v-6H9v6H5.5A1.5 1.5 0 0 1 4 19Z']),
  workout(['M2.5 12h19M6.5 6.5v11M17.5 6.5v11M9.8 9v6M14.2 9v6']),
  meal(['M6 3v5.5a2.7 2.7 0 0 0 5.4 0V3M8.7 11.2V21M17.5 21V3c-2.7 1.2-3.7 4.3-3.7 9.2h3.7']),
  analytics(['M5 20v-6M12 20V5M19 20v-9.5']),
  me(['M16 8a4 4 0 1 1-8 0a4 4 0 1 1 8 0Z', 'M4.5 20.5c.4-3.9 3.3-6.3 7.5-6.3s7.1 2.4 7.5 6.3']),
  back(['m15 5-7 7 7 7']),
  down(['m6 9 6 6 6-6']),
  next(['m9 5 7 7-7 7']),
  check(['m5 12.6 4.6 4.6L19.3 7.4']),
  plus(['M12 5v14M5 12h14']),
  close(['m6 6 12 12M18 6 6 18']),
  pause(['M9 5v14M15 5v14']),
  play(['m7.5 4.5 12 7.5-12 7.5Z']),
  search(['M17.5 11a6.5 6.5 0 1 1-13 0a6.5 6.5 0 1 1 13 0Z', 'm16 16 4.5 4.5']),
  turn(['M4 12c0-2.2 3.6-4 8-4s8 1.8 8 4-3.6 4-8 4', 'm14.5 13.2-2.7 2.8 2.7 2.8']),
  swap(['M4 8h15l-3.5-3.5M20 16H5l3.5 3.5']),
  shuffle([
    'M3 7h3.5c5 0 6 10 11 10H21M3 17h3.5c1.7 0 2.9-1.2 3.9-2.7M13.5 9.7c1-1.5 2.2-2.7 4-2.7H21'
        'M18.5 4.5 21 7l-2.5 2.5M18.5 14.5 21 17l-2.5 2.5',
  ]);

  const AppGlyph(this.paths);
  final List<String> paths;
}

/// Draws an [AppGlyph] in the icon theme's colour. [part] draws only the
/// first part of the line, for a tick that draws itself.
class AppIcon extends StatelessWidget {
  const AppIcon(this.glyph, {super.key, this.size, this.color, this.stroke = 1.9, this.part = 1, this.label});
  final AppGlyph glyph;
  final double? size;
  final Color? color;
  final double stroke;
  final double part;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final theme = IconTheme.of(context);
    final s = size ?? theme.size ?? 24;
    final icon = CustomPaint(
      size: Size.square(s),
      painter: _GlyphPainter(glyph, color ?? theme.color ?? Colors.black, stroke, part),
    );
    return label == null ? ExcludeSemantics(child: icon) : Semantics(label: label, image: true, child: icon);
  }
}

class _GlyphPainter extends CustomPainter {
  _GlyphPainter(this.glyph, this.color, this.stroke, this.part);
  final AppGlyph glyph;
  final Color color;
  final double stroke, part;

  @override
  void paint(Canvas canvas, Size size) {
    if (part <= 0) return;
    canvas.scale(size.width / 24);
    final ink = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (final d in glyph.paths) {
      final path = svgPath(d);
      if (part >= 1) {
        canvas.drawPath(path, ink);
      } else {
        for (final m in path.computeMetrics()) {
          canvas.drawPath(m.extractPath(0, m.length * part), ink);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_GlyphPainter o) => o.glyph != glyph || o.color != color || o.stroke != stroke || o.part != part;
}
