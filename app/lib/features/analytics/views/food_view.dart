import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/chalk.dart';
import '../../../core/charts.dart';
import '../../../core/dates.dart';
import '../../../core/format.dart';
import '../../../core/tokens.dart';
import '../../../core/widgets.dart';
import '../../../data/providers.dart';
import '../../../domain/analytics.dart';
import '../../../domain/nutrition.dart';
import '../../../domain/targets.dart';
import '../insight_data.dart';
import '../parts.dart';

/// Food: protein first, then energy, then the rest.
class FoodView extends ConsumerWidget {
  const FoodView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = ref.watch(todayProvider), settings = ref.watch(currentSettingsProvider);
    final span = ref.watch(analyticsSpanProvider), from = addDays(today, -(span.days - 1));
    return AsyncBody(
      value: ref.watch(progressProvider((from, today))),
      builder: (s) {
        final days = s.nutritionByDay;
        if (days.isEmpty) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              NothingYet(
                title: span == Span.quarter ? 'No food logged yet' : 'No food in ${span.days} days',
                body: 'Add what you eat on Meal, and it adds up here.',
                action: 'Open Meal',
                onAction: () => context.go('/meal'),
              ),
              if (span != Span.quarter) const RangeTabs(),
            ],
          );
        }
        Target? target(Nutrient n) => settings.targets.where((t) => t.nutrient == n).firstOrNull;
        Map<DateTime, double> by(Nutrient n) => {
          for (final e in days.entries) parseDayKey(e.key): ?e.value.of(n).value,
        };
        // Today is not over, so it stays out of the averages.
        final whole = wholeDays(days, dayKey(today));
        final protein = target(Nutrient.protein), avg = dailyAverage(whole, Nutrient.protein);
        final hit = protein == null ? null : daysOnTarget(whole, Nutrient.protein, protein.amount);
        final words = span.weekly ? weekWords(today) : dayWords(today);
        ReadChart chart(Nutrient n, String what, {Widget? action}) {
          final a = dailyAverage(whole, n), t = target(n);
          return ReadChart(
            kind: ChartKind.bars,
            points: seriesOf(by(n), from, today, weekly: span.weekly),
            format: (v) => fmtNum(v, maxDecimals: 0),
            day: words,
            value: a.value == null ? null : fmtNum(a.value, maxDecimals: 0),
            unit: n.unit,
            caption: '$what${t == null ? '' : '. Target ${fmtNum(t.amount, maxDecimals: 0)} ${n.unit}'}',
            target: t?.amount,
            action: action,
          );
        }

        const rest = [Nutrient.carbs, Nutrient.fat, Nutrient.fiber, Nutrient.sugar, Nutrient.sodium];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Headline(
              hit != null && hit.$2 > 0
                  ? 'Protein on target ${hit.$1} of ${hit.$2} ${hit.$2 == 1 ? 'day' : 'days'}'
                  : avg.value == null
                  ? '${days.length} ${days.length == 1 ? 'day' : 'days'} with food logged'
                  : '${fmtNum(avg.value, maxDecimals: 0)} g of protein a day',
            ),
            chart(Nutrient.protein, 'Protein on an average day', action: const HowMark('protein')),
            const RangeTabs(),
            if (settings.showEnergy) ...[
              const SectionTitle('Energy', action: HowMark('energy')),
              chart(Nutrient.energy, 'Average day'),
              if (target(Nutrient.energy)?.note case final note?)
                Padding(
                  padding: const EdgeInsets.only(top: Space.s),
                  child: Text(note.text, style: Theme.of(context).textTheme.bodySmall),
                ),
              const _Maintenance(),
            ],
            const SectionTitle('On an average day'),
            for (final (i, n) in rest.indexed)
              () {
                final a = dailyAverage(whole, n), t = target(n);
                return LineRow(
                  title: n.label,
                  value: a.value == null
                      ? missingText
                      : '${fmtNum(a.value, maxDecimals: 0)}${t == null ? '' : ' of ${t.isLimit ? 'at most ' : ''}${fmtNum(t.amount, maxDecimals: 0)}'} ${n.unit}',
                  last: i == rest.length - 1,
                  onTap: () => context.push('/trend/${n.name}'),
                );
              }(),
            const SizedBox(height: Space.section),
            LineRow(
              title: 'Every meal in these ${s.dayCount} days',
              value: '${s.eatenMeals.length}',
              chevron: true,
              last: true,
              onTap: () => context.push('/analytics/sources/meals?from=${dayKey(from)}&to=${dayKey(today)}'),
            ),
          ],
        );
      },
    );
  }
}

/// What the person's own food log and scale say about the energy they use.
class _Maintenance extends ConsumerWidget {
  const _Maintenance();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final m = ref.watch(maintenanceProvider);
    if (!m.hasValue) return const SizedBox.shrink();
    final v = m.value, profile = ref.watch(currentSettingsProvider.select((s) => s.profile));
    String n(double x) => fmtNum((x / 10).round() * 10, maxDecimals: 0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle('Energy you really use', action: const HowMark('maintenance'), bottom: v == null ? 0 : 10),
        if (v == null)
          Text(
            'Log food on 14 days and your weight on 6, within 4 weeks. Then your own records show it, not a formula.',
            style: Theme.of(context).textTheme.bodySmall,
          )
        else
          BigNumber(
            value: '${n(v.low)}–${n(v.high)}',
            unit: 'kcal a day',
            caption:
                'From ${v.loggedDays} days of food and ${v.weighIns} weigh-ins. '
                '${profile.isComplete ? 'The formula says ${n(maintenanceEnergy(profile))}. ' : ''}'
                'Food you did not log makes it too low.',
          ),
      ],
    );
  }
}
