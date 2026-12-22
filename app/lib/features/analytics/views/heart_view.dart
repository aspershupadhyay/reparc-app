import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/chalk.dart';
import '../../../core/charts.dart';
import '../../../core/dates.dart';
import '../../../core/format.dart';
import '../../../core/tokens.dart';
import '../../../data/providers.dart';
import '../../../domain/heart.dart';
import '../../../domain/stats.dart';
import '../../../health/health_service.dart';
import '../connect.dart';
import '../insight_data.dart';
import '../parts.dart';

/// Heart: weekly activity, zones, and the heart at rest.
class HeartView extends ConsumerWidget {
  const HeartView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = ref.watch(todayProvider);
    final age = ref.watch(currentSettingsProvider.select((s) => s.profile.ageYears));
    final shared = ref.watch(currentSettingsProvider.select((s) => s.health));
    final heart = ref.watch(heartProvider(84)).value;
    final rest = ref.watch(recoveryProvider(recoveryDays)).value ?? const Recovery();
    final t = Theme.of(context).textTheme;
    if (heart == null) return const SizedBox(height: 240, child: Center(child: CircularProgressIndicator()));

    final goal = weeklyMinutesGoal(age), week = heart.minutesIn(addDays(today, -6), today);
    final weeks = [
      for (var i = 11; i >= 0; i--)
        (day: addDays(today, -7 * i), m: heart.minutesIn(addDays(today, -7 * i - 6), addDays(today, -7 * i))),
    ];
    final left = goal - week.equivalent;
    final zoneTotal = heart.zones.values.fold(Duration.zero, (a, b) => a + b);
    final fit = fitnessEstimate(max: heart.max, resting: weekAverage(rest.resting, today)?.mean);
    final missing = [
      for (final f in [HealthFeature.heartRate, HealthFeature.restingHeart, HealthFeature.heartVariability])
        if (!shared.contains(f.name)) f,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Headline(
          left <= 0
              ? 'You reached this week’s active minutes'
              : week.equivalent == 0
              ? 'No active minutes in the last 7 days'
              : '${left.ceil()} active minutes to go',
          sub: 'Adults who move at least ${weeklyMinutesLow.round()} minutes a week live longer on average.',
        ),
        ReadChart(
          kind: ChartKind.bars,
          points: [
            for (final w in weeks)
              ChartPoint(
                w.day,
                w.m.equivalent,
                note: '${w.m.moderate.round()} moderate, ${w.m.vigorous.round()} hard',
              ),
          ],
          format: (v) => fmtNum(v, maxDecimals: 0),
          day: weekWords(today),
          value: fmtNum(week.equivalent, maxDecimals: 0),
          unit: 'min',
          caption: 'Last 7 days. Aim for ${goal.round()}; a hard minute counts as two',
          target: goal,
          action: const HowMark('minutes'),
        ),
        if (heart.max case final max? when zoneTotal > Duration.zero) ...[
          SectionTitle(
            'Heart rate zones',
            sub: 'Last 12 weeks, ${heart.measured} of ${heart.works.length} workouts measured',
            action: const HowMark('zones'),
            bottom: Space.s,
          ),
          for (final z in HeartZone.values.reversed)
            MeterRow(
              label: z.label,
              sub: '${z.range(max.bpm).$1}–${z.range(max.bpm).$2} bpm',
              value:
                  (heart.zones[z] ?? Duration.zero).inSeconds /
                  maxOf([for (final d in heart.zones.values) d.inSeconds.toDouble()], 1),
              text: _minutes(heart.zones[z] ?? Duration.zero),
              labelWidth: 96,
              textWidth: 62,
            ),
          Padding(
            padding: const EdgeInsets.only(top: Space.xs),
            child: Text(
              max.measured
                  ? 'Zones use your highest measured rate, ${max.bpm.round()} bpm.'
                  : 'Zones use ${max.bpm.round()} bpm, the average highest rate for your age. Yours can differ by 10.',
              style: t.bodySmall,
            ),
          ),
        ],
        if (rest.resting.isNotEmpty)
          _Level(
            title: 'Resting heart rate',
            byDay: rest.resting,
            today: today,
            unit: 'bpm',
            minHalf: 1,
            how: 'resting',
          ),
        if (rest.variability.isNotEmpty)
          _Level(
            title: 'Heart rate variability',
            byDay: rest.variability,
            today: today,
            unit: 'ms',
            minHalf: 1,
            how: 'hrv',
          ),
        if (fit != null) ...[
          const SectionTitle('Cardio fitness', action: HowMark('fitness'), bottom: 10),
          BigNumber(
            value: '${fit.low.round()}–${fit.high.round()}',
            unit: 'ml/kg/min',
            caption: 'An estimate of VO2 max from your heart rates. A lab test is exact; this is not.',
          ),
        ],
        if (heart.perBeat.length >= 2) _PerBeat(heart, today: today),
        if (missing.isNotEmpty)
          ConnectBlock(
            features: missing,
            title: missing.length == 3 ? 'Connect your heart data' : 'More from your watch',
            body: missing.length == 3
                ? 'Zones, resting heart rate, and variability come from a watch, ring, or chest strap.'
                : null,
          ),
        if (heart.works.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: Space.l),
            child: OutlinedButton(
              onPressed: () => context.go('/workout'),
              child: const Text('Start a run, walk, or ride'),
            ),
          ),
      ],
    );
  }

  static String _minutes(Duration d) => d.inMinutes >= 600 ? '${(d.inMinutes / 60).round()} h' : '${d.inMinutes} min';
}

/// A level at rest over the last 60 days, against the person's own normal.
class _Level extends StatelessWidget {
  const _Level({
    required this.title,
    required this.byDay,
    required this.today,
    required this.unit,
    required this.minHalf,
    required this.how,
  });
  final String title, unit, how;
  final Map<DateTime, double> byDay;
  final DateTime today;
  final double minHalf;

  @override
  Widget build(BuildContext context) {
    final b = baselineOf(byDay, today: today, minHalf: minHalf), w = weekAverage(byDay, today);
    final from = addDays(today, -59);
    String n(double v) => v.round().toString();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(title, action: HowMark(how)),
        ReadChart(
          kind: ChartKind.line,
          trend: true,
          points: [
            for (final p in seriesOf(byDay, from, today))
              if (p.value != null) p,
          ],
          format: n,
          day: dayWords(today),
          value: w == null ? null : n(w.mean),
          unit: unit,
          caption: w == null
              ? 'Fewer than $weekMinReadings readings this week'
              : b == null
              ? 'Average of this week. Your normal shows after $baselineMinDays days'
              : 'Average of this week. Your normal is ${n(b.low)} to ${n(b.high)}',
          band: b == null ? null : (low: b.low, high: b.high),
          bandLabel: 'Your normal',
        ),
      ],
    );
  }
}

class _PerBeat extends StatelessWidget {
  const _PerBeat(this.h, {required this.today});
  final HeartSummary h;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    // One kind at a time: a ride covers more ground for each beat than a run.
    final count = <Object, int>{};
    for (final (w, _) in h.perBeat) {
      count[w.kind!] = (count[w.kind!] ?? 0) + 1;
    }
    final kind = count.entries.reduce((a, b) => b.value > a.value ? b : a).key;
    final pts = [
      for (final (w, v) in h.perBeat)
        if (w.kind == kind) ChartPoint(w.day, v, note: w.name),
    ];
    if (pts.length < 2) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle(
          'Metres for each heartbeat',
          sub: 'More at the same effort means the work costs less.',
          action: HowMark('efficiency'),
        ),
        ReadChart(
          kind: ChartKind.line,
          points: pts,
          format: (v) => fmtNum(v, maxDecimals: 2),
          day: dayWords(today),
          value: fmtNum(pts.last.value, maxDecimals: 2),
          unit: 'm',
          caption: 'Latest, ${fmtDayMonth(pts.last.day)}',
        ),
      ],
    );
  }
}
