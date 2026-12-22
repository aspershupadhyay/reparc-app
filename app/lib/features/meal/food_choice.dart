import '../../core/format.dart';
import '../../data/database.dart';
import '../../data/meal_repository.dart';
import '../../data/models.dart';
import '../../domain/meal_plan.dart';
import '../../domain/nutrition.dart';
import 'food_art.dart';

/// How much one portion of a food is, in the unit it is saved in.
class FoodSize {
  const FoodSize(this.label, this.amount, this.unit, {this.inBase});

  /// A dial that counts grams or millilitres.
  const FoodSize.weighed(this.unit) : label = null, amount = 1, inBase = 1;

  /// "1 katori". Null when the food is weighed.
  final String? label;
  final double amount;
  final String unit;

  /// One portion in the food's own weight unit, when it is known.
  final double? inBase;

  bool get weighed => label == null;

  /// "1 portion is 1 katori, 150 g".
  String get line {
    if (label == null) return unit == 'ml' ? 'Measured in millilitres' : 'Weighed in grams';
    final known = RegExp(r'\d\s?(g|ml)\b').hasMatch(label!);
    return '1 portion is $label${known || unit == 'serving' ? '' : ', ${fmtNum(amount)} $unit'}';
  }

  @override
  bool operator ==(Object other) =>
      other is FoodSize && other.label == label && other.amount == amount && other.unit == unit;

  @override
  int get hashCode => Object.hash(label, amount, unit);
}

/// A food to add or to change: its values, the sizes it comes in, and how
/// much of it. The values stay as the source gave them; only the amount
/// changes.
class FoodChoice {
  const FoodChoice({required this.values, required this.sizes, this.size = 0, this.n = 1, this.foodId, this.itemId});

  /// A food from the app's list: values per 100 g.
  factory FoodChoice.item(FoodItem f) => FoodChoice(
    itemId: f.id,
    values: itemValues(f),
    sizes: [
      for (final p in f.allPortions) FoodSize(p.label, p.grams, 'g', inBase: p.grams),
      _grams,
    ],
  );

  /// A food the user saved.
  factory FoodChoice.own(Food f) => FoodChoice(
    foodId: f.id,
    values: FoodValues.fromFood(f),
    sizes: _ownSizes(f.servingAmount, f.servingUnit, 'serving'),
  );

  /// A food that was logged, with the amount it was logged in. [item] is the
  /// same food in the app's list, when it came from there.
  factory FoodChoice.entry(MealEntry e, FoodItem? item) {
    final unit = e.amountUnit ?? 'serving', amount = e.amount ?? 1;
    final sizes = item != null && unit == 'g'
        ? FoodChoice.item(item).sizes
        : _ownSizes(e.servingAmount, e.servingUnit, unit);
    // The first size that gives a round number of portions.
    var at = -1;
    for (final (i, s) in sizes.indexed) {
      if (at >= 0 || s.unit != unit || s.weighed) continue;
      final n = amount / s.amount;
      if (unit == 'serving' || (n >= 0.1 && (_near(n * 4) || _near(n * 10)))) at = i;
    }
    if (at < 0) at = sizes.indexWhere((s) => s.weighed && s.unit == unit);
    if (at < 0) {
      return FoodChoice(
        foodId: e.foodId,
        itemId: item?.id,
        values: FoodValues.fromEntry(e),
        sizes: [FoodSize(fmtWithUnit(amount, unit, maxDecimals: 2), amount, unit)],
      );
    }
    return FoodChoice(
      foodId: e.foodId,
      itemId: item?.id,
      values: FoodValues.fromEntry(e),
      sizes: sizes,
      size: at,
      n: _tidy(amount / sizes[at].amount),
    );
  }

  final FoodValues values;
  final List<FoodSize> sizes;
  final int size;
  final double n;

  /// The user's saved food, and the food in the app's list.
  final String? foodId, itemId;

  FoodSize get at => sizes[size];
  double get amount => _tidy(n * at.amount);
  String get unit => at.unit;
  String get art => foodArtOf(values.name, id: itemId);

  /// "1.5 × 1 katori" or "187 g".
  String get howMuch => at.weighed ? '${fmtNum(n)} ${at.unit}' : '${fmtNum(n, maxDecimals: 2)} × ${at.label}';

  FoodChoice times(double n) =>
      FoodChoice(values: values, sizes: sizes, size: size, n: n, foodId: foodId, itemId: itemId);

  /// The next way to measure it. The amount stays the same between a portion
  /// and grams, and the count stays between two portion sizes.
  FoodChoice nextSize() {
    final next = (size + 1) % sizes.length, to = sizes[next];
    var count = n;
    if (to.weighed) {
      count = (n * (at.inBase ?? 1) * 10).round() / 10;
    } else if (at.weighed && to.inBase != null) {
      count = _tidy(n / to.inBase!);
    }
    return FoodChoice(
      values: values,
      sizes: sizes,
      size: next,
      n: count < 0.1 ? 0.1 : count,
      foodId: foodId,
      itemId: itemId,
    );
  }

  EntryNutrients get eaten => NutritionInput(
    servingAmount: values.servingAmount,
    servingUnit: values.servingUnit,
    amount: amount,
    amountUnit: unit,
    energyKcal: values.energyKcal,
    proteinG: values.proteinG,
    carbsG: values.carbsG,
    fatG: values.fatG,
    fiberG: values.fiberG,
    sugarG: values.sugarG,
    sodiumMg: values.sodiumMg,
    isEstimate: values.isEstimate,
    status: MealStatus.eaten,
  ).eaten;
}

const _grams = FoodSize.weighed('g');

List<FoodSize> _ownSizes(double? serving, String? servingUnit, String unit) {
  final known = serving != null && serving > 0 && servingUnit != null;
  final label = known ? fmtWithUnit(serving, servingUnit, maxDecimals: 2) : '1 serving';
  final weighed = known && (servingUnit == 'g' || servingUnit == 'ml');
  if (!known || unit == 'serving') {
    return [
      FoodSize(label, 1, 'serving', inBase: known ? serving : null),
      if (weighed) FoodSize.weighed(servingUnit),
    ];
  }
  // The app cannot turn a cup into grams without guessing.
  if (servingUnit != unit) return const [];
  return [FoodSize(label, serving, unit, inBase: serving), if (weighed) FoodSize.weighed(unit)];
}

bool _near(double v) => (v - v.roundToDouble()).abs() < 0.001;
double _tidy(double v) => double.parse(v.toStringAsFixed(3));

/// The values of a food from the app's list, per 100 g, with its source.
FoodValues itemValues(FoodItem f, {String? note}) => FoodValues(
  name: f.name,
  servingAmount: 100,
  servingUnit: 'g',
  energyKcal: f.per100g['kcal'],
  proteinG: f.per100g['protein'],
  carbsG: f.per100g['carbs'],
  fatG: f.per100g['fat'],
  fiberG: f.per100g['fiber'],
  sugarG: f.per100g['sugar'],
  sodiumMg: f.per100g['sodium'],
  isEstimate: f.estimate,
  source: f.source,
  note: note,
);

/// The list food an entry came from: the same name and the same source.
FoodItem? itemOf(FoodLibrary? lib, MealEntry e) {
  if (lib == null || e.source == sourceManual) return null;
  for (final f in lib.foods) {
    if (f.name == e.name) return f.source == e.source ? f : null;
  }
  return null;
}

/// A list name without its details: "Dal (tadka / plain)" is "Dal". Names
/// the user typed stay as they are.
String shortFood(MealEntry e) => e.source == sourceManual ? e.name : shortName(e.name);

String shortName(String name) {
  final cut = name.indexOf(RegExp(r'\s*[,(/]'));
  return cut < 2 ? name : name.substring(0, cut);
}

/// "Omelette, bread and milk".
String foodList(Iterable<MealEntry> entries) {
  final names = <String>{for (final e in entries) e.source == sourceManual ? e.name : shortFood(e).toLowerCase()}
      .toList();
  if (names.isEmpty) return '';
  final text = names.length == 1 ? names.single : '${names.sublist(0, names.length - 1).join(', ')} and ${names.last}';
  return text[0].toUpperCase() + text.substring(1);
}
