/// Plate maths: which plates make a weight on a bar (handbook 4.15).
///
/// Pure functions. The live workout, the weight calculator, and the start
/// card all draw the same answer.
library;

import '../data/models.dart';

/// What holds the weight. The app draws a bar or a dumbbell only when the
/// exercise names one; a machine or a cable is drawn as a weight stack, and
/// never as a bar.
enum LoadKind {
  barbell,
  ezBar,
  dumbbell,
  stack,
  none;

  bool get hasPlates => this == barbell || this == ezBar;
}

/// Reads [LoadKind] from equipment text such as "Barbell, flat bench",
/// "e-z curl bar", or "Dumbbells". The first kit named wins, so "Barbell or
/// dumbbells" is a barbell and "Bodyweight or dumbbells" is neither.
LoadKind loadKindOf(String? equipment) {
  final t = equipment?.trim().toLowerCase() ?? '';
  if (t.startsWith('barbell')) return LoadKind.barbell;
  if (t.startsWith('ez ') || t.startsWith('e-z') || t.startsWith('ez-')) return LoadKind.ezBar;
  if (t.startsWith('dumbbell') || t.startsWith('one dumbbell')) return LoadKind.dumbbell;
  if (t.startsWith('cable') || t.startsWith('machine')) return LoadKind.stack;
  return LoadKind.none;
}

/// Plates most gyms have, heaviest first.
const plateSets = <String, List<double>>{
  Units.kg: [25, 20, 15, 10, 5, 2.5, 1.25],
  Units.lb: [45, 35, 25, 10, 5, 2.5],
};

double _kgOf(double p, String unit) => unit == Units.lb ? p * 0.4536 : p;

/// How tall a plate is drawn, as a share of the biggest one, from real
/// competition plates (450 mm for 20 and 25 kg).
double plateDiameter(double p, String unit) => switch (_kgOf(p, unit)) {
  >= 18 => 1,
  >= 14 => 0.89,
  >= 9 => 0.74,
  >= 4 => 0.54,
  >= 2 => 0.43,
  _ => 0.35,
};

/// How thick a plate is drawn, on a picture 390 wide.
double plateThickness(double p, String unit) => switch (_kgOf(p, unit)) {
  >= 24 => 17,
  >= 18 => 15,
  >= 14 => 14,
  >= 9 => 13,
  >= 4 => 11,
  >= 2 => 9,
  _ => 7,
};

/// Bar weights to choose from, the usual one first.
const barChoices = <String, List<double>>{
  Units.kg: [20, 15, 10, 7.5],
  Units.lb: [45, 35, 25, 15],
};

double defaultBar(LoadKind kind, String unit) =>
    kind == LoadKind.ezBar ? (unit == Units.lb ? 25 : 10) : (unit == Units.lb ? 45 : 20);

/// The plates on one side of a bar, heaviest first (nearest the lifter).
class BarLoad {
  const BarLoad({required this.bar, required this.perSide, required this.total, required this.missing});

  final double bar;
  final List<double> perSide;

  /// The weight asked for.
  final double total;

  /// Weight that no pair of plates can make. Zero when the bar is exact.
  final double missing;

  /// The weight asked for is lighter than the bar.
  bool get underBar => total < bar;
  bool get exact => missing == 0 && !underBar;
}

/// Weights are whole steps of 0.25, so the maths has no rounding error.
int _q(double v) => (v * 4).round();

/// The fewest plates that make [total] on a [bar], from [plates] (each pair
/// can be used any number of times). When no plates make it exactly, the
/// answer is the heaviest load that is not over, and [BarLoad.missing] says
/// how much is left.
BarLoad loadBar(double total, {required double bar, required List<double> plates}) {
  final side = _q((total - bar) / 2);
  final sizes = [
    for (final p in plates)
      if (_q(p) > 0) _q(p),
  ]..sort((a, b) => b.compareTo(a));
  if (side <= 0 || sizes.isEmpty) {
    return BarLoad(bar: bar, perSide: const [], total: total, missing: total > bar ? total - bar : 0);
  }
  // best[s]: the fewest plates that make s, and the last plate used.
  const none = 1 << 30;
  final count = List.filled(side + 1, none)..[0] = 0;
  final last = List.filled(side + 1, 0);
  for (var s = 1; s <= side; s++) {
    for (final p in sizes) {
      if (p <= s && count[s - p] + 1 < count[s]) {
        count[s] = count[s - p] + 1;
        last[s] = p;
      }
    }
  }
  var s = side;
  while (s > 0 && count[s] == none) {
    s--;
  }
  final out = <double>[];
  for (var r = s; r > 0; r -= last[r]) {
    out.add(last[r] / 4);
  }
  out.sort((a, b) => b.compareTo(a));
  final made = bar + out.fold(0.0, (a, p) => a + p) * 2;
  return BarLoad(bar: bar, perSide: out, total: total, missing: (total - made).abs() < 0.01 ? 0 : total - made);
}

/// The smallest change a bar allows: a pair of the lightest plates.
double barStep(List<double> plates, String unit) =>
    plates.isEmpty ? (unit == Units.lb ? 5 : 2.5) : plates.reduce((a, b) => a < b ? a : b) * 2;

/// "20 + 10 + 2.5", or "2 × 20 + 5" when a plate repeats.
String platesText(List<double> perSide) {
  final n = <double, int>{};
  for (final p in perSide) {
    n[p] = (n[p] ?? 0) + 1;
  }
  return [for (final e in n.entries) e.value == 1 ? plateText(e.key) : '${e.value} × ${plateText(e.key)}'].join(' + ');
}

/// "20", "2.5", "1.25".
String plateText(double w) {
  if (w == w.roundToDouble()) return w.toStringAsFixed(0);
  final s = w.toStringAsFixed(2);
  return s.endsWith('0') ? s.substring(0, s.length - 1) : s;
}

/// One line for the bar: "Each side 20 + 5", "Empty bar", or what is off.
String barText(BarLoad b, String unit) {
  if (b.underBar) return 'Lighter than the ${plateText(b.bar)} $unit bar';
  if (b.perSide.isEmpty && b.missing == 0) return 'Empty bar, ${plateText(b.bar)} $unit';
  final side = b.perSide.isEmpty ? 'Empty bar' : 'Each side ${platesText(b.perSide)}';
  return b.missing == 0 ? side : '$side, ${plateText(b.missing)} $unit short';
}

/// What to change on each side between two sets: "Put on 2.5",
/// "Take off 5, put on 10", or "Same plates".
String changeText(BarLoad from, BarLoad to) {
  final off = [...from.perSide], on = <double>[];
  for (final p in to.perSide) {
    if (!off.remove(p)) on.add(p);
  }
  if (off.isEmpty && on.isEmpty) return 'Same plates';
  final parts = [if (off.isNotEmpty) 'take off ${platesText(off)}', if (on.isNotEmpty) 'put on ${platesText(on)}'];
  final text = parts.join(', ');
  return '${text[0].toUpperCase()}${text.substring(1)} each side';
}
