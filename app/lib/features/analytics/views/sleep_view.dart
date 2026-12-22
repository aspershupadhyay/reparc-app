import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/charts.dart';
import '../../../core/chalk.dart';
import '../../../core/dates.dart';
import '../../../core/format.dart';
import '../../../core/tokens.dart';
import '../../../data/providers.dart';
import '../../../domain/readiness.dart' show fmtHours;
import '../../../domain/sleep.dart';
import '../../../domain/stats.dart';
import '../../../health/health_service.dart';
import '../connect.dart';
import '../insight_data.dart';
import '../parts.dart';

/// Sleep: long enough, and at the same time each night.
class SleepView extends ConsumerWidget {
  const SleepView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final span = ref.watch(analyticsSpanProvider);
    final on = ref.watch(currentSettingsProvider.select((s) => s.health.contains(HealthFeature.sleep.name)));
    final age = ref.watch(currentSettingsProvider.select((s) => s.profile.ageYears));
    final today = ref.watch(todayProvider);
    if (!on) {
      return const ConnectBlock(
        first: true,
        features: [HealthFeature.sleep],
        title: 'See your nights',
        body: 'Sleep comes from a watch, ring, or sleep app that saves to your phone.',
      );
    }
    // 7 and 30 days share one read; 90 days asks for more.
    final data = ref.watch(recoveryProvider(span.days > recoveryDays ? span.days : recoveryDays));
    final r = data.value;
    if (r == null) return const SizedBox(height: 240, child: Center(child: CircularProgressIndicator()));
    final nights = r.nights, from = addDays(today, -(span.days - 1));
    if (nights.isEmpty) {
      return NothingYet(
        title: 'No sleep recorded yet',
        body: r.failed
            ? '${ref.watch(healthSourceProvider).platformName} did not answer. Try again in a moment.'
            : 'Wear your watch at night, and check that its app saves sleep to ${ref.watch(healthSourceProvider).platformName}.',
      );
    }
    final range = sleepRange(age), low = range.low.round(), high = range.high.round();
    final shown = [
      for (final n in nights)
        if (!n.day.isBefore(from)) n,
    ];
    final avg = sleepAverage(nights, today: today, age: age, days: span.days);
    final reg = sleepRegularity(nights, today: today), usual = usualTimes(shown);
    final byDay = {for (final n in shown) n.day: n};
    final stages = [
      for (final n in shown)
        if (n.hasStages) n,
    ];
    final enough = shown.where((n) => n.hours >= range.low).length;
    final title = avg == null ? 'Not enough nights yet' : '$enough of ${shown.length} nights reached $low hours';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Headline(title, sub: avg == null ? 'It needs $weekMinReadings nights.' : null),
        ReadChart(
          kind: ChartKind.bars,
          points: seriesOf(hoursByDay(shown), from, today, weekly: span.weekly),
          format: (v) => fmtHours(v),
          day: span.weekly ? weekWords(today) : dayWords(today),
          value: avg == null ? null : fmtHours(avg.hours),
          caption: avg == null ? '' : 'Average of ${avg.nights} nights',
          band: (low: range.low, high: range.high),
          bandLabel:
              '$low to $high hours, advised for ${age == null
                  ? 'adults'
                  : age < 18
                  ? 'teenagers'
                  : 'your age'}',
          action: const HowMark('sleep'),
        ),
        const RangeTabs(),
        const SectionTitle('Bedtime and waking', action: HowMark('regularity')),
        ReadChart(
          kind: ChartKind.spans,
          points: _nights(context, byDay, from, today, weekly: span.weekly),
          format: (v) => clockOf(context, v),
          day: span.weekly ? weekWords(today) : dayWords(today),
          value: usual == null ? null : clockOf(context, (usual.wakeMinute - 720) % 1440),
          caption: usual == null
              ? 'It needs three nights'
              : 'Usual wake-up time. You usually fall asleep at ${clockOf(context, (usual.bedMinute - 720) % 1440)}',
        ),
        const SizedBox(height: Space.xl),
        if (reg == null)
          Text(
            'Regularity shows after about a week of nights in a row.',
            style: Theme.of(context).textTheme.bodySmall,
          )
        else ...[
          BigNumber(
            value: fmtNum(reg.value, maxDecimals: 0),
            unit: 'of 100',
            caption: 'Regularity: how alike your last 14 days of sleep are',
          ),
          const SizedBox(height: Space.m),
          FillBar(value: reg.value / 100),
        ],
        if (stages.isNotEmpty) ...[
          SectionTitle(
            'Stages',
            sub: 'Average of ${stages.length} nights. Watches often get stages wrong.',
            bottom: Space.s,
          ),
          for (final st in [SleepStage.deep, SleepStage.rem, SleepStage.light, SleepStage.awake])
            () {
              final m = meanOf([for (final n in stages) n.stageMin(st).toDouble()]);
              final all = meanOf([for (final n in stages) n.inBedMin.toDouble()]);
              return MeterRow(
                label: st.label,
                value: all <= 0 ? 0 : m / all,
                text: fmtHours(m / 60),
                labelWidth: 64,
                textWidth: 78,
              );
            }(),
        ],
      ],
    );
  }

  /// From asleep to awake, one bar a night, or the average night of a week.
  static List<ChartPoint> _nights(
    BuildContext context,
    Map<DateTime, SleepNight> byDay,
    DateTime from,
    DateTime to, {
    required bool weekly,
  }) {
    final asleep = {for (final n in byDay.values) n.day: _afterNoon(n.day, n.start)};
    final awake = {for (final n in byDay.values) n.day: _afterNoon(n.day, n.end)};
    final a = seriesOf(asleep, from, to, weekly: weekly), b = seriesOf(awake, from, to, weekly: weekly);
    return [
      for (var i = 0; i < b.length; i++)
        ChartPoint(
          b[i].day,
          b[i].value,
          from: a[i].value,
          note: a[i].value == null ? null : 'asleep ${clockOf(context, a[i].value!)}',
        ),
    ];
  }

  /// Minutes after noon of the evening before [day], so a night is one bar.
  static double _afterNoon(DateTime day, DateTime t) {
    final prev = addDays(day, -1);
    return t.difference(DateTime(prev.year, prev.month, prev.day, 12)).inMinutes.toDouble();
  }
}
