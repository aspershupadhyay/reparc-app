import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/chalk.dart';
import '../../core/charts.dart';
import '../../core/dates.dart';
import '../../core/format.dart';
import '../../core/motion.dart';
import '../../core/palette.dart';
import '../../core/theme.dart';
import '../../core/tokens.dart';
import '../../data/database.dart';
import '../../data/meal_repository.dart';
import '../../data/providers.dart';
import '../../data/settings_repository.dart';
import '../../domain/nutrition.dart';

/// Seven days with a ring each, ending today. Swipe for other weeks. A ring
/// fills with the share of the day's target that was eaten.
class DayStrip extends StatefulWidget {
  const DayStrip({super.key, required this.day, required this.today, required this.onDay});
  final DateTime day, today;
  final ValueChanged<DateTime> onDay;

  /// Weeks from the one that ends [today] to the one with [day].
  static int weekOf(DateTime day, DateTime today) =>
      (DateTime.utc(day.year, day.month, day.day).difference(DateTime.utc(today.year, today.month, today.day)).inDays /
              7)
          .ceil();

  @override
  State<DayStrip> createState() => _DayStripState();
}

const _most = 1.15;

/// The page of this week. Weeks before it go back to the year 2000.
const _base = 1600;

class _DayStripState extends State<DayStrip> {
  late final _pages = PageController(initialPage: _base + _week);
  int get _week => DayStrip.weekOf(widget.day, widget.today);

  @override
  void didUpdateWidget(DayStrip old) {
    super.didUpdateWidget(old);
    if (old.day == widget.day && old.today == widget.today) return;
    final to = _base + _week, at = _pages.hasClients ? _pages.page?.round() : null;
    if (at == null || at == to) return;
    if (reduceMotion(context) || (at - to).abs() > 1) {
      _pages.jumpToPage(to);
    } else {
      _pages.animateToPage(to, duration: Motion.page, curve: Motion.glide);
    }
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final label = Theme.of(context).textTheme.bodySmall!.sized(13);
    // Seven days share one line, so their words grow only a little.
    final words = math.min(MediaQuery.textScalerOf(context).scale(13), 13 * _most) * (label.height ?? 1.45);
    return Bleed(
      by: 4,
      child: SizedBox(
        height: math.max(62, 34 + 5 + words + 1),
        child: PageView.builder(
          controller: _pages,
          itemCount: _base + 105,
          itemBuilder: (_, i) => _Week(
            end: addDays(widget.today, (i - _base) * 7),
            day: widget.day,
            today: widget.today,
            onDay: widget.onDay,
          ),
        ),
      ),
    );
  }
}

class _Week extends ConsumerWidget {
  const _Week({required this.end, required this.day, required this.today, required this.onDay});
  final DateTime end, day, today;
  final ValueChanged<DateTime> onDay;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(currentSettingsProvider);
    final entries = ref.watch(mealRangeProvider((dayKey(addDays(end, -6)), dayKey(end)))).value ?? const <MealEntry>[];
    final by = <String, List<NutritionInput>>{};
    for (final e in entries) {
      (by[e.day] ??= []).add(e.input);
    }
    double share(DateTime d) => dayShare(totalsOf(by[dayKey(d)] ?? const []), settings);
    return LayoutBuilder(
      builder: (context, box) {
        final w = math.min(46.0, box.maxWidth / 7);
        return Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 6; i >= 0; i--)
              SizedBox(
                width: w,
                child: _Day(
                  day: addDays(end, -i),
                  on: addDays(end, -i) == day,
                  isToday: addDays(end, -i) == today,
                  share: share(addDays(end, -i)),
                  onTap: onDay,
                ),
              ),
          ],
        );
      },
    );
  }
}

/// How much of the day's target was eaten: energy, or protein when energy is
/// hidden or has no target. 0 without a target.
double dayShare(NutritionTotals eaten, AppSettings settings) {
  final by = {for (final t in settings.targets) t.nutrient: t.amount};
  final lead = settings.showEnergy && by[Nutrient.energy] != null ? Nutrient.energy : Nutrient.protein;
  final target = by[lead];
  return target == null || target <= 0 ? 0 : (eaten.of(lead).value ?? 0) / target;
}

class _Day extends StatelessWidget {
  const _Day({required this.day, required this.on, required this.isToday, required this.share, required this.onTap});
  final DateTime day;
  final bool on, isToday;
  final double share;
  final ValueChanged<DateTime> onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme, p = context.pal;
    final small = t.bodySmall!.sized(13);
    return Pressable(
      onTap: () => onTap(day),
      selected: on,
      label: [
        isToday ? 'Today' : fmtDate(day),
        if (share > 0) '${(share * 100).round()} percent of the target',
      ].join(', '),
      child: Column(
        children: [
          SizedBox.square(
            dimension: 34,
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: share.clamp(0.0, 1.0)),
              duration: motionOf(context, Motion.fill),
              curve: Motion.glide,
              builder: (context, v, child) => CustomPaint(painter: _Ring(v, on, p), child: child),
              child: Center(
                child: Text(
                  '${day.day}',
                  textScaler: TextScaler.noScaling,
                  style: small.weight(FontWeight.w600).tabular.copyWith(color: on ? p.inverse : p.inkSoft),
                ),
              ),
            ),
          ),
          const SizedBox(height: 5),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              isToday ? 'Today' : weekdayName(day),
              maxLines: 1,
              textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: _most),
              style: on ? small.weight(FontWeight.w600).copyWith(color: p.ink) : small,
            ),
          ),
        ],
      ),
    );
  }
}

/// "Wed".
String weekdayName(DateTime d) => fmtDayShort(d).split(' ').first;

class _Ring extends CustomPainter {
  _Ring(this.share, this.on, this.pal);
  final double share;
  final bool on;
  final Palette pal;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 34);
    const c = Offset(17, 17);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..color = pal.track;
    if (on) canvas.drawCircle(c, 12, Paint()..color = pal.ink);
    canvas.drawCircle(c, 15.4, line);
    if (share > 0.02) {
      canvas.drawArc(
        Rect.fromCircle(center: c, radius: 15.4),
        -math.pi / 2,
        2 * math.pi * share,
        false,
        line
          ..color = pal.ink
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(_Ring o) => o.share != share || o.on != on || o.pal != pal;
}
