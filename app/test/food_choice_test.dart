import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:reparc/data/database.dart';
import 'package:reparc/data/models.dart';
import 'package:reparc/domain/meal_plan.dart';
import 'package:reparc/domain/targets.dart';
import 'package:reparc/features/meal/dish_foods.dart';
import 'package:reparc/features/meal/food_choice.dart';
import 'package:reparc/features/meal/food_sheet.dart';
import 'package:reparc/features/meal/nutrients_screen.dart';

void main() {
  final library = FoodLibrary.parse(File('assets/foods/foods.json').readAsStringSync());
  final dal = library.byId['in-dal']!, roti = library.byId['in-roti-medium']!;

  var made = 0;
  MealEntry entry(
    String name, {
    double? amount = 1,
    String? unit = 'serving',
    double? serving,
    String? servingUnit,
    double? kcal,
    double? protein,
    String? brand,
    String source = sourceManual,
    bool estimate = false,
    MealStatus status = MealStatus.eaten,
    DateTime? at,
  }) => MealEntry(
    id: 'e${made++}',
    day: '2026-03-02',
    slotId: 'slot-lunch',
    name: name,
    brand: brand,
    servingAmount: serving,
    servingUnit: servingUnit,
    energyKcal: kcal,
    proteinG: protein,
    amount: amount,
    amountUnit: unit,
    isEstimate: estimate,
    source: source,
    status: status,
    timeZoneName: 'UTC',
    createdAt: at ?? DateTime.utc(2026, 3, 2, 12),
    updatedAt: DateTime.utc(2026, 3, 2, 12),
  );
  MealEntry listed(FoodItem f, double grams) => entry(
    f.name,
    amount: grams,
    unit: 'g',
    serving: 100,
    servingUnit: 'g',
    kcal: f.per100g['kcal'],
    source: f.source,
  );

  group('a food from the list', () {
    test('starts at one usual portion, with values for that weight', () {
      final c = FoodChoice.item(dal);
      expect((c.n, c.amount, c.unit), (1.0, 150.0, 'g'));
      expect(c.at.line, '1 portion is 1 katori, 150 g');
      expect(c.eaten.energyKcal, closeTo(dal.per100g['kcal']! * 1.5, 0.001));
      expect(c.times(2.5).amount, 375);
      expect(c.times(1.5).howMuch, '1.5 × 1 katori');
    });

    test('can be weighed: the amount stays the same', () {
      final c = FoodChoice.item(dal).times(1.5).nextSize();
      expect(c.at.weighed, isTrue);
      expect((c.n, c.amount, c.unit), (225.0, 225.0, 'g'));
      expect(c.at.line, 'Weighed in grams');
      expect(c.howMuch, '225 g');
      final back = c.times(300).nextSize();
      expect((back.at.label, back.n), ('1 katori', 2.0));
    });

    test('goes through every size it comes in, and keeps the count', () {
      var c = FoodChoice.item(roti).times(2);
      final seen = <String?>[];
      for (var i = 0; i < c.sizes.length; i++) {
        seen.add(c.at.label);
        c = c.nextSize();
      }
      expect(seen, ['1 roti (7 in)', '1 small roti', '1 large roti', null]);
      expect(c.at.label, '1 roti (7 in)');
    });

    test('every food in the list gives a usable portion', () {
      for (final f in library.foods) {
        final c = FoodChoice.item(f);
        expect(c.amount, greaterThan(0), reason: f.id);
        expect(c.eaten.energyKcal, isNotNull, reason: f.id);
        expect(c.values.source, f.source);
        expect(c.values.isEstimate, f.estimate);
      }
    });
  });

  group('a food that was logged', () {
    test('opens in the portions it was logged in', () {
      final c = FoodChoice.entry(listed(dal, 225), dal);
      expect((c.at.label, c.n), ('1 katori', 1.5));
      final small = FoodChoice.entry(listed(roti, 54), roti);
      expect((small.at.label, small.n), ('1 small roti', 2.0));
    });

    test('opens in grams when the weight is no round number of portions', () {
      final c = FoodChoice.entry(listed(dal, 187), dal);
      expect((c.at.weighed, c.n, c.howMuch), (true, 187.0, '187 g'));
    });

    test('keeps its own values and unit', () {
      final c = FoodChoice.entry(entry('Bar', amount: 2, serving: 40, servingUnit: 'g', kcal: 150), null);
      expect((c.at.label, c.n, c.amount, c.unit), ('40 g', 2.0, 2.0, 'serving'));
      expect(c.eaten.energyKcal, 300);
      expect(c.eaten.proteinG, isNull, reason: 'Unknown is not zero');
      final g = c.nextSize();
      expect((g.n, g.unit), (80.0, 'g'));
      expect(g.eaten.energyKcal, 300);
    });

    test('a unit the app cannot convert is left alone', () {
      final c = FoodChoice.entry(entry('Soup', amount: 1, unit: 'cup', serving: 100, servingUnit: 'g', kcal: 60), null);
      expect((c.sizes.length, c.amount, c.unit), (1, 1.0, 'cup'));
      expect(c.eaten.energyKcal, isNull);
    });

    test('an odd number of servings stays exact', () {
      final c = FoodChoice.entry(entry('Oats', amount: 1.11), null);
      expect((c.at.label, c.amount, c.unit), ('1 serving', 1.11, 'serving'));
    });

    test('is matched to the list by its name and its source', () {
      expect(itemOf(library, listed(dal, 100)), dal);
      expect(itemOf(library, entry(dal.name)), isNull, reason: 'The user typed this one');
      expect(itemOf(null, listed(dal, 100)), isNull);
    });
  });

  test('names are short on the page and in full words the user typed', () {
    expect(shortName('Dal (tadka / plain)'), 'Dal');
    expect(shortName('Roti / chapati'), 'Roti');
    expect(shortName('Milk, whole'), 'Milk');
    expect(foodList([listed(dal, 100), listed(roti, 40), listed(dal, 50)]), 'Dal and roti');
    expect(foodList([listed(dal, 100), entry('Mum\'s Kheer, sweet')]), 'Dal and Mum\'s Kheer, sweet');
    expect(foodList(const []), '');
    for (final f in library.foods) {
      expect(shortName(f.name).trim(), isNotEmpty, reason: f.name);
    }
  });

  test('foods eaten often come first, each as it was logged last', () {
    final list = oftenEaten([
      entry('Dal', amount: 1, at: DateTime.utc(2026, 3, 1)),
      entry('Dal', amount: 2, at: DateTime.utc(2026, 3, 2)),
      entry('Roti', at: DateTime.utc(2026, 3, 3)),
      entry('Milk', at: DateTime.utc(2026, 3, 4)),
      for (var i = 0; i < 9; i++) entry('Other $i', at: DateTime.utc(2026, 2, 1 + i)),
    ]);
    expect(list.take(3).map((e) => (e.name, e.amount)), [('Dal', 2.0), ('Milk', 1.0), ('Roti', 1.0)]);
    expect(list, hasLength(6));
  });

  test('the list puts the country first and leaves out what the diet does not allow', () {
    final all = foodsFor(library, country: 'IN', diet: Diet.vegan);
    expect(all, isNotEmpty);
    expect(all.every((f) => f.diet == 'plant'), isTrue);
    expect(all.first.countries, contains('IN'));
    final common = all.indexWhere((f) => f.countries.isEmpty);
    expect(all.skip(common).any((f) => f.countries.contains('IN')), isFalse);
    expect(foodsFor(null), isEmpty);
  });

  test('protein sources add up the same food, skip unknown values, and are sorted', () {
    final s = proteinSources([
      entry('Dal', protein: 8),
      entry('Dal', protein: 8),
      entry('Rice'),
      entry('Egg', protein: 12),
      entry('Water', protein: 0),
    ]);
    expect(s.map((x) => (x.name, x.grams)), [('Dal', 16.0), ('Egg', 12.0)]);
  });

  test('the page says where the values come from', () {
    expect(
      valueSources([
        entry('Dal', source: 'USDA FoodData Central, FDC ID 1'),
        entry('Kheer', source: 'Estimate: recipe of USDA foods', estimate: true),
        entry('Bar'),
        entry('Oats', source: 'An AI proposal'),
        entry('Milk', source: 'An AI proposal'),
      ]),
      'Values: 1 food from USDA, 1 estimate, 1 entered by you, 2 foods from An AI proposal.',
    );
  });

  test('the plate gets the amount that was eaten, and marks a plan', () {
    final [a, b] = dishFoods([
      listed(dal, 150),
      entry('Tea', status: MealStatus.planned),
    ]).toList();
    expect((a.name, a.planned), ('Dal', false));
    expect(a.kcal, closeTo(dal.per100g['kcal']! * 1.5, 0.001));
    expect((b.kcal, b.planned), (null, true));
  });
}
