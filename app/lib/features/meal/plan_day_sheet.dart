import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/chalk.dart';
import '../../core/dates.dart';
import '../../core/format.dart';
import '../../core/icons.dart';
import '../../core/palette.dart';
import '../../core/theme.dart';
import '../../core/tokens.dart';
import '../../core/widgets.dart';
import '../../data/database.dart';
import '../../data/meal_repository.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../domain/meal_plan.dart';
import '../../domain/nutrition.dart';
import '../../domain/targets.dart';
import 'dish.dart';
import 'food_art.dart';
import 'food_choice.dart';
import 'meal_style.dart';

/// Proposes food for the meals of [day] that are still empty, for the user's
/// diet and what is left of the targets. Nothing is saved until the user
/// taps Add; then the foods go in as planned, not eaten (handbook 5.7).
Future<void> showPlanDaySheet(BuildContext context, {required String day}) =>
    showAppSheet<void>(context, (_) => _PlanDaySheet(day: day));

class _PlanDaySheet extends ConsumerStatefulWidget {
  const _PlanDaySheet({required this.day});
  final String day;

  @override
  ConsumerState<_PlanDaySheet> createState() => _PlanDaySheetState();
}

class _PlanDaySheetState extends ConsumerState<_PlanDaySheet> {
  late Diet _diet = ref.read(currentSettingsProvider).profile.diet ?? Diet.nonVeg;
  late int _seed = parseDayKey(widget.day).weekday;
  bool _choosing = false, _saving = false;

  /// The empty meal for a planned kind, or null when it has food already.
  static MealSlot? _slotFor(MealKind k, List<MealSlot> open) {
    for (final s in open) {
      if (slotKind(s) == k.name) return s;
    }
    return null;
  }

  Future<void> _add(DayPlan plan, List<MealSlot> open) async {
    setState(() => _saving = true);
    final repo = ref.read(mealRepoProvider);
    final ok = await guardedWrite(
      context,
      () => repo.together(() async {
        for (final m in plan.meals) {
          for (final part in m.parts) {
            await repo.addEntry(
              day: widget.day,
              slotId: (_slotFor(m.kind, open) ?? open.first).id,
              food: itemValues(part.food, note: m.name),
              amount: part.grams,
              amountUnit: 'g',
              status: MealStatus.planned,
            );
          }
        }
        return true;
      }),
    );
    if (!mounted) return;
    if (ok == true) return Navigator.pop(context);
    setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final settings = ref.watch(currentSettingsProvider);
    final slots = ref.watch(mealSlotsProvider).value, entries = ref.watch(mealDayProvider(widget.day)).value;
    if (slots == null || entries == null) return const SizedBox(height: 420);
    return AsyncBody<FoodLibrary>(
      value: ref.watch(foodLibraryProvider),
      builder: (lib) {
        final open = [
          for (final s in slots)
            if (!entries.any((e) => e.slotId == s.id)) s,
        ];
        final kinds = [
          for (final k in MealKind.values)
            if (_slotFor(k, open) != null) k,
        ];
        final targets = {for (final x in settings.targets) x.nutrient: x.amount};
        final eaten = totalsOf(entries.map((e) => e.input));
        double? left(Nutrient n, double least) {
          final goal = targets[n];
          if (goal == null) return null;
          final v = goal - (eaten.of(n).value ?? 0);
          return v < least ? least : v;
        }

        final energy = left(Nutrient.energy, 300), protein = left(Nutrient.protein, 0);
        final plan = planDay(
          lib: lib,
          diet: _diet,
          energy: energy,
          protein: protein == 0 ? null : protein,
          // Meals with names of their own have no kind: plan a whole day.
          slots: kinds.isEmpty ? MealKind.values : kinds,
          seed: _seed,
        );
        final rest = entries.isNotEmpty;
        return SheetBody(
          title: rest ? 'Plan the rest' : 'Plan the day',
          children: [
            const SizedBox(height: Space.s),
            Center(child: DishPicture(foods: _foods(plan), fill: 0, size: 190)),
            const SizedBox(height: Space.m),
            for (final m in plan.meals)
              LineRow(
                title: _slotFor(m.kind, open)?.name ?? m.kind.label,
                sub: [for (final x in m.parts) _part(x)].join(', '),
                value: switch (m.total(settings.showEnergy ? Nutrient.energy : Nutrient.protein)) {
                  null => null,
                  final v => '${fmtNum(v, maxDecimals: 0)}${settings.showEnergy ? '' : ' g'}',
                },
                strong: true,
              ),
            LineRow(
              title: 'Diet',
              value: _diet.label,
              last: true,
              trail: AppIcon(AppGlyph.down, size: 18, color: context.pal.inkSoft),
              onTap: () => setState(() => _choosing = !_choosing),
            ),
            if (_choosing)
              Wrap(
                spacing: Space.s,
                runSpacing: Space.s,
                children: [
                  for (final d in Diet.values)
                    QuietButton(
                      label: d.label,
                      on: _diet == d,
                      onTap: () => setState(() {
                        _diet = d;
                        _choosing = false;
                      }),
                    ),
                ],
              ),
            const SizedBox(height: 14),
            _Sum(plan: plan, energy: settings.showEnergy),
            const SizedBox(height: 14),
            Text(
              [
                if (targets.isEmpty)
                  'No targets yet, so portions are standard sizes.'
                else
                  'Sized for ${rest ? 'what is left of ' : ''}your targets: ${[
                    if (energy != null && settings.showEnergy) '${fmtNum(energy, maxDecimals: 0)} kcal',
                    if (protein != null) '${fmtNum(protein, maxDecimals: 0)} g protein',
                  ].join(', ')}.',
                ...plan.notes,
              ].join(' '),
              textAlign: TextAlign.center,
              style: t.bodySmall,
            ),
            const SizedBox(height: 18),
            FilledButton(
              onPressed: _saving || plan.meals.isEmpty || open.isEmpty ? null : () => _add(plan, open),
              child: Text(_saving ? 'Adding' : 'Add to this day as planned', textAlign: TextAlign.center),
            ),
            const SizedBox(height: 10),
            QuietButton(
              label: 'Show other meals',
              glyph: AppGlyph.shuffle,
              expand: true,
              onTap: () => setState(() => _seed++),
            ),
            const SizedBox(height: 14),
            Text(
              'Values from USDA FoodData Central. A general guide, not medical or diet advice.',
              textAlign: TextAlign.center,
              style: t.bodySmall,
            ),
          ],
        );
      },
    );
  }

  static List<DishFood> _foods(DayPlan plan) => [
    for (final (i, m) in plan.meals.indexed)
      for (final (j, x) in m.parts.indexed)
        DishFood(
          id: '$i-$j',
          name: x.food.name,
          art: foodArtOf(x.food.name, id: x.food.id),
          kcal: x.value(Nutrient.energy),
        ),
  ];

  /// "Oats 50 g", "2 rotis", "2 medium bananas".
  static String _part(PlannedPart x) {
    final name = shortName(x.food.name), amount = x.amountText, at = amount.indexOf(' (');
    // The number and its unit stay on one line.
    if (at < 0) return '$name ${amount.replaceAll(' ', '\u00A0')}';
    final pieces = amount.substring(0, at), noun = name.toLowerCase().split(' ').last;
    if (pieces.toLowerCase().contains(noun)) return pieces;
    return '$pieces ${name.toLowerCase()}${pieces.startsWith('1 ') || noun.endsWith('s') ? '' : 's'}';
  }
}

/// What the plan comes to, in three numbers.
class _Sum extends StatelessWidget {
  const _Sum({required this.plan, required this.energy});
  final DayPlan plan;
  final bool energy;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final all = [
      if (energy) (Nutrient.energy, 'kcal'),
      (Nutrient.protein, 'g protein'),
      if (!energy) (Nutrient.carbs, 'g carbs'),
      (Nutrient.fiber, 'g fibre'),
    ];
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, (n, label)) in all.indexed) ...[
          if (i > 0) const SizedBox(width: 18),
          Expanded(
            child: MergeSemantics(
              child: Column(
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Roll(
                      switch (plan.total(n)) {
                        null => missingText,
                        final v => fmtNum(v, maxDecimals: 0),
                      },
                      style: t.headlineSmall!.tabular,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(label, textAlign: TextAlign.center, style: t.bodySmall),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}
