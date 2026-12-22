import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/chalk.dart';
import '../../core/dates.dart';
import '../../core/dial.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/tokens.dart';
import '../../core/widgets.dart';
import '../../data/body_repository.dart';
import '../../data/providers.dart';
import '../../domain/nutrition.dart';
import '../../domain/targets.dart';
import 'me_parts.dart';

/// Asks for today's weight on a dial that starts at the last one, and saves
/// it with the profile, so the targets follow.
Future<void> showWeightSheet(BuildContext context, WidgetRef ref) async {
  final settings = ref.read(currentSettingsProvider), unit = settings.loadUnit;
  final list = await ref.read(bodyRepoProvider).weights();
  if (!context.mounted) return;
  final last = list.isEmpty ? settings.profile.weightKg : toKg(list.last.value, list.last.unit);
  final step = unit == 'lb' ? 0.2 : 0.1;
  final start = last == null ? (unit == 'lb' ? 160.0 : 72.0) : (fromKg(last, unit) * 10).round() / 10;
  final v = await showDialSheet(
    context,
    title: 'Your weight',
    label: '$unit today',
    note: list.isEmpty
        ? null
        : 'Last: ${fmtNum(fromKg(last!, unit))} $unit on ${fmtDayShort(parseDayKey(list.last.day))}',
    value: last == null ? null : start,
    start: start,
    stops: stopsBetween(unit == 'lb' ? 60 : 25, unit == 'lb' ? 660 : 300, step),
    unit: unit,
  );
  if (v == null || !context.mounted) return;
  await guardedWrite(context, () async {
    await ref.read(bodyRepoProvider).addWeight(v, unit);
    final p = ref.read(currentSettingsProvider).profile;
    await ref.read(settingsRepoProvider).setProfile(p.withWeight(toKg(v, unit)));
  }, success: 'Weight saved');
}

/// Me → Body and goals: what the user tells the app about themselves, the
/// daily targets that come from it, and the rule and source of each target.
///
/// Targets show in Meal only when the user turns them on (handbook 5.5).
class BodyScreen extends ConsumerWidget {
  const BodyScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final s = ref.watch(currentSettingsProvider);
    final repo = ref.read(settingsRepoProvider);
    final me = s.profile, unit = s.loadUnit;
    final every = dailyTargets(me);
    // "Show calories" off hides them here too.
    final targets = [
      for (final x in every)
        if (s.showEnergy || x.nutrient != Nutrient.energy) x,
    ];
    final weights = ref.watch(weightsProvider).value ?? const [];
    final soft = t.bodySmall;
    void about() => showAbout(context, ref);
    return AppPage(
      title: 'Body and goals',
      back: true,
      children: [
        const PageTitle('Body and goals', sub: 'Every answer is optional.'),
        const SizedBox(height: Space.l),
        LineRow(
          title: 'Weight',
          sub: weights.isEmpty ? null : 'Logged ${fmtDayShort(parseDayKey(weights.last.day))}',
          value: me.weightKg == null ? 'Not set' : '${fmtNum(fromKg(me.weightKg!, unit))} $unit',
          chevron: true,
          onTap: () => showWeightSheet(context, ref),
        ),
        LineRow(
          title: 'Height',
          value: me.heightCm == null ? 'Not set' : '${fmtNum(me.heightCm)} cm',
          chevron: true,
          onTap: about,
        ),
        LineRow(
          title: 'Age',
          value: me.ageYears == null ? 'Not set' : '${me.ageYears} years',
          chevron: true,
          onTap: about,
        ),
        LineRow(
          title: 'Sex',
          sub: 'For the energy formula',
          value: me.sex?.label ?? 'Not set',
          chevron: true,
          onTap: about,
        ),
        FoodGoalLine(profile: me),
        DietLine(profile: me),
        ActivityLine(profile: me),
        // Foods by country (handbook 5.10): the phone's region by default.
        _CountryLine(chosen: s.foodCountry),
        const SectionTitle('Protein', bottom: Space.s),
        _ProteinDial(profile: me),
        const SizedBox(height: Space.m),
        Text(
          'Research suggests 1.6 g/kg for most people who lift, and up to 2.2 g/kg when eating less.',
          style: soft,
        ),
        if (me.proteinPerKg != null)
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.only(top: Space.m),
              child: QuietButton(
                label: 'Use the default, ${fmtNum(proteinRatio(me.edit(proteinPerKg: (null,))))}',
                onTap: () => guardedWrite(context, () => repo.setProfile(me.edit(proteinPerKg: (null,)))),
              ),
            ),
          ),
        const SectionTitle('Daily targets'),
        SwitchRow(
          title: 'Show targets in Meal',
          value: s.targetsOn,
          onChanged: repo.setTargetsOn,
        ),
        for (final x in targets)
          LineRow(
            title: x.nutrient.label,
            // Hidden calories are hidden in the rule too.
            sub: s.showEnergy || !x.rule.contains('kcal') ? x.rule : null,
            value: '${x.isLimit ? 'under ' : ''}${fmtNum(x.amount, maxDecimals: 0)} ${x.nutrient.unit}',
          ),
        if (targets.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: Space.m),
            child: Text('Add your weight to see a protein target.', style: soft),
          )
        else ...[
          LineRow(
            title: 'Where these numbers come from',
            chevron: true,
            last: true,
            onTap: () => _showSources(context, targets),
          ),
          if (!me.isComplete)
            Padding(
              padding: const EdgeInsets.only(top: Space.s),
              child: Text('Add ${_missing(me)} to see energy, carbs, fibre, and fat too.', style: soft),
            ),
          if (targets.any((x) => x.nutrient == Nutrient.energy) && me.weightKg != null)
            Padding(
              padding: const EdgeInsets.only(top: Space.s),
              child: Text(
                'Resting energy: ${fmtNum(restingEnergy(sex: me.sex!, ageYears: me.ageYears!, heightCm: me.heightCm!, weightKg: me.weightKg!), maxDecimals: 0)} kcal. '
                'Daily burn: ${fmtNum(maintenanceEnergy(me), maxDecimals: 0)} kcal.',
                style: soft?.tabular,
              ),
            ),
        ],
        // Why a target is held or missing, for the user's own safety.
        for (final n in {for (final x in every) ?x.note})
          Padding(
            padding: const EdgeInsets.only(top: Space.m),
            child: Text(n.text, style: t.bodyMedium),
          ),
        const SizedBox(height: Space.xl),
        Text(
          'General guidance for healthy adults. Not medical or diet advice. If you are pregnant, '
          'under 18, or have a health condition, ask a doctor or dietitian.',
          style: soft,
        ),
      ],
    );
  }

  /// The answers the energy target still needs, in words.
  static String _missing(Profile me) {
    final l = [
      if (me.sex == null) 'sex',
      if (me.ageYears == null) 'age',
      if (me.heightCm == null) 'height',
      if (me.weightKg == null) 'weight',
      if (me.activity == null) 'activity',
      if (me.goal == null) 'a goal',
    ];
    return l.length < 2 ? l.join() : '${l.sublist(0, l.length - 1).join(', ')} and ${l.last}';
  }

  static Future<void> _showSources(BuildContext context, List<Target> targets) =>
      showAppSheet<void>(context, (context) {
        final t = Theme.of(context).textTheme;
        return SheetBody(
          title: 'Where these numbers come from',
          children: [
            for (final x in targets) ...[
              const SizedBox(height: Space.m),
              Text(x.nutrient.label, style: t.titleMedium),
              Text(x.source, style: t.bodySmall),
            ],
          ],
        );
      });
}

/// Grams of protein for each kg of body weight.
class _ProteinDial extends ConsumerWidget {
  const _ProteinDial({required this.profile});
  final Profile profile;

  static final _stops = stopsBetween(1.2, 2.4, 0.1);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = (proteinRatio(profile).clamp(1.2, 2.4) * 10).round() / 10;
    return StepDial(
      label: 'Grams per kg of body weight',
      value: now,
      stops: _stops,
      start: now,
      format: (v) => v.toStringAsFixed(1),
      speak: (v) => '${v.toStringAsFixed(1)} grams per kilogram',
      round: 0.1,
      spacing: 76,
      onChanged: (_) {},
      onSettled: (v) {
        if (v == now) return;
        guardedWrite(
          context,
          () => ref
              .read(settingsRepoProvider)
              .setProfile(ref.read(currentSettingsProvider).profile.edit(proteinPerKg: (v,))),
        );
      },
    );
  }
}

class _CountryLine extends ConsumerWidget {
  const _CountryLine({required this.chosen});
  final String? chosen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final region = ref.watch(phoneRegionProvider).value;
    // A region without its own food list shows its code, not "No country",
    // so the user sees what the phone said.
    String name(String? code) => code == null ? 'unknown' : (foodCountries[code] ?? code);
    return PickLine<String?>(
      title: 'Foods from',
      note: 'Food search shows these foods first. You can still find every food.',
      value: chosen,
      items: [
        (null, 'Phone region (${name(region)})'),
        for (final e in foodCountries.entries) (e.key, e.value),
        ('ALL', 'No country'),
      ],
      onChanged: ref.read(settingsRepoProvider).setFoodCountry,
      last: true,
    );
  }
}
