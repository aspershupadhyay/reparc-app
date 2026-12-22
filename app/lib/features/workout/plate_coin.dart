import 'package:flutter/material.dart';

import '../../core/chalk.dart';
import '../../core/palette.dart';
import '../../core/steel.dart';
import '../../core/theme.dart';
import '../../domain/plates.dart';

/// A plate from the front. An outline when it is not in the person's gym.
class PlateCoin extends StatelessWidget {
  const PlateCoin(this.weight, {super.key, required this.unit, this.on = true});
  final double weight;
  final String unit;
  final bool on;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: AspectRatio(
      aspectRatio: 1,
      child: CustomPaint(
        painter: _CoinPainter(weight, unit, on, context.pal, Theme.of(context).textTheme.labelMedium!),
      ),
    ),
  );
}

class _CoinPainter extends CustomPainter {
  _CoinPainter(this.weight, this.unit, this.on, this.pal, this.style);
  final double weight;
  final String unit;
  final bool on;
  final Palette pal;
  final TextStyle style;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 88);
    const c = Offset(44, 44);
    final r = 20 + 22 * plateDiameter(weight, unit), color = PlateColors.of(weight, unit);
    if (on) {
      final box = Rect.fromCircle(center: c, radius: r);
      canvas
        ..drawCircle(c, r, Paint()..color = color)
        ..drawCircle(c, r, Steel.face(box))
        ..drawCircle(
          c,
          r * 0.84,
          Paint()
            ..color = const Color.fromRGBO(0, 0, 0, 0.2)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5,
        )
        ..drawCircle(c, 6.5, Paint()..color = pal.bg);
    } else {
      drawDashed(
        canvas,
        Path()..addOval(Rect.fromCircle(center: c, radius: r)),
        Paint()
          ..color = pal.inkSoft.withValues(alpha: 0.62)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    }
    final text = plateText(weight);
    final t = TextPainter(
      text: TextSpan(
        text: text,
        style: style
            .sized(text.length > 3 ? 10 : 12)
            .weight(FontWeight.w700)
            .copyWith(color: on ? PlateColors.inkOn(color) : pal.inkSoft),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    t.paint(
      canvas,
      Offset(44 - t.width / 2, 44 - r * 0.42 - t.computeDistanceToActualBaseline(TextBaseline.alphabetic)),
    );
    t.dispose();
  }

  @override
  bool shouldRepaint(_CoinPainter o) =>
      o.weight != weight || o.unit != unit || o.on != on || o.pal != pal || o.style != style;
}

/// The rack: every plate a gym can have, four in a row. Tap one to take it
/// off or put it back.
class PlateRack extends StatelessWidget {
  const PlateRack({super.key, required this.unit, required this.have, required this.onToggle});
  final String unit;
  final Set<double> have;
  final ValueChanged<double> onToggle;

  @override
  Widget build(BuildContext context) {
    final all = plateSets[unit]!;
    return LayoutBuilder(
      builder: (context, box) {
        // The rack is 6 wider than the page's margins on each side.
        final w = (box.maxWidth + 12 - 3 * 4) / 4, rows = (all.length / 4).ceil();
        return SizedBox(
          height: rows * w + (rows - 1) * 4,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              for (final (i, p) in all.indexed)
                Positioned(
                  left: -6 + (i % 4) * (w + 4),
                  top: (i ~/ 4) * (w + 4),
                  width: w,
                  height: w,
                  child: Pressable(
                    onTap: () => onToggle(p),
                    label: '${plateText(p)} $unit plates',
                    toggled: have.contains(p),
                    excludeChild: true,
                    scale: 0.88,
                    child: PlateCoin(p, unit: unit, on: have.contains(p)),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
