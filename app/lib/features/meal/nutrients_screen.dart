import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/chalk.dart';
import '../../core/dates.dart';
import '../../core/format.dart';
import '../../core/palette.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/database.dart';
import '../../data/meal_repository.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../domain/nutrition.dart';
import '../../domain/targets.dart';
import '../analytics/insight_data.dart' show todayProvider;
import 'food_art.dart';

/// Every nutrient of one day: what was eaten, the target, how many foods
/// have no value, and which foods the protein came from (handbook 6.3).
class NutrientsScreen extends ConsumerWidget {
  const NutrientsScreen({super.key, this.day});

  /// Null is today.
  final String? day;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final settings = ref.watch(currentSettingsProvider);
    final today = dayKey(ref.watch(todayProvider)), key = day ?? today;
    return AppPage(
      title: 'Nutrients',
      back: true,
      children: [
        PageTitle('Nutrients', sub: key == today ? 'Today so far' : fmtDate(parseDayKey(key))),
        AsyncBody<List<MealEntry>>(
          value: ref.watch(mealDayProvider(key)),
          builder: (entries) {
            final eaten = [
              for (final e in entries)
                if (e.status == MealStatus.eaten) e,
            ];
            final totals = totalsOf(eaten.map((e) => e.input));
            final targets = {for (final x in settings.targets) x.nutrient: x};
            final sources = proteinSources(eaten);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 24),
                for (final (i, n) in [
                  if (settings.showEnergy) Nutrient.energy,
                  Nutrient.protein,
                  Nutrient.carbs,
                  Nutrient.fat,
                  Nutrient.fiber,
                  Nutrient.sugar,
                  Nutrient.sodium,
                ].indexed) ...[
                  if (i > 0) const SizedBox(height: 22),
                  _NutrientLine(n, totals.of(n), targets[n]),
                ],
                if (sources.isNotEmpty) ...[
                  const SectionTitle('Where the protein came from'),
                  for (final (i, s) in sources.indexed)
                    _ProteinRow(s, share: s.grams / sources.first.grams, last: i == sources.length - 1),
                ],
                const SizedBox(height: 28),
                if (eaten.isNotEmpty) ...[
                  Text(valueSources(eaten), style: t.bodySmall),
                  const SizedBox(height: 10),
                ],
                Text(_targetNote(targets), style: t.bodySmall),
              ],
            );
          },
        ),
      ],
    );
  }

  static String _targetNote(Map<Nutrient, Target> targets) => targets.isEmpty
      ? 'No targets yet. Add your weight, height, age, and activity in Me to get them.'
      : targets.containsKey(Nutrient.energy)
      ? 'Targets come from the Mifflin-St Jeor equation and your activity level. '
            'They are estimates, not medical advice.'
      : 'The protein target comes from your body weight. It is an estimate, not medical advice.';
}

/// "1,847 of 3,010 kcal" over a bar. Foods without a value are counted under
/// it, so a part is never read as the whole.
class _NutrientLine extends StatelessWidget {
  const _NutrientLine(this.nutrient, this.total, this.target);
  final Nutrient nutrient;
  final NutrientTotal total;
  final Target? target;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme, p = context.pal;
    final unknown = total.value == null && total.missing > 0;
    final v = fmtNum(total.value ?? 0, maxDecimals: 0), goal = target?.amount;
    final words = unknown
        ? 'Not recorded'
        : goal == null
        ? '$v ${nutrient.unit}'
        : '$v of ${target!.isLimit ? 'at most ' : ''}${fmtNum(goal, maxDecimals: 0)} ${nutrient.unit}';
    final note = total.missing == 0 || unknown
        ? null
        : '${total.missing} of ${total.missing + total.counted} foods have no value';
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 14,
            children: [
              Text(nutrient.label, style: t.titleMedium),
              Text(words, style: t.bodyLarge!.tabular.copyWith(color: p.inkSoft)),
            ],
          ),
          if (!unknown && goal != null && goal > 0) ...[
            const SizedBox(height: 8),
            FillBar(value: (total.value ?? 0) / goal),
          ],
          if (note != null) ...[SizedBox(height: goal == null ? 0 : 6), Text(note, style: t.bodySmall)],
        ],
      ),
    );
  }
}

/// Protein from one food over the day.
typedef ProteinSource = ({String name, String art, double grams});

/// The foods with the most protein, the best one first. A food without a
/// protein value is left out.
List<ProteinSource> proteinSources(Iterable<MealEntry> eaten, {int most = 6}) {
  final by = <String, double>{};
  for (final e in eaten) {
    final g = e.input.eaten.proteinG;
    if (g != null && g > 0) by[e.name] = (by[e.name] ?? 0) + g;
  }
  final list = by.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
  return [
    for (final x in list.take(most)) (name: x.key, art: foodArtOf(x.key), grams: x.value),
  ];
}

/// "Values: 5 foods from USDA, 2 estimates, 1 entered by you."
String valueSources(Iterable<MealEntry> eaten) {
  var usda = 0, estimates = 0, own = 0;
  final other = <String, int>{};
  for (final e in eaten) {
    if (e.isEstimate) {
      estimates++;
    } else if (e.source == sourceManual) {
      own++;
    } else if (e.source.startsWith('USDA')) {
      usda++;
    } else {
      other[e.source] = (other[e.source] ?? 0) + 1;
    }
  }
  String n(int n, String one, String many) => '$n ${n == 1 ? one : many}';
  return 'Values: ${[
    if (usda > 0) '${n(usda, 'food', 'foods')} from USDA',
    if (estimates > 0) n(estimates, 'estimate', 'estimates'),
    if (own > 0) '$own entered by you',
    for (final x in other.entries) '${n(x.value, 'food', 'foods')} from ${x.key}',
  ].join(', ')}.';
}

class _ProteinRow extends StatelessWidget {
  const _ProteinRow(this.food, {required this.share, required this.last});
  final ProteinSource food;
  final double share;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme, p = context.pal;
    return MergeSemantics(
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: last ? null : Border(bottom: BorderSide(color: p.line)),
        ),
        child: Padding(
          padding: EdgeInsets.only(top: 9, bottom: last ? 9 : 10),
          child: Row(
            children: [
              FoodPicture(food.art, size: 40),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(food.name, style: t.bodyLarge),
                    const SizedBox(height: 6),
                    FillBar(value: share, height: 4),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Text(
                '${fmtNum(food.grams, maxDecimals: 0)} g',
                style: t.bodyMedium!.tabular.copyWith(color: p.inkSoft),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
