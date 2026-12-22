/// Body weight over time, the energy a person really uses, and the limits
/// that keep food targets safe.
library;

import 'dart:math' as math;

import '../core/dates.dart';
import 'stats.dart';
import 'targets.dart';

/// Energy in one kilogram of weight change. It is a rule of thumb: the real
/// number is lower for lean people and changes over time (Hall 2008).
const kcalPerKg = 7700.0;

/// Weight change a week as a share of body weight, in percent. Null until
/// the readings show a clear line over two weeks.
class WeightPace {
  const WeightPace(this.line, this.percentPerWeek);
  final TrendLine line;
  final double percentPerWeek;
  double get kgPerWeek => line.perWeek;
}

WeightPace? weightPace(Map<DateTime, double> kgByDay, {required DateTime today, int days = 28}) {
  final from = addDays(today, -(days - 1));
  final line = trendLine({
    for (final e in kgByDay.entries)
      if (!e.key.isBefore(from) && !e.key.isAfter(today)) e.key: e.value,
  });
  if (line == null || line.start <= 0) return null;
  return WeightPace(line, line.perWeek / line.start * 100);
}

/// Losing about 0.7% of body weight a week kept more muscle in athletes than
/// 1.4% (Garthe et al. 2011). Over 1% is faster than the app supports.
const fastLossPercent = 1.0;

/// What a person's own food log and scale say about the energy they use.
class RealMaintenance {
  const RealMaintenance({
    required this.kcal,
    required this.error,
    required this.loggedDays,
    required this.weighIns,
    required this.days,
  });
  final double kcal;
  final double error;
  final int loggedDays;
  final int weighIns;
  final int days;
  double get low => kcal - error;
  double get high => kcal + error;
}

/// Energy eaten a day, less the energy the change in weight stands for.
///
/// It needs 14 logged days and 6 weigh-ins inside [days], over at least two
/// weeks. Days under half of [restingKcal] (or 800 kcal) are left out: they
/// are almost always half-logged. Food that was not logged makes the result
/// too low, and the app says so.
RealMaintenance? realMaintenance({
  required Map<DateTime, double> kcalByDay,
  required Map<DateTime, double> kgByDay,
  required DateTime today,
  double? restingKcal,
  int days = 28,
}) {
  final from = addDays(today, -days), to = addDays(today, -1);
  final least = math.max(800.0, (restingKcal ?? 0) / 2);
  final eaten = valuesBetween(kcalByDay, from, to).where((v) => v >= least).toList();
  final weights = {
    for (final e in kgByDay.entries)
      if (!e.key.isBefore(from) && !e.key.isAfter(today)) e.key: e.value,
  };
  if (eaten.length < 14 || weights.length < 6) return null;
  final line = trendLine(weights, minPoints: 6);
  if (line == null) return null;
  final kcal = meanOf(eaten) - line.perDay * kcalPerKg;
  final fromFood = sdOf(eaten) / math.sqrt(eaten.length), fromWeight = line.error * kcalPerKg;
  final error = math.sqrt(fromFood * fromFood + fromWeight * fromWeight);
  // A range wider than this says nothing useful.
  if (kcal < 800 || kcal > 7000 || error > 500) return null;
  return RealMaintenance(
    kcal: kcal,
    error: math.max(error, 50),
    loggedDays: eaten.length,
    weighIns: weights.length,
    days: line.days,
  );
}

// -------------------------------------------------------------------- Safety

double bmi(double kg, double cm) => kg / (cm / 100 * (cm / 100));

/// WHO: under 18.5 is underweight in adults.
const underweightBmi = 18.5;

/// Adults only. Under 18, weight and growth need a doctor's charts, so the
/// app gives no energy target and no weight goal.
const adultAge = 18;

/// The lowest daily energy the app sets as a target: 1,200 kcal for women and
/// 1,500 kcal for men, the low end of the 2013 AHA/ACC/TOS guideline's diets
/// for weight loss.
double energyFloor(Sex sex) => sex == Sex.female ? 1200 : 1500;

enum SafetyNote {
  /// Under 18: no energy target.
  minor('Energy targets are for adults. Under 18, ask a doctor or dietitian how much to eat.'),

  /// Losing weight is not offered under a BMI of 18.5.
  underweight('Your weight is under the healthy range for your height, so your target holds your weight steady.'),

  /// The calculated target was raised to the floor.
  floor('This is the lowest target the app sets. To eat less, ask a doctor or dietitian first.');

  const SafetyNote(this.text);
  final String text;
}

/// The goal the app will plan for. It never plans a loss for someone who is
/// already underweight.
(BodyGoal goal, SafetyNote? note) safeGoal(Profile p) {
  final g = p.goal ?? BodyGoal.maintain;
  if (g == BodyGoal.lose &&
      p.weightKg != null &&
      p.heightCm != null &&
      bmi(p.weightKg!, p.heightCm!) < underweightBmi) {
    return (BodyGoal.maintain, SafetyNote.underweight);
  }
  return (g, null);
}
