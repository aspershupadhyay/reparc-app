import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/chalk.dart';
import '../../core/clock.dart';
import '../../core/dates.dart';
import '../../core/format.dart';
import '../../core/palette.dart';
import '../../core/tokens.dart';
import '../../core/widgets.dart';
import '../../data/database.dart';
import '../../data/meal_repository.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../domain/nutrition.dart';
import 'food_choice.dart';

const _servingUnits = ['g', 'ml', 'oz', 'piece', 'cup', 'tbsp', 'tsp'];

/// Every value of one food: to enter a food that is not in the list, and to
/// see or correct the values of one that is (handbook 5.2).
class FoodForm extends ConsumerStatefulWidget {
  const FoodForm({
    super.key,
    required this.day,
    required this.entry,
    required this.choice,
    required this.name,
    required this.slots,
    required this.slotId,
    required this.onDone,
  });
  final String day;

  /// The food on the plate that is changed. Null adds a new one.
  final MealEntry? entry;
  final FoodChoice? choice;

  /// A name to start with.
  final String name;
  final List<MealSlot> slots;
  final String? slotId;
  final VoidCallback onDone;

  @override
  ConsumerState<FoodForm> createState() => _FoodFormState();
}

class _FoodFormState extends ConsumerState<FoodForm> {
  late final FoodValues? _was = widget.choice?.values;
  late String? _slotId = widget.slotId;
  late final _name = TextEditingController(text: _was?.name ?? widget.name);
  late final _brand = TextEditingController(text: _was?.brand ?? '');
  late final _serving = TextEditingController(text: _n(_was?.servingAmount));
  late String _servingUnit = _was?.servingUnit ?? 'g';
  late final _values = {
    for (final x in Nutrient.values) x: TextEditingController(text: _n(_was == null ? null : _of(_was, x))),
  };
  late final _amount = TextEditingController(text: _n(widget.choice?.amount ?? 1));
  late String _amountUnit = widget.choice?.unit ?? 'serving';
  late bool _estimate = _was?.isEstimate ?? false;
  late MealStatus _status = widget.entry?.status ?? _usual();
  bool _keep = false;
  bool _saving = false;
  String? _error;

  static String _n(double? v) => v == null ? '' : fmtNum(v, maxDecimals: 3).replaceAll(',', '');

  static double? _of(FoodValues v, Nutrient n) => switch (n) {
    Nutrient.energy => v.energyKcal,
    Nutrient.protein => v.proteinG,
    Nutrient.carbs => v.carbsG,
    Nutrient.fat => v.fatG,
    Nutrient.fiber => v.fiberG,
    Nutrient.sugar => v.sugarG,
    Nutrient.sodium => v.sodiumMg,
  };

  MealStatus _usual() =>
      widget.day.compareTo(dayKey(dayOf(ref.read(clockProvider)()))) > 0 ? MealStatus.planned : MealStatus.eaten;

  @override
  void dispose() {
    for (final c in [_name, _brand, _serving, _amount, ..._values.values]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Reads an optional number that is not negative. Throws on bad input.
  double? _opt(TextEditingController c, String label) {
    final v = parseDecimal(c.text);
    if (v != null && (v.isNaN || v < 0)) throw FormatException('$label must be a number of 0 or more.');
    return v;
  }

  FoodValues _read() {
    double? x(Nutrient n) => _opt(_values[n]!, n.label);
    final v = FoodValues(
      name: _name.text,
      brand: _brand.text,
      servingAmount: _opt(_serving, 'Serving size'),
      servingUnit: _serving.text.trim().isEmpty ? null : _servingUnit,
      energyKcal: x(Nutrient.energy),
      proteinG: x(Nutrient.protein),
      carbsG: x(Nutrient.carbs),
      fatG: x(Nutrient.fat),
      fiberG: x(Nutrient.fiber),
      sugarG: x(Nutrient.sugar),
      sodiumMg: x(Nutrient.sodium),
      isEstimate: _estimate,
      note: _was?.note,
    );
    final was = _was;
    // Values the person changed are theirs, not the source's.
    final same =
        was != null &&
        _n(was.servingAmount) == _n(v.servingAmount) &&
        was.servingUnit == v.servingUnit &&
        Nutrient.values.every((n) => _n(_of(was, n)) == _n(_of(v, n)));
    return FoodValues(
      name: v.name,
      brand: v.brand,
      servingAmount: v.servingAmount,
      servingUnit: v.servingUnit,
      energyKcal: v.energyKcal,
      proteinG: v.proteinG,
      carbsG: v.carbsG,
      fatG: v.fatG,
      fiberG: v.fiberG,
      sugarG: v.sugarG,
      sodiumMg: v.sodiumMg,
      isEstimate: v.isEstimate,
      note: v.note,
      source: same ? was.source : sourceManual,
    );
  }

  Future<void> _save() async {
    final FoodValues v;
    final double? amount;
    try {
      if (_name.text.trim().isEmpty) throw const FormatException('Enter a food name.');
      if (_slotId == null) throw const FormatException('Choose a meal.');
      v = _read();
      amount = _opt(_amount, 'Amount');
      if (amount == null || amount == 0) throw const FormatException('Enter the amount.');
    } on FormatException catch (e) {
      setState(() => _error = e.message);
      return;
    }
    setState(() {
      _error = null;
      _saving = true;
    });
    final repo = ref.read(mealRepoProvider), e = widget.entry;
    try {
      await repo.together(() async {
        final foodId = _keep ? await repo.saveFood(v) : widget.choice?.foodId;
        if (e == null) {
          await repo.addEntry(
            day: widget.day,
            slotId: _slotId!,
            food: v,
            amount: amount!,
            amountUnit: _amountUnit,
            status: _status,
            foodId: foodId,
          );
        } else {
          await repo.updateEntry(e.id, slotId: _slotId!, food: v, amount: amount!, amountUnit: _amountUnit);
          if (e.status != _status) await repo.setStatus(e.id, _status);
        }
      });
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

  /// What the amount comes to, in one sentence.
  String _sum() {
    try {
      final v = _read(), amount = _opt(_amount, 'Amount');
      if (amount == null) return 'Enter the amount to see the values for what you ate.';
      if (Nutrient.values.every((n) => _of(v, n) == null)) {
        return 'No nutrition values entered. The food is still saved.';
      }
      final f = servingFactor(
        servingAmount: v.servingAmount,
        servingUnit: v.servingUnit,
        amount: amount,
        amountUnit: _amountUnit,
      );
      if (f == null) {
        return 'Cannot calculate values: the amount unit does not match the serving. '
            'Use "serving" or the serving unit ($_servingUnit).';
      }
      final parts = [
        for (final n in Nutrient.values)
          if (_of(v, n) case final x?)
            n == Nutrient.energy
                ? '${fmtNum(x * f, maxDecimals: 0)} kcal'
                : '${n.label.toLowerCase()} ${fmtWithUnit(x * f, n.unit, maxDecimals: n == Nutrient.sodium ? 0 : 1)}',
      ];
      return 'For this amount: ${parts.join(', ')}${v.isEstimate ? ' (estimate)' : ''}.';
    } on FormatException catch (e) {
      return e.message;
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme, p = context.pal;
    final adding = widget.entry == null;
    const gap = SizedBox(height: Space.m);
    Widget number(TextEditingController c, String label, [String? unit]) => TextField(
      controller: c,
      onChanged: (_) => setState(() {}),
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(labelText: label, suffixText: unit),
    );
    Widget of(Nutrient n) => number(_values[n]!, n.label, n.unit);
    Widget pair(Widget a, Widget b) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: a),
        const SizedBox(width: Space.m),
        Expanded(child: b),
      ],
    );
    Widget units(String label, String value, List<String> all, ValueChanged<String> onChanged) => InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        contentPadding: const EdgeInsets.symmetric(horizontal: Space.l),
      ),
      child: DropdownButton<String>(
        value: value,
        isExpanded: true,
        style: t.bodyLarge,
        icon: pickerIcon(context),
        underline: const SizedBox.shrink(),
        borderRadius: Radii.medium,
        items: [for (final u in all) DropdownMenuItem(value: u, child: Text(u))],
        onChanged: (v) => onChanged(v!),
      ),
    );
    return SheetBody(
      title: _was == null ? 'Enter a food' : 'Details',
      children: [
        TextField(
          controller: _name,
          textCapitalization: TextCapitalization.sentences,
          maxLength: 160,
          // The limit stays; the 0/160 counter is noise.
          decoration: const InputDecoration(labelText: 'Food name', counterText: ''),
        ),
        gap,
        TextField(
          controller: _brand,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Brand (optional)'),
        ),
        const SizedBox(height: 26),
        Semantics(header: true, child: Text('In one serving', style: t.titleMedium)),
        const SizedBox(height: 2),
        Text('Leave a value empty if you do not know it. Empty is not zero.', style: t.bodySmall),
        gap,
        pair(
          number(_serving, 'Serving size'),
          units(
            'Unit',
            _servingUnit,
            {..._servingUnits, _servingUnit}.toList(),
            (v) => setState(() => _servingUnit = v),
          ),
        ),
        gap,
        pair(of(Nutrient.energy), of(Nutrient.protein)),
        gap,
        pair(of(Nutrient.carbs), of(Nutrient.fat)),
        gap,
        pair(of(Nutrient.fiber), of(Nutrient.sugar)),
        gap,
        of(Nutrient.sodium),
        const SizedBox(height: Space.xs),
        SwitchRow(
          title: 'These values are estimates',
          value: _estimate,
          onChanged: (v) => setState(() => _estimate = v),
          last: true,
        ),
        const SizedBox(height: 22),
        Semantics(header: true, child: Text('How much', style: t.titleMedium)),
        const SizedBox(height: Space.s),
        pair(
          number(_amount, 'Amount'),
          units(
            'Amount unit',
            _amountUnit,
            {...Units.amountUnits, _amountUnit}.toList(),
            (v) => setState(() => _amountUnit = v),
          ),
        ),
        const SizedBox(height: 10),
        Semantics(liveRegion: true, child: Text(_sum(), style: t.bodySmall)),
        const SizedBox(height: 22),
        MealPicker(slots: widget.slots, selected: _slotId, onChanged: (id) => setState(() => _slotId = id)),
        const SizedBox(height: Space.s),
        PillTabs<MealStatus>(
          values: const [MealStatus.eaten, MealStatus.planned],
          selected: _status,
          label: (s) => s == MealStatus.eaten ? 'Ate it' : 'Plan it',
          onChanged: (s) => setState(() => _status = s),
        ),
        const SizedBox(height: Space.s),
        if (adding && widget.choice?.foodId == null)
          SwitchRow(
            title: 'Save to my foods',
            sub: 'It shows in your list next time',
            value: _keep,
            onChanged: (v) => setState(() => _keep = v),
            last: true,
          ),
        if (_was != null) ...[
          const SizedBox(height: Space.s),
          Text('Source: ${_was.source}', style: t.bodySmall),
        ],
        if (_error != null) ...[
          const SizedBox(height: Space.m),
          Semantics(
            liveRegion: true,
            child: Text(_error!, style: t.bodyMedium?.copyWith(color: p.error)),
          ),
        ],
        const SizedBox(height: Space.l),
        FilledButton(onPressed: _saving ? null : _save, child: Text(_saving ? 'Saving' : 'Save')),
      ],
    );
  }
}

/// Which meal of the day. Up to four fit one row; more, or large text, wrap.
class MealPicker extends StatelessWidget {
  const MealPicker({super.key, required this.slots, required this.selected, required this.onChanged});
  final List<MealSlot> slots;
  final String? selected;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final large = MediaQuery.textScalerOf(context).scale(10) > 12;
    if (slots.length <= 4 && !large && slots.every((s) => s.name.length <= 10)) {
      return PillTabs<String>(
        values: [for (final s in slots) s.id],
        selected: selected,
        label: (id) => slots.firstWhere((s) => s.id == id).name,
        onChanged: onChanged,
      );
    }
    return Wrap(
      spacing: Space.s,
      runSpacing: Space.s,
      children: [
        for (final s in slots) QuietButton(label: s.name, on: s.id == selected, onTap: () => onChanged(s.id)),
      ],
    );
  }
}
