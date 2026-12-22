import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/chalk.dart';
import '../../../core/charts.dart';
import '../../../core/dates.dart';
import '../../../core/format.dart';
import '../../../core/tokens.dart';
import '../../../data/providers.dart';
import '../../../domain/body_trend.dart';
import '../../../health/health_service.dart';
import '../../me/body_screen.dart' show showWeightSheet;
import '../../me/health_screen.dart' show healthDaysProvider;
import '../connect.dart';
import '../insight_data.dart';
import '../parts.dart';

/// Body: weight as a trend, not a daily verdict, and steps.
class BodyView extends ConsumerWidget {
  const BodyView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = ref.watch(todayProvider), unit = ref.watch(currentSettingsProvider.select((s) => s.loadUnit));
    final span = ref.watch(analyticsSpanProvider);
    final kg = ref.watch(weightByDayProvider(span.days)).value;
    if (kg == null) return const SizedBox(height: 240, child: Center(child: CircularProgressIndicator()));
    final k = unit == 'lb' ? 1 / 0.45359237 : 1.0;
    String n(double v, [int d = 1]) => fmtNum(v * k, maxDecimals: d);
    // The change comes from the whole line, so one odd reading does not
    // count as a gain or a loss.
    final line = weightPace(kg, today: today, days: span.days)?.line;
    final pace = weightPace(kg, today: today),
        fast = pace != null && pace.line.isClear && pace.percentPerWeek <= -fastLossPercent;
    final title = kg.isEmpty
        ? 'No weigh-ins yet'
        : kg.length == 1
        ? 'One weigh-in so far'
        : line == null
        ? '${kg.length} weigh-ins so far'
        : !line.isClear || line.change.abs() < 0.3
        ? 'Your weight is steady'
        : 'Weight is ${line.change > 0 ? 'up' : 'down'} ${n(line.change.abs())} $unit';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Headline(
          title,
          sub: kg.isEmpty
              ? 'Two or three times a week is enough to see a trend.'
              : fast
              ? 'You lose over 1% of your weight a week. That can cost muscle, so eat a little more.'
              : null,
        ),
        if (kg.isNotEmpty)
          ReadChart(
            kind: ChartKind.line,
            trend: kg.length > 6,
            points: [for (final e in kg.entries) ChartPoint(e.key, e.value * k)],
            format: (v) => fmtNum(v, maxDecimals: 1),
            day: dayWords(today),
            value: n(kg.values.last),
            unit: unit,
            caption: 'Latest weigh-in, ${kg.keys.last == today ? 'today' : fmtDayMonth(kg.keys.last)}',
            action: const HowMark('weight'),
          ),
        const RangeTabs(),
        const SizedBox(height: Space.l),
        FilledButton(onPressed: () => showWeightSheet(context, ref), child: const Text('Log weight')),
        if (pace != null && pace.line.isClear) ...[
          const SizedBox(height: Space.xl),
          LineRow(
            title: 'Pace, last 4 weeks',
            value: '${pace.kgPerWeek > 0 ? '+' : '−'}${n(pace.kgPerWeek.abs(), 2)} $unit a week',
          ),
          LineRow(title: 'Body and goals', chevron: true, last: true, onTap: () => context.push('/me/body')),
        ],
        _Steps(span: span),
      ],
    );
  }
}

class _Steps extends ConsumerWidget {
  const _Steps({required this.span});
  final Span span;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = ref.watch(todayProvider), from = addDays(today, -(span.days - 1));
    final settings = ref.watch(currentSettingsProvider), shared = settings.health;
    if (!shared.contains(HealthFeature.steps.name)) {
      return const ConnectBlock(
        features: [HealthFeature.steps, HealthFeature.distance, HealthFeature.activeEnergy, HealthFeature.weight],
        title: 'Steps',
        body: 'Your phone already counts them.',
      );
    }
    final d = ref.watch(healthDaysProvider((from, today))).value;
    final steps = {
      for (final e in (d?.steps ?? const <String, int>{}).entries)
        if (parseDayKey(e.key) case final day when !day.isBefore(from) && !day.isAfter(today)) day: e.value.toDouble(),
    };
    final avg = steps.isEmpty ? null : steps.values.reduce((a, b) => a + b) / steps.length;
    final metres = d?.distance?.values.fold<double>(0, (a, b) => a + b);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle('Steps', action: HowMark('steps')),
        ReadChart(
          kind: ChartKind.bars,
          points: seriesOf(steps, from, today, weekly: span.weekly),
          format: (v) => fmtNum(v, maxDecimals: 0),
          day: span.weekly ? weekWords(today) : dayWords(today),
          value: avg == null ? null : fmtNum(avg, maxDecimals: 0),
          unit: 'steps',
          caption: d == null
              ? 'Reading ${ref.watch(healthSourceProvider).platformName}'
              : 'Average day, ${steps.length} of ${span.days} days with data',
        ),
        const SizedBox(height: Space.s),
        if (metres != null && metres > 0)
          LineRow(
            title: 'Distance',
            value: fmtDistance(metres, settings.distanceUnit),
            chevron: true,
            onTap: () => context.push('/trend/distance'),
          ),
        LineRow(title: 'Every day', chevron: true, last: true, onTap: () => context.push('/trend/steps')),
      ],
    );
  }
}
