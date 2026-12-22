import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/chalk.dart';
import '../../core/charts.dart';
import '../../core/clock.dart';
import '../../core/dates.dart';
import '../../core/format.dart';
import '../../core/palette.dart';
import '../../core/tokens.dart';
import '../../core/widgets.dart';
import '../../data/providers.dart';
import '../../data/settings_repository.dart';
import '../../data/workout_repository.dart';
import '../../domain/analytics.dart';
import '../../domain/nutrition.dart';
import '../../health/health_service.dart';
import '../../health/health_sync.dart';
import 'connect.dart';
import 'parts.dart';

/// The metrics with a drill-down page (owner request, 2026-11-09: "if user
/// clicks on a chart it shouldn't direct them to the permission page, it
/// should drill down about their data").
enum TrendMetric {
  steps('Steps', health: HealthFeature.steps, how: 'steps'),
  distance('Distance', health: HealthFeature.distance),
  activeEnergy('Active energy', health: HealthFeature.activeEnergy),
  weight('Body weight', line: true, how: 'weight'),
  workouts('Workouts', sum: true),
  volume('Weight lifted', sum: true),
  eaten('Energy', nutrient: Nutrient.energy, how: 'energy'),
  protein('Protein', nutrient: Nutrient.protein, how: 'protein'),
  carbs('Carbs', nutrient: Nutrient.carbs),
  fat('Fat', nutrient: Nutrient.fat),
  fiber('Fibre', nutrient: Nutrient.fiber),
  sugar('Sugar', nutrient: Nutrient.sugar),
  sodium('Sodium', nutrient: Nutrient.sodium);

  const TrendMetric(this.title, {this.health, this.nutrient, this.line = false, this.sum = false, this.how});
  final String title;

  /// The health type this metric reads, or null for the app's own records.
  final HealthFeature? health;

  /// What it counts in the food log, or null.
  final Nutrient? nutrient;

  /// Drawn as a line (a level), not bars (a daily amount).
  final bool line;

  /// The period's value is a total (workouts, volume), not a daily average.
  final bool sum;

  /// Its page in "How it is worked out".
  final String? how;
}

/// Values per local day (yyyy-MM-dd) for [metric] from [from] to [to].
/// A missing key is a day with no data. Null: the source is not connected.
final metricSeriesProvider = FutureProvider.autoDispose.family<Map<String, double>?, (TrendMetric, DateTime, DateTime)>(
  (ref, key) async {
    final (metric, from, to) = key;
    final settings = ref.watch(currentSettingsProvider);
    final health = metric.health;
    if (health != null) {
      if (!settings.health.contains(health.name)) return null;
      final h = ref.watch(healthSourceProvider);
      try {
        final all = switch (metric) {
          TrendMetric.steps => {for (final e in (await h.dailySteps(from, to)).entries) e.key: e.value.toDouble()},
          TrendMetric.distance => await h.dailyDistance(from, to),
          _ => await h.dailyActiveEnergy(from, to),
        };
        // Only the days that were asked for, whatever the phone returned.
        final lo = dayKey(from), hi = dayKey(to);
        return {
          for (final e in all.entries)
            if (e.key.compareTo(lo) >= 0 && e.key.compareTo(hi) <= 0) e.key: e.value,
        };
      } catch (_) {
        return const {};
      }
    }
    if (metric == TrendMetric.weight) {
      final all = await ref.watch(weightsProvider.future);
      final out = <String, double>{};
      for (final w in all) {
        final day = parseDayKey(w.day);
        if (day.isBefore(from) || day.isAfter(to)) continue;
        // In the user's unit; the last reading of a day wins.
        final kg = w.unit == 'lb' ? w.value * 0.45359237 : w.value;
        out[w.day] = settings.loadUnit == 'lb' ? kg / 0.45359237 : kg;
      }
      return out;
    }
    final s = await ref.watch(progressProvider((from, to)).future);
    switch (metric) {
      case TrendMetric.workouts:
        final out = <String, double>{};
        for (final x in s.sessions) {
          final k = dayKey(s.sessionDay(x.session));
          out[k] = (out[k] ?? 0) + 1;
        }
        return out;
      case TrendMetric.volume:
        final byDay = <String, List<SetRecord>>{};
        for (final r in s.sets) {
          (byDay[dayKey(s.sessionDay(r.session))] ??= []).add(r);
        }
        return {
          for (final e in byDay.entries)
            if (volumeOf(e.value).counted > 0) e.key: volumeOf(e.value).inUnit(settings.loadUnit),
        };
      default:
        final n = metric.nutrient;
        return {
          if (n != null)
            for (final e in s.nutritionByDay.entries) e.key: ?e.value.of(n).value,
        };
    }
  },
);

/// The drill-down page for one metric: the number, how it changed against the
/// period before, a chart to touch, and every day.
class MetricScreen extends ConsumerStatefulWidget {
  const MetricScreen({super.key, required this.metric});
  final TrendMetric metric;

  @override
  ConsumerState<MetricScreen> createState() => _MetricScreenState();
}

class _MetricScreenState extends ConsumerState<MetricScreen> {
  Span _span = Span.month;

  @override
  Widget build(BuildContext context) {
    final m = widget.metric, today = dayOf(ref.watch(clockProvider)());
    final from = addDays(today, -(_span.days - 1));
    final prevTo = addDays(from, -1), prevFrom = addDays(prevTo, -(_span.days - 1));
    final now = ref.watch(metricSeriesProvider((m, from, today)));
    final before = ref.watch(metricSeriesProvider((m, prevFrom, prevTo))).value;
    final settings = ref.watch(currentSettingsProvider);
    final off = m.health != null && !settings.health.contains(m.health!.name);
    return AppPage(
      title: m.title,
      back: true,
      children: [
        PageTitle(m.title),
        if (off)
          _Connect(m)
        else
          AsyncBody(
            value: now,
            builder: (series) => _Body(
              metric: m,
              series: series ?? const {},
              before: before,
              from: from,
              today: today,
              span: _span,
              settings: settings,
              source: _source(m, ref),
              range: SpanTabs(span: _span, onChanged: (v) => setState(() => _span = v)),
            ),
          ),
      ],
    );
  }

  static String _source(TrendMetric m, WidgetRef ref) {
    if (m.health != null) return 'From ${ref.watch(healthSourceProvider).platformName}. A gap is a day with no data.';
    return switch (m) {
      TrendMetric.weight => 'From the weights you log.',
      TrendMetric.workouts || TrendMetric.volume => 'From your finished workouts. Warm-up sets are not counted.',
      _ => 'From meals marked as eaten. Planned meals are not counted.',
    };
  }
}

/// A value of [m] and its unit, apart, so the unit can be smaller.
(String, String) _parts(TrendMetric m, AppSettings s, double v) => switch (m) {
  TrendMetric.steps => (fmtNum(v, maxDecimals: 0), 'steps'),
  TrendMetric.distance => _split(fmtDistance(v, s.distanceUnit)!),
  TrendMetric.activeEnergy => (fmtNum(v, maxDecimals: 0), 'kcal'),
  TrendMetric.weight => (fmtNum(v, maxDecimals: 1), s.loadUnit),
  TrendMetric.workouts => (fmtNum(v, maxDecimals: 1), v == 1 ? 'workout' : 'workouts'),
  TrendMetric.volume => (fmtNum(v, maxDecimals: 0), s.loadUnit),
  _ => (fmtNum(v, maxDecimals: 0), m.nutrient?.unit ?? ''),
};

(String, String) _split(String s) {
  final i = s.lastIndexOf(' ');
  return i < 0 ? (s, '') : (s.substring(0, i), s.substring(i + 1));
}

class _Body extends StatelessWidget {
  const _Body({
    required this.metric,
    required this.series,
    required this.before,
    required this.from,
    required this.today,
    required this.span,
    required this.settings,
    required this.source,
    required this.range,
  });

  final TrendMetric metric;
  final Map<String, double> series;
  final Map<String, double>? before;
  final DateTime from, today;
  final Span span;
  final AppSettings settings;
  final String source;
  final Widget range;

  /// A total for workouts and volume, the newest value for weight, else the
  /// average over the days that have data.
  static double? headline(TrendMetric m, Map<String, double> s) {
    if (s.isEmpty) return null;
    if (m.sum) return s.values.fold<double>(0, (a, b) => a + b);
    if (m.line) return s[(s.keys.toList()..sort()).last];
    return s.values.fold<double>(0, (a, b) => a + b) / s.length;
  }

  @override
  Widget build(BuildContext context) {
    final m = metric, t = Theme.of(context).textTheme;
    String text(double v) {
      final (n, u) = _parts(m, settings, v);
      return u.isEmpty ? n : '$n $u';
    }

    if (series.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: Space.s),
          Text(
            'Nothing in these ${span.days} days. ${_emptyHint(m)}',
            style: t.bodyLarge?.copyWith(color: context.pal.inkSoft),
          ),
          range,
        ],
      );
    }
    final value = headline(m, series)!, prev = before == null ? null : headline(m, before!);
    final (number, unit) = _parts(m, settings, value);
    final best = series.entries.reduce((a, b) => b.value > a.value ? b : a);
    final byDay = {for (final e in series.entries) parseDayKey(e.key): e.value};
    final target = m.nutrient == null
        ? null
        : settings.targets.where((x) => x.nutrient == m.nutrient).firstOrNull?.amount;
    // Newest first, with the days that have nothing, so a gap is seen.
    final words = dayWords(today);
    final days = [
      for (var d = today; !d.isBefore(from); d = addDays(d, -1))
        if (!m.line || byDay[d] != null) d,
    ];
    const most = 60;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ReadChart(
          kind: m.line ? ChartKind.line : ChartKind.bars,
          trend: m.line && series.length > 6,
          points: m.line
              ? [for (final d in days.reversed) ChartPoint(d, byDay[d])]
              : seriesOf(byDay, from, today, weekly: span.weekly, sum: m.sum),
          format: (v) => _parts(m, settings, v).$1,
          day: span.weekly && !m.line ? weekWords(today) : words,
          value: number,
          unit: unit,
          caption: m.sum
              ? 'All together in ${span.days} days'
              : m.line
              ? 'Latest, ${words(days.first)}'
              : 'Average day, ${series.length} of ${span.days} with data${target == null ? '' : '. Target ${text(target)}'}',
          target: target,
          action: m.how == null ? null : HowMark(m.how!),
        ),
        range,
        const SizedBox(height: Space.l),
        LineRow(title: 'Against the ${span.days} days before', value: _change(value, prev, text)),
        if (m.line) ...[
          LineRow(title: 'Lowest', value: text(series.values.reduce(math.min))),
          LineRow(title: 'Highest', value: text(best.value), last: true),
        ] else ...[
          if (m.sum) LineRow(title: 'In a week', value: text(value / span.days * 7)),
          LineRow(title: 'Best day, ${fmtDayMonth(parseDayKey(best.key))}', value: text(best.value), last: true),
        ],
        const SectionTitle('Every day'),
        for (final (i, d) in days.take(most).indexed)
          LineRow(
            title: words(d),
            value: switch (byDay[d]) {
              final v? => text(v),
              null => m.sum ? '–' : 'Not logged',
            },
            last: i == math.min(days.length, most) - 1,
          ),
        const SizedBox(height: 28),
        Text(
          '$source${days.length > most ? ' The list shows the newest $most days.' : ''}',
          style: t.bodySmall,
        ),
      ],
    );
  }

  String _change(double now, double? before, String Function(double) text) {
    if (before == null) return 'No data';
    final diff = now - before, pct = before == 0 ? null : diff / before * 100;
    final flat = metric.line ? diff.abs() < 0.05 : (pct != null && pct.abs() < 1);
    if (flat) return 'The same';
    if (metric.line) return '${diff > 0 ? '+' : '−'}${text(diff.abs())}';
    return pct == null ? 'No data' : '${diff > 0 ? '+' : '−'}${pct.abs().round()}%';
  }

  static String _emptyHint(TrendMetric m) => switch (m) {
    TrendMetric.weight => 'Log your weight two or three times a week to see a trend.',
    TrendMetric.workouts || TrendMetric.volume => 'Finish a workout and it shows here.',
    _ when m.nutrient != null => 'Mark meals as eaten and they show here.',
    _ => 'Carry your phone, or wear a watch that syncs to it.',
  };
}

/// A health metric whose type is off: connect it here, without leaving the
/// page. One system sheet for this one type.
class _Connect extends ConsumerWidget {
  const _Connect(this.metric);
  final TrendMetric metric;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final f = metric.health!, name = ref.watch(healthSourceProvider).platformName;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: Space.s),
        Text(f.purpose, style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: context.pal.inkSoft)),
        const SizedBox(height: Space.xl),
        FilledButton(
          onPressed: () async {
            final on = await connectHealth(context, ref, [f]);
            if (on.isNotEmpty) unawaited(ref.read(healthSyncProvider).run());
          },
          child: Text('Connect $name'),
        ),
      ],
    );
  }
}
