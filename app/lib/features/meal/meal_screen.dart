import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/chalk.dart';
import '../../core/clock.dart';
import '../../core/dates.dart';
import '../../core/format.dart';
import '../../core/icons.dart';
import '../../core/motion.dart';
import '../../core/palette.dart';
import '../../core/theme.dart';
import '../../core/tokens.dart';
import '../../core/widgets.dart';
import '../../data/database.dart';
import '../../data/meal_repository.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../data/settings_repository.dart';
import '../../domain/nutrition.dart';
import '../../domain/body_trend.dart' show adultAge;
import '../analytics/insight_data.dart' show todayProvider;
import 'day_strip.dart';
import 'dish.dart';
import 'dish_foods.dart';
import 'food_choice.dart';
import 'food_sheet.dart';
import 'plan_day_sheet.dart';
import 'slots_sheet.dart';

/// Meal tab: the week as rings, the day's food on a plate, one number, and
/// the meals (handbook 3.3).
class MealScreen extends ConsumerStatefulWidget {
  const MealScreen({super.key, this.initialDay});
  final String? initialDay;

  @override
  ConsumerState<MealScreen> createState() => _MealScreenState();
}

class _MealScreenState extends ConsumerState<MealScreen> {
  late DateTime _day = widget.initialDay == null ? dayOf(ref.read(clockProvider)()) : parseDayKey(widget.initialDay!);
  final _scroll = ScrollController();

  /// What the page shows while a sheet is open, so a new food lands on the
  /// plate when the person can see it.
  List<MealEntry>? _held;

  /// The last day that was read, shown until the next one is.
  List<MealEntry>? _last;

  @override
  void didUpdateWidget(MealScreen old) {
    super.didUpdateWidget(old);
    if (widget.initialDay != null && widget.initialDay != old.initialDay) {
      _day = parseDayKey(widget.initialDay!);
      _held = null;
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _show(DateTime day) => setState(() => _day = day);

  /// Opens a food sheet, then shows what changed.
  Future<void> _open(Future<FoodResult?> Function(BuildContext context) sheet) async {
    final day = _day;
    setState(() => _held = _last);
    final done = await sheet(context);
    if (!mounted) return;
    if (done?.added ?? false) {
      if (_scroll.hasClients && !reduceMotion(context)) {
        unawaited(_scroll.animateTo(0, duration: Motion.push, curve: Motion.glide));
        await Future<void>.delayed(const Duration(milliseconds: 260));
      } else if (_scroll.hasClients) {
        _scroll.jumpTo(0);
      }
      if (!mounted) return;
    }
    if (day == _day) setState(() => _held = null);
    if (done?.remove case final e?) await _takeOff(e);
  }

  void _add([String? slotId]) => _open((c) => showFoodSheet(c, day: dayKey(_day), slotId: slotId));

  Future<void> _takeOff(MealEntry e) async {
    final repo = ref.read(mealRepoProvider);
    final gone = await guardedWrite(context, () => repo.deleteEntry(e.id));
    if (gone == null || !mounted) return;
    unawaited(HapticFeedback.lightImpact());
    showMessage(
      context,
      '${shortFood(gone)} removed',
      actionLabel: 'Undo',
      onAction: () => repo.restoreEntry(gone),
    );
  }

  static String _foods(int n) => '$n food${n == 1 ? '' : 's'}';

  Future<void> _ateAll(List<MealEntry> planned) async {
    final repo = ref.read(mealRepoProvider), ids = [for (final e in planned) e.id];
    Future<bool> set(MealStatus s) => repo.together(() async {
      for (final id in ids) {
        await repo.setStatus(id, s);
      }
      return true;
    });
    if (await guardedWrite(context, () => set(MealStatus.eaten)) != true || !mounted) return;
    unawaited(HapticFeedback.lightImpact());
    showMessage(
      context,
      '${_foods(ids.length)} marked as eaten',
      actionLabel: 'Undo',
      onAction: () => set(MealStatus.planned),
    );
  }

  Future<void> _clearPlan(List<MealEntry> planned) async {
    final repo = ref.read(mealRepoProvider);
    final ok = await guardedWrite(context, () async {
      await repo.deleteEntries([for (final e in planned) e.id]);
      return true;
    });
    if (ok != true || !mounted) return;
    showMessage(
      context,
      'Plan cleared',
      actionLabel: 'Undo',
      onAction: () => repo.together(() async {
        for (final e in planned) {
          await repo.restoreEntry(e);
        }
      }),
    );
  }

  Future<void> _sameAsBefore() async {
    final repo = ref.read(mealRepoProvider);
    final ids = await guardedWrite(context, () => repo.copyDayAsPlanned(dayKey(addDays(_day, -1)), dayKey(_day)));
    if (ids == null || !mounted) return;
    showMessage(
      context,
      '${_foods(ids.length)} added as planned',
      actionLabel: 'Undo',
      onAction: () => repo.deleteEntries(ids),
    );
  }

  Future<void> _more() async {
    final today = ref.read(todayProvider);
    final pick = await showAppSheet<String>(
      context,
      (context) => SheetBody(
        title: 'Meal',
        children: [
          LineRow(
            title: 'Choose a day',
            value: _day == today ? 'Today' : fmtDayShort(_day),
            chevron: true,
            onTap: () => Navigator.pop(context, 'day'),
          ),
          LineRow(title: 'Meal times', chevron: true, onTap: () => Navigator.pop(context, 'slots')),
          LineRow(
            title: 'Your targets',
            sub: 'From your age, height, weight, and goal',
            chevron: true,
            last: true,
            onTap: () => Navigator.pop(context, 'targets'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    switch (pick) {
      case 'day':
        final d = await showDatePicker(
          context: context,
          initialDate: _day,
          firstDate: DateTime(2000),
          lastDate: DateTime(today.year + 2),
        );
        if (d != null && mounted) _show(dayOf(d));
      case 'slots':
        await showSlotsSheet(context);
      case 'targets':
        unawaited(context.push('/me/body'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final key = dayKey(_day), today = ref.watch(todayProvider), settings = ref.watch(currentSettingsProvider);
    final read = ref.watch(mealDayProvider(key));
    final slots = ref.watch(mealSlotsProvider).value;
    if (read.value case final now?) _last = now;
    final entries = _held ?? _last;
    final strip = DayStrip(day: _day, today: today, onDay: _show);
    return AppPage(
      title: 'Meal',
      controller: _scroll,
      actions: [HeadButton(icon: LucideIcons.ellipsis, label: 'More', onTap: _more)],
      children: [
        const SizedBox(height: 4),
        strip,
        const SizedBox(height: 6),
        // Another week has no word that says which one.
        if (DayStrip.weekOf(_day, today) != 0)
          LineRow(
            title: fmtDate(_day),
            strong: true,
            trail: TextButton(onPressed: () => _show(today), child: const Text('Back to today')),
            last: true,
          ),
        if (read.hasError || entries == null || slots == null)
          SizedBox(
            height: 350,
            child: read.hasError ? AsyncBody<List<MealEntry>>(value: read, builder: (_) => const SizedBox()) : null,
          )
        else ...[
          Dish(
            foods: dishFoods(entries),
            fill: dayShare(totalsOf(entries.map((e) => e.input)), settings),
            empty: _day.isBefore(today) ? 'Nothing was logged this day' : 'Your plate is empty',
            onTap: (f) {
              final e = entries.where((e) => e.id == f.id).firstOrNull;
              if (e != null) _open((c) => showPortionSheet(c, entry: e));
            },
            onOff: (f) {
              final e = entries.where((e) => e.id == f.id).firstOrNull;
              if (e != null) _takeOff(e);
            },
          ),
          const SizedBox(height: 14),
          _Lead(
            entries: entries,
            settings: settings,
            today: _day == today,
            onAdd: _add,
            onTargets: () => context.push('/me/body'),
          ),
          const SizedBox(height: 22),
          _Nutrients(
            entries: entries,
            settings: settings,
            onTap: () => context.push('/meal/nutrients?day=$key'),
          ),
          const SizedBox(height: 26),
          ..._meals(slots, entries, settings),
          _plan(slots, entries, today),
        ],
      ],
    );
  }

  /// One line for each meal, also a removed one that still holds food.
  List<Widget> _meals(List<MealSlot> slots, List<MealEntry> entries, AppSettings settings) {
    final known = {for (final s in slots) s.id};
    final gone = entries.any((e) => !known.contains(e.slotId))
        ? [
            for (final s in ref.watch(_everySlotProvider).value ?? const <MealSlot>[])
              if (!known.contains(s.id) && entries.any((e) => e.slotId == s.id)) s,
          ]
        : const <MealSlot>[];
    final all = [...slots, ...gone];
    return [
      for (final (i, s) in all.indexed)
        _MealRow(
          slot: s,
          entries: [
            for (final e in entries)
              if (e.slotId == s.id) e,
          ],
          energy: settings.showEnergy,
          last: i == all.length - 1,
          onOpen: () => _open((c) => showMealSheet(c, day: dayKey(_day), slot: s)),
          onAdd: () => _add(s.id),
        ),
    ];
  }

  Widget _plan(List<MealSlot> slots, List<MealEntry> entries, DateTime today) {
    final planned = [
      for (final e in entries)
        if (e.status == MealStatus.planned) e,
    ];
    final List<Widget> buttons;
    if (planned.isNotEmpty) {
      buttons = [
        // Food for a day to come cannot be eaten yet.
        if (!_day.isAfter(today)) QuietButton(label: 'I ate all of it', expand: true, onTap: () => _ateAll(planned)),
        QuietButton(label: 'Clear the plan', expand: true, onTap: () => _clearPlan(planned)),
      ];
    } else {
      final open = slots.where((s) => !entries.any((e) => e.slotId == s.id)).isNotEmpty;
      final before = entries.isEmpty
          ? (ref.watch(mealDayProvider(dayKey(addDays(_day, -1)))).value ?? const <MealEntry>[])
          : const <MealEntry>[];
      buttons = [
        if (open && !_day.isBefore(today))
          QuietButton(
            glyph: AppGlyph.shuffle,
            label: entries.isEmpty ? 'Plan the day' : 'Plan the rest',
            expand: true,
            onTap: () => showPlanDaySheet(context, day: dayKey(_day)),
          ),
        if (before.any((e) => e.status == MealStatus.eaten))
          QuietButton(
            label: 'Same as ${_day == today ? 'yesterday' : 'day before'}',
            expand: true,
            onTap: _sameAsBefore,
          ),
      ];
    }
    if (buttons.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: MediaQuery.textScalerOf(context).scale(10) > 12
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, b) in buttons.indexed) ...[if (i > 0) const SizedBox(height: 10), b],
              ],
            )
          : IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, b) in buttons.indexed) ...[
                    if (i > 0) const SizedBox(width: 10),
                    Expanded(child: b),
                  ],
                ],
              ),
            ),
    );
  }
}

/// Every meal, also the removed ones: their food stays in the day.
final _everySlotProvider = FutureProvider.autoDispose((ref) {
  ref.watch(mealSlotsProvider);
  return ref.watch(mealRepoProvider).allSlots();
});

String _whole(double? v) => fmtNum(v ?? 0, maxDecimals: 0);

/// The day's one number, and the button to add food.
class _Lead extends StatelessWidget {
  const _Lead({
    required this.entries,
    required this.settings,
    required this.today,
    required this.onAdd,
    required this.onTargets,
  });
  final List<MealEntry> entries;
  final AppSettings settings;
  final bool today;
  final VoidCallback onAdd, onTargets;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final eaten = totalsOf(entries.map((e) => e.input));
    final by = {for (final x in settings.targets) x.nutrient: x.amount};
    final kcal = eaten.energyKcal.value, protein = eaten.proteinG.value;
    final goal = by[Nutrient.energy], proteinGoal = by[Nutrient.protein];
    // Food without a value is not zero, so a day of it has no number.
    String of(double? v) => v == null && eaten.entries > 0 ? missingText : _whole(v);
    final who = settings.profile;
    // Under 18 the app gives no energy target (handbook 5.5).
    final young = (who.ageYears ?? adultAge) < adultAge;
    // What a target still needs. Null when there is one, or none is given.
    final needs = who.weightKg == null
        ? 'your weight'
        : (settings.showEnergy && !who.isComplete && !young ? 'your height and age' : null);
    final ask = needs == null ? '' : '. Add $needs for a target';
    final String number, line;
    if (settings.showEnergy && goal != null) {
      final left = goal - (kcal ?? 0);
      number = _whole(left.abs());
      line = 'kcal ${left < 0 ? 'over' : 'left of'} ${_whole(goal)}';
    } else if (settings.showEnergy) {
      number = of(kcal);
      line = 'kcal ${today ? 'today' : 'eaten'}$ask';
    } else {
      number = of(protein);
      line = proteinGoal == null ? 'g protein$ask' : 'g protein of ${_whole(proteinGoal)}';
    }
    Widget words = MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Roll(number, style: t.displayLarge!.tabular),
          ),
          const SizedBox(height: 3),
          Text(line, style: t.bodySmall),
        ],
      ),
    );
    if (ask.isNotEmpty && line.endsWith(ask)) {
      words = Pressable(onTap: onTargets, scale: 1, dim: 0.55, label: '$number $line', child: words);
    }
    final button = FilledButton.icon(
      onPressed: onAdd,
      style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 24, vertical: Space.s)),
      icon: const AppIcon(AppGlyph.plus, size: 20),
      label: const Text('Add food'),
    );
    if (MediaQuery.textScalerOf(context).scale(10) > 13) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [words, const SizedBox(height: 14), button],
      );
    }
    return Row(
      children: [
        Expanded(child: words),
        const SizedBox(width: 12),
        button,
      ],
    );
  }
}

/// Protein as a bar and the rest as numbers. All of it opens Nutrients.
class _Nutrients extends StatelessWidget {
  const _Nutrients({required this.entries, required this.settings, required this.onTap});
  final List<MealEntry> entries;
  final AppSettings settings;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme, p = context.pal;
    final eaten = totalsOf(entries.map((e) => e.input));
    final by = {for (final x in settings.targets) x.nutrient: x.amount};
    final soft = t.bodyLarge!.tabular.copyWith(color: p.inkSoft);
    String of(Nutrient n) {
      final v = eaten.of(n).value;
      return v == null && eaten.entries > 0 ? missingText : _whole(v);
    }

    final protein = by[Nutrient.protein];
    // Values that are not known are said, never counted as zero.
    final lead = settings.showEnergy ? Nutrient.energy : Nutrient.protein;
    final missing = eaten.of(lead).missing;
    final large = MediaQuery.textScalerOf(context).scale(10) > 13;
    final three = [
      for (final n in const [Nutrient.carbs, Nutrient.fat, Nutrient.fiber])
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: of(n), style: t.titleMedium!.tabular),
                    TextSpan(text: '${by[n] == null ? '' : ' / ${_whole(by[n])}'} ${n.unit}', style: soft),
                  ],
                ),
              ),
            ),
            Text(n.label, style: t.bodySmall),
          ],
        ),
    ];
    String say(Nutrient n) => '${n.label} ${of(n)}${by[n] == null ? '' : ' of ${_whole(by[n])}'} ${n.unit}';
    return Pressable(
      onTap: onTap,
      scale: 1,
      dim: 0.55,
      label: [
        'All nutrients',
        for (final n in const [Nutrient.protein, Nutrient.carbs, Nutrient.fat, Nutrient.fiber]) say(n),
        if (missing > 0) _unknown(missing, lead),
      ].join('. '),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // With energy hidden, protein is the big number above.
          if (settings.showEnergy) ...[
            // The amount goes under the word when the text is large.
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 14,
              children: [
                Text('Protein', style: t.titleMedium),
                Text('${of(Nutrient.protein)}${protein == null ? '' : ' of ${_whole(protein)}'} g', style: soft),
              ],
            ),
            if (protein != null) ...[
              const SizedBox(height: 8),
              FillBar(value: (eaten.proteinG.value ?? 0) / protein),
            ],
            const SizedBox(height: 16),
          ],
          if (large)
            for (final (i, c) in three.indexed) ...[if (i > 0) const SizedBox(height: 10), c]
          else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (i, c) in three.indexed) ...[
                  if (i > 0) const SizedBox(width: 18),
                  Expanded(child: c),
                ],
              ],
            ),
          if (missing > 0) ...[const SizedBox(height: 12), Text(_unknown(missing, lead), style: t.bodySmall)],
        ],
      ),
    );
  }

  static String _unknown(int n, Nutrient of) => n == 1
      ? '1 food has no ${of.label.toLowerCase()} value, so it is not counted'
      : '$n foods have no ${of.label.toLowerCase()} value, so they are not counted';
}

class _MealRow extends StatelessWidget {
  const _MealRow({
    required this.slot,
    required this.entries,
    required this.energy,
    required this.last,
    required this.onOpen,
    required this.onAdd,
  });
  final MealSlot slot;
  final List<MealEntry> entries;
  final bool energy, last;
  final VoidCallback onOpen, onAdd;

  @override
  Widget build(BuildContext context) {
    if (entries.isEmpty) {
      return LineRow(
        title: slot.name,
        sub: 'Nothing yet',
        strong: true,
        last: last,
        trail: AppIcon(AppGlyph.plus, size: 20, color: context.pal.inkSoft),
        semanticLabel: '${slot.name}. Nothing yet. Add food',
        onTap: onAdd,
      );
    }
    final planned = entries.where((e) => e.status == MealStatus.planned).length;
    final inputs = entries.map((e) => e.input);
    // A plan shows what it would add; a started meal shows what was eaten.
    final sum = planned == entries.length ? plannedTotalsOf(inputs) : totalsOf(inputs);
    final v = energy ? sum.energyKcal.value : sum.proteinG.value;
    final value = v == null ? null : '${_whole(v)}${energy ? '' : ' g'}';
    final sub =
        foodList(entries) +
        (planned == 0
            ? ''
            : planned == entries.length
            ? ', planned'
            : ', $planned planned');
    return LineRow(
      title: slot.name,
      sub: sub,
      value: value,
      strong: true,
      last: last,
      semanticLabel: [slot.name, sub, if (value != null) '$value${energy ? ' kcal' : ' protein'}'].join('. '),
      onTap: onOpen,
    );
  }
}
