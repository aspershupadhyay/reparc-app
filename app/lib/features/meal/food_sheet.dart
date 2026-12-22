import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/chalk.dart';
import '../../core/clock.dart';
import '../../core/dates.dart';
import '../../core/dial.dart';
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
import '../../domain/meal_plan.dart';
import '../../domain/nutrition.dart';
import '../../domain/targets.dart';
import '../analytics/insight_data.dart' show todayProvider;
import 'food_art.dart';
import 'food_choice.dart';
import 'food_form.dart';

/// What the person did in the sheet: [added] a food, or asked to take
/// [remove] off the plate.
typedef FoodResult = ({bool added, MealEntry? remove});

/// Opens the list of foods, to add one to [slotId]. Without a meal it picks
/// the one nearest to the time of day.
Future<FoodResult?> showFoodSheet(BuildContext context, {required String day, String? slotId}) =>
    _open(context, _FoodSheet(day: day, slotId: slotId, start: _View.find));

/// Opens one food that is on the plate.
Future<FoodResult?> showPortionSheet(BuildContext context, {required MealEntry entry}) =>
    _open(context, _FoodSheet(day: entry.day, slotId: entry.slotId, start: _View.portion, entry: entry));

/// Opens one meal of the day: its foods, and a button to add one.
Future<FoodResult?> showMealSheet(BuildContext context, {required String day, required MealSlot slot}) =>
    _open(context, _FoodSheet(day: day, slotId: slot.id, slot: slot, start: _View.meal));

Future<FoodResult?> _open(BuildContext context, Widget sheet) => showAppSheet<FoodResult>(context, (_) => sheet);

enum _View { meal, find, portion, form }

class _FoodSheet extends ConsumerStatefulWidget {
  const _FoodSheet({required this.day, required this.start, this.slotId, this.slot, this.entry});
  final String day;
  final _View start;
  final String? slotId;
  final MealSlot? slot;
  final MealEntry? entry;

  @override
  ConsumerState<_FoodSheet> createState() => _FoodSheetState();
}

class _FoodSheetState extends ConsumerState<_FoodSheet> {
  late _View _view = widget.start;
  late String? _slotId = widget.slotId;
  late MealEntry? _entry = widget.entry;
  FoodChoice? _choice;

  /// Typed in the search before the person chose to enter a food.
  String _name = '';

  void _go(_View view) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _view = view);
  }

  void _done({bool added = false, MealEntry? remove}) => Navigator.pop(context, (added: added, remove: remove));

  @override
  Widget build(BuildContext context) {
    final slots = ref.watch(mealSlotsProvider).value ?? const <MealSlot>[];
    _slotId ??= _nearest(slots, ref.read(clockProvider)());
    final slot = [...slots, ?widget.slot].where((s) => s.id == _slotId).firstOrNull;
    if (_entry case final e? when _choice == null) {
      // The list tells the sizes a food comes in, so wait for it.
      final lib = ref.watch(foodLibraryProvider);
      if (lib.isLoading && !lib.hasValue) return const SizedBox(height: 420);
      _choice = FoodChoice.entry(e, itemOf(lib.value, e));
    }
    final view = switch (_view) {
      _View.meal => _MealFoods(
        day: widget.day,
        slot: slot!,
        onFood: (e) {
          _entry = e;
          _choice = null;
          _go(_View.portion);
        },
        onAdd: () => _go(_View.find),
      ),
      _View.find => _FindFood(
        slot: slot,
        onPick: (c) {
          _choice = c;
          _go(_View.portion);
        },
        onForm: (name) {
          _name = name;
          _go(_View.form);
        },
      ),
      _View.portion => _Portion(
        day: widget.day,
        entry: _entry,
        choice: _choice!,
        slots: slots,
        slotId: _slotId,
        onDone: () => _done(added: _entry == null),
        onRemove: () => _done(remove: _entry),
        onDetails: (c, slotId) {
          _choice = c;
          _slotId = slotId;
          _go(_View.form);
        },
      ),
      _View.form => FoodForm(
        day: widget.day,
        entry: _entry,
        choice: _choice,
        name: _name,
        slots: slots,
        slotId: _slotId,
        onDone: () => _done(added: _entry == null),
      ),
    };
    return AnimatedSize(
      // A duration of zero is not allowed.
      duration: reduceMotion(context) ? const Duration(milliseconds: 1) : Motion.page,
      curve: Motion.glide,
      alignment: Alignment.topCenter,
      child: _view == widget.start ? view : _SlideIn(key: ValueKey(_view), child: view),
    );
  }
}

/// The meal whose usual time is nearest to [now].
String? _nearest(List<MealSlot> slots, DateTime now) {
  if (slots.isEmpty) return null;
  final m = now.hour * 60 + now.minute;
  final timed = slots.where((s) => s.usualMinute != null).toList()
    ..sort((a, b) => (a.usualMinute! - m).abs().compareTo((b.usualMinute! - m).abs()));
  return (timed.firstOrNull ?? slots.first).id;
}

/// The next step of the sheet comes in from the right.
class _SlideIn extends StatelessWidget {
  const _SlideIn({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: reduceMotion(context) ? 1 : 0, end: 1),
    duration: motionOf(context, Motion.page),
    curve: Motion.glide,
    child: child,
    builder: (context, v, child) => Opacity(
      opacity: v.clamp(0, 1),
      child: Transform.translate(offset: Offset(40 * (1 - v), 0), child: child),
    ),
  );
}

/// "120 kcal", or the protein when energy is hidden. Null when the food has
/// no value: it is not zero.
String? _worth(EntryNutrients v, {required bool energy, bool long = true}) {
  final x = energy ? v.energyKcal : v.proteinG;
  return x == null ? null : '${fmtNum(x, maxDecimals: 0)} ${energy ? 'kcal' : (long ? 'g protein' : 'g')}';
}

// ---------------------------------------------------------------------- Meal

class _MealFoods extends ConsumerWidget {
  const _MealFoods({required this.day, required this.slot, required this.onFood, required this.onAdd});
  final String day;
  final MealSlot slot;
  final ValueChanged<MealEntry> onFood;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lib = ref.watch(foodLibraryProvider).value;
    final energy = ref.watch(currentSettingsProvider.select((s) => s.showEnergy));
    final entries = [
      for (final e in ref.watch(mealDayProvider(day)).value ?? const <MealEntry>[])
        if (e.slotId == slot.id) e,
    ];
    return SheetBody(
      title: slot.name,
      children: [
        for (final (i, e) in entries.indexed)
          Builder(
            builder: (context) {
              final c = FoodChoice.entry(e, itemOf(lib, e));
              return LineRow(
                lead: FoodPicture(c.art),
                title: e.name,
                sub: [
                  c.howMuch,
                  if (e.isEstimate) 'estimate',
                  if (e.status == MealStatus.planned) 'planned',
                ].join(', '),
                value: _worth(e.input.eaten, energy: energy, long: false),
                last: i == entries.length - 1,
                onTap: () => onFood(e),
              );
            },
          ),
        const SizedBox(height: 18),
        if (!slot.archived)
          FilledButton.icon(
            onPressed: onAdd,
            icon: const AppIcon(AppGlyph.plus, size: 20),
            label: Text('Add to ${slot.name.toLowerCase()}'),
          ),
      ],
    );
  }
}

// ---------------------------------------------------------------------- Find

class _FindFood extends ConsumerStatefulWidget {
  const _FindFood({required this.slot, required this.onPick, required this.onForm});
  final MealSlot? slot;
  final ValueChanged<FoodChoice> onPick;
  final ValueChanged<String> onForm;

  @override
  ConsumerState<_FindFood> createState() => _FindFoodState();
}

class _FindFoodState extends ConsumerState<_FindFood> {
  final _text = TextEditingController();
  final _scroll = ScrollController();

  @override
  void dispose() {
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _typed(String _) {
    setState(() {});
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final settings = ref.watch(currentSettingsProvider);
    final today = ref.watch(todayProvider);
    final logged = ref.watch(mealRangeProvider((dayKey(addDays(today, -13)), dayKey(today)))).value;
    final before = ref.watch(recentFoodsProvider).value;
    final own = ref.watch(foodsProvider).value;
    final lib = ref.watch(foodLibraryProvider);
    if (logged == null || before == null || own == null || (lib.isLoading && !lib.hasValue)) {
      return SizedBox(height: _height(context));
    }
    final q = _text.text.trim();
    final country = ref.watch(foodCountryProvider), diet = settings.profile.diet;
    final rows = <Object>[];
    if (q.isEmpty) {
      // Two weeks without a record: the last foods, whenever they were.
      final often = oftenEaten(logged.isEmpty ? before : logged);
      final seen = {for (final e in often) e.name.toLowerCase()};
      final mine = [
        for (final f in own)
          if (seen.add(f.name.toLowerCase())) f,
      ];
      final all = [
        for (final f in foodsFor(lib.value, country: country, diet: diet))
          if (!seen.contains(f.name.toLowerCase())) f,
      ];
      if (often.isNotEmpty) rows.addAll(['You eat these often', for (final e in often) (e, itemOf(lib.value, e))]);
      if (mine.isNotEmpty) rows.addAll(['Your foods', ...mine]);
      if (all.isNotEmpty) rows.addAll([if (rows.isNotEmpty) 'All foods', ...all]);
    } else {
      final low = q.toLowerCase();
      rows
        ..addAll(own.where((f) => '${f.name} ${f.brand ?? ''}'.toLowerCase().contains(low)))
        ..addAll(lib.value?.search(q, country: country, diet: diet, limit: 40) ?? const []);
      if (rows.isEmpty) rows.add(const _Nothing());
      rows.add(const _Enter());
    }

    return SizedBox(
      height: _height(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.gutter, 2, Space.gutter, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    widget.slot == null ? 'Add food' : 'Add to ${widget.slot!.name.toLowerCase()}',
                    style: t.titleLarge,
                  ),
                ),
                const SizedBox(height: 10),
                FindField(
                  controller: _text,
                  hint: 'Search foods',
                  onChanged: _typed,
                  trailing: IconButton(
                    tooltip: 'Enter a food yourself',
                    onPressed: () => widget.onForm(''),
                    icon: AppIcon(AppGlyph.plus, size: 20, color: context.pal.inkSoft),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView.builder(
              controller: _scroll,
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: EdgeInsets.fromLTRB(
                Space.gutter,
                0,
                Space.gutter,
                math.max(26, MediaQuery.paddingOf(context).bottom + Space.s),
              ),
              itemCount: rows.length,
              itemBuilder: (context, i) => _row(context, rows, i, energy: settings.showEnergy),
            ),
          ),
        ],
      ),
    );
  }

  double _height(BuildContext context) => MediaQuery.sizeOf(context).height * 0.92 - 28;

  Widget _row(BuildContext context, List<Object> rows, int i, {required bool energy}) {
    final t = Theme.of(context).textTheme;
    final last = i == rows.length - 1;
    Widget food(FoodChoice c, {String? brand}) {
      // The value of one portion; the dial starts at the amount used last.
      final one = c.times(c.at.weighed ? c.n : 1);
      return LineRow(
        lead: FoodPicture(c.art),
        title: c.values.name,
        sub: [
          ?brand,
          one.at.weighed ? one.howMuch : one.at.label!,
          if (c.values.isEstimate) 'estimate',
        ].join(', '),
        value: _worth(one.eaten, energy: energy),
        last: last,
        onTap: () => widget.onPick(c),
      );
    }

    return switch (rows[i]) {
      final String title => Padding(
        padding: EdgeInsets.only(top: i == 0 ? 16 : 26, bottom: 2),
        child: Semantics(header: true, child: Text(title, style: t.titleMedium)),
      ),
      (final MealEntry e, final FoodItem? item) => food(FoodChoice.entry(e, item), brand: e.brand),
      final Food f => food(FoodChoice.own(f), brand: f.brand),
      final FoodItem f => food(FoodChoice.item(f)),
      _Nothing() => Padding(
        padding: const EdgeInsets.symmetric(vertical: 18),
        child: Text(
          'No food called “${_text.text.trim()}” in the list.',
          style: t.bodyLarge?.copyWith(color: context.pal.inkSoft),
        ),
      ),
      _ => LineRow(
        lead: SizedBox.square(
          dimension: 44,
          child: Center(child: AppIcon(AppGlyph.plus, size: 20, color: context.pal.inkSoft)),
        ),
        title: 'Can\'t find it? Enter it yourself',
        last: true,
        onTap: () => widget.onForm(_text.text.trim()),
      ),
    };
  }
}

class _Nothing {
  const _Nothing();
}

class _Enter {
  const _Enter();
}

/// The foods in [entries] by how often they were logged, each as it was
/// logged last.
List<MealEntry> oftenEaten(List<MealEntry> entries, {int most = 6}) {
  final by = <String, (int, MealEntry)>{};
  for (final e in entries) {
    final key = '${e.name.toLowerCase()}|${(e.brand ?? '').toLowerCase()}', was = by[key];
    final newer = was == null || !e.createdAt.isBefore(was.$2.createdAt);
    by[key] = ((was?.$1 ?? 0) + 1, newer ? e : was.$2);
  }
  final list = by.values.toList()
    ..sort((a, b) => a.$1 != b.$1 ? b.$1 - a.$1 : b.$2.createdAt.compareTo(a.$2.createdAt));
  return [for (final x in list.take(most)) x.$2];
}

/// The whole list for a diet: the country's foods, then the foods common
/// everywhere, then the others.
List<FoodItem> foodsFor(FoodLibrary? lib, {String? country, Diet? diet}) {
  if (lib == null) return const [];
  final ranks = <List<FoodItem>>[[], [], []];
  for (final f in lib.foods) {
    if (diet != null && !diet.allows(f.diet)) continue;
    ranks[f.countries.isEmpty ? 1 : (country != null && f.countries.contains(country) ? 0 : 2)].add(f);
  }
  return [for (final r in ranks) ...r];
}

// ------------------------------------------------------------------- Portion

/// How much of one food. The picture grows with it.
class _Portion extends ConsumerStatefulWidget {
  const _Portion({
    required this.day,
    required this.entry,
    required this.choice,
    required this.slots,
    required this.slotId,
    required this.onDone,
    required this.onRemove,
    required this.onDetails,
  });
  final String day;
  final MealEntry? entry;
  final FoodChoice choice;
  final List<MealSlot> slots;
  final String? slotId;
  final VoidCallback onDone, onRemove;
  final void Function(FoodChoice choice, String? slotId) onDetails;

  @override
  ConsumerState<_Portion> createState() => _PortionState();
}

class _PortionState extends ConsumerState<_Portion> {
  late FoodChoice _c = widget.choice;
  late String? _slotId = widget.slotId;
  bool _saving = false;
  String? _error;

  /// A food for a day to come is a plan. It is eaten once the day is here.
  late final bool _future = widget.day.compareTo(dayKey(dayOf(ref.read(clockProvider)()))) > 0;
  bool get _planned => widget.entry?.status == MealStatus.planned;

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    final repo = ref.read(mealRepoProvider), e = widget.entry;
    try {
      if (e == null) {
        await repo.addEntry(
          day: widget.day,
          slotId: _slotId!,
          food: _c.values,
          amount: _c.amount,
          amountUnit: _c.unit,
          status: _future ? MealStatus.planned : MealStatus.eaten,
          foodId: _c.foodId,
        );
      } else {
        await repo.together(() async {
          await repo.updateEntry(
            e.id,
            slotId: _slotId!,
            food: _c.values,
            amount: _c.amount,
            amountUnit: _c.unit,
          );
          if (_planned && !_future) await repo.setStatus(e.id, MealStatus.eaten);
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Not saved. Try again.';
        });
      }
      return;
    }
    unawaited(HapticFeedback.lightImpact());
    if (mounted) widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme, p = context.pal;
    final energy = ref.watch(currentSettingsProvider.select((s) => s.showEnergy));
    final v = _c.eaten, weighed = _c.at.weighed, unit = _c.unit;
    final slot = widget.slots.where((s) => s.id == _slotId).firstOrNull;
    // Weighed food is drawn at the size its weight has in portions.
    final base = _c.sizes.firstWhere((s) => !s.weighed, orElse: () => _c.at).inBase;
    final portions = weighed && base != null && base > 0 ? _c.n / base : _c.n;
    final numbers = [
      if (energy) (v.energyKcal, 'kcal'),
      (v.proteinG, 'g protein'),
      (v.carbsG, 'g carbs'),
      if (!energy) (v.fatG, 'g fat'),
    ];
    final line = Text(_c.at.line, textAlign: TextAlign.center, style: t.bodySmall);
    return SheetBody(
      children: [
        SizedBox(
          height: 168,
          child: Center(
            child: AnimatedScale(
              scale: math.min(1.1, 0.55 + 0.32 * math.sqrt(portions)),
              duration: motionOf(context, Motion.expanded),
              curve: Motion.glide,
              child: FoodPicture(_c.art, size: 150),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Semantics(
          header: true,
          child: Text(_c.values.name, textAlign: TextAlign.center, style: t.titleLarge),
        ),
        if (_c.sizes.length < 2)
          line
        else
          // Tap the line to measure it another way: another size, or grams.
          Pressable(
            onTap: () => setState(() => _c = _c.nextSize()),
            label: '${_c.at.line}. Change how it is measured',
            scale: 1,
            dim: 0.55,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Flexible(child: line),
                const SizedBox(width: 4),
                AppIcon(AppGlyph.swap, size: 14, color: p.inkSoft),
              ],
            ),
          ),
        const SizedBox(height: 10),
        StepDial(
          key: ValueKey(_c.at),
          label: weighed ? (unit == 'ml' ? 'Millilitres' : 'Grams') : 'Portions',
          value: _c.n,
          start: _c.n,
          stops: weighed ? _weights : _counts,
          min: weighed ? 1 : 0.1,
          max: weighed ? 5000 : 30,
          spacing: 70,
          format: (x) => fmtNum(x, maxDecimals: weighed ? 1 : 2),
          speak: (x) => weighed ? speakWithUnit(x, unit) : '${fmtNum(x, maxDecimals: 2)} portion${x == 1 ? '' : 's'}',
          onChanged: (x) => setState(() => _c = _c.times(x)),
          onSettled: (x) => setState(() => _c = _c.times(x)),
        ),
        const SizedBox(height: 16),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (i, (value, label)) in numbers.indexed) ...[
              if (i > 0) const SizedBox(width: 18),
              Expanded(
                child: MergeSemantics(
                  child: Column(
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Roll(
                          value == null ? missingText : fmtNum(value, maxDecimals: 0),
                          style: t.headlineSmall!.tabular,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(label, textAlign: TextAlign.center, style: t.bodySmall),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 20),
        MealPicker(slots: widget.slots, selected: _slotId, onChanged: (id) => setState(() => _slotId = id)),
        if (_error != null) ...[
          const SizedBox(height: Space.m),
          Semantics(
            liveRegion: true,
            child: Text(
              _error!,
              textAlign: TextAlign.center,
              style: t.bodyMedium?.copyWith(color: p.error),
            ),
          ),
        ],
        const SizedBox(height: 16),
        _Buttons(
          remove: widget.entry == null ? null : widget.onRemove,
          save: _saving || _slotId == null ? null : _save,
          label: widget.entry == null
              ? 'Add to ${slot?.name.toLowerCase() ?? 'the day'}'
              : (_planned && !_future ? 'I ate this' : 'Save'),
        ),
        const SizedBox(height: 4),
        Center(
          child: Pressable(
            onTap: () => widget.onDetails(_c, _slotId),
            scale: 1,
            dim: 0.55,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: minTarget),
              child: Center(
                widthFactor: 1,
                child: Text(
                  '${_from(_c.values)}. Details',
                  textAlign: TextAlign.center,
                  style: t.bodySmall,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  static String _from(FoodValues v) => v.isEstimate
      ? 'Estimated values'
      : v.source == sourceManual
      ? 'Your own values'
      : v.source.startsWith('USDA')
      ? 'Values from USDA'
      : 'Values from ${v.source}';
}

const _counts = <double>[.25, .5, .75, 1, 1.5, 2, 2.5, 3, 4, 5, 6, 8, 10];
final _weights = <double>[
  for (var g = 5; g < 100; g += 5) g.toDouble(),
  for (var g = 100; g < 500; g += 10) g.toDouble(),
  for (var g = 500; g <= 1500; g += 50) g.toDouble(),
];

class _Buttons extends StatelessWidget {
  const _Buttons({required this.remove, required this.save, required this.label});
  final VoidCallback? remove, save;
  final String label;

  @override
  Widget build(BuildContext context) {
    final main = FilledButton(
      onPressed: save,
      child: Text(label, textAlign: TextAlign.center),
    );
    if (remove == null) return main;
    final quiet = OutlinedButton(
      onPressed: remove,
      style: OutlinedButton.styleFrom(minimumSize: const Size(minTarget, 56)),
      child: const Text('Remove'),
    );
    if (MediaQuery.textScalerOf(context).scale(10) > 14) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [main, const SizedBox(height: 10), quiet],
      );
    }
    return Row(
      children: [
        quiet,
        const SizedBox(width: 10),
        Expanded(child: main),
      ],
    );
  }
}
