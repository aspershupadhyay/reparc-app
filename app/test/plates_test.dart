import 'package:flutter_test/flutter_test.dart';
import 'package:reparc/data/settings_repository.dart';
import 'package:reparc/domain/plates.dart';

/// Plate maths (handbook 4.15). A wrong answer here puts the wrong weight
/// on someone's bar, so every weight a kg or lb gym can make is checked.
void main() {
  List<double> side(double total, {double bar = 20, List<double>? plates}) =>
      loadBar(total, bar: bar, plates: plates ?? plateSets['kg']!).perSide;

  test('common weights use the plates a lifter would reach for', () {
    expect(side(20), isEmpty);
    expect(side(60), [20]);
    expect(side(62.5), [20, 1.25]);
    expect(side(87.5), [25, 5, 2.5, 1.25]);
    expect(side(100), [25, 15]);
    expect(side(140), [25, 25, 10]);
    expect(loadBar(225, bar: 45, plates: plateSets['lb']!).perSide, [45, 45]);
  });

  test('every reachable weight adds up exactly, in kg and lb', () {
    for (final (unit, bar, step, max) in [('kg', 20.0, 2.5, 400.0), ('lb', 45.0, 5.0, 900.0)]) {
      for (var w = bar; w <= max; w += step) {
        final b = loadBar(w, bar: bar, plates: plateSets[unit]!);
        expect(b.exact, isTrue, reason: '$w $unit');
        expect(bar + 2 * b.perSide.fold(0.0, (a, p) => a + p), closeTo(w, 1e-9), reason: '$w $unit');
        expect(b.perSide, orderedEquals(<double>[...b.perSide]..sort((a, c) => c.compareTo(a))));
      }
    }
  });

  test('missing plates: two 10s when there is no 20 and no 5', () {
    // Taking the heaviest plate first would load a 15 and miss 5.
    expect(side(60, plates: [15, 10]), [10, 10]);
  });

  test('a weight no plates can make says how much is short', () {
    final b = loadBar(61, bar: 20, plates: plateSets['kg']!);
    expect(b.perSide, [20]);
    expect(b.missing, 1);
    expect(b.exact, isFalse);
    expect(barText(b, 'kg'), 'Each side 20, 1 kg short');
  });

  test('lighter than the bar, and an empty bar', () {
    expect(loadBar(15, bar: 20, plates: plateSets['kg']!).underBar, isTrue);
    expect(barText(loadBar(15, bar: 20, plates: plateSets['kg']!), 'kg'), 'Lighter than the 20 kg bar');
    expect(barText(loadBar(20, bar: 20, plates: plateSets['kg']!), 'kg'), 'Empty bar, 20 kg');
  });

  test('equipment text: the first kit named wins', () {
    expect(loadKindOf('Barbell, flat bench'), LoadKind.barbell);
    expect(loadKindOf('barbell'), LoadKind.barbell);
    expect(loadKindOf('Barbell or dumbbells'), LoadKind.barbell);
    expect(loadKindOf('EZ bar, flat bench'), LoadKind.ezBar);
    expect(loadKindOf('e-z curl bar'), LoadKind.ezBar);
    expect(loadKindOf('One dumbbell'), LoadKind.dumbbell);
    for (final none in [
      'Bodyweight or dumbbells',
      'Plate or dumbbell',
      'Pull-up bar',
      null,
    ]) {
      expect(loadKindOf(none), LoadKind.none, reason: '$none');
    }
    // A machine and a cable have a weight stack, and no plates to load.
    for (final stack in ['Machine', 'Cable, rope']) {
      expect(loadKindOf(stack), LoadKind.stack, reason: stack);
      expect(loadKindOf(stack).hasPlates, isFalse, reason: stack);
    }
  });

  test('text and steps', () {
    expect(platesText([20, 20, 1.25]), '2 × 20 + 1.25');
    expect(plateText(2.5), '2.5');
    expect(barStep(plateSets['kg']!, 'kg'), 2.5);
    expect(barStep([20, 10, 5], 'kg'), 10);
  });

  test('the change between two sets, for each side', () {
    BarLoad b(double w) => loadBar(w, bar: 20, plates: plateSets['kg']!);
    expect(changeText(b(60), b(60)), 'Same plates');
    expect(changeText(b(60), b(65)), 'Put on 2.5 each side');
    expect(changeText(b(65), b(60)), 'Take off 2.5 each side');
    expect(changeText(b(50), b(60)), 'Take off 15, put on 20 each side');
  });

  test('settings keep the bar and the missing plates', () {
    final s = AppSettings.fromMap({'bar.barbell.kg': '15', 'plates.off.kg': '25.0,1.25', 'bar.ezBar.kg': 'x'});
    expect(s.barFor(LoadKind.barbell, 'kg'), 15);
    expect(s.barFor(LoadKind.barbell, 'lb'), 45);
    expect(s.barFor(LoadKind.ezBar, 'kg'), 10, reason: 'A value that is not a number is ignored');
    expect(s.platesFor('kg'), [20, 15, 10, 5, 2.5]);
    expect(s.platesFor('lb'), plateSets['lb']);
  });
}
