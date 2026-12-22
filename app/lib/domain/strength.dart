/// Strength maths: estimated one-rep max, working weights, first test
/// weights, and the next-session suggestion.
///
/// These are estimates. They are less accurate above about 10 reps and they
/// vary between people. The app labels them as estimates.
library;

import 'dart:math' as math;

/// Estimated one-rep max from one set.
///
/// Uses the mean of the Epley and Brzycki formulas, which agree closely up
/// to 10 reps. [rir] (reps in reserve) adds the reps the lifter could still
/// do, so a hard set of 8 with 2 left counts as 10.
///
/// Sources: Epley B. Poundage chart, 1985. Brzycki M. JOPERD 1993;64(1):88-90.
/// Helms ER et al. Strength Cond J 2016 (reps in reserve).
double? estimateOneRepMax(double load, int reps, {int rir = 0}) {
  if (load <= 0 || reps <= 0 || rir < 0) return null;
  final r = reps + rir;
  if (r == 1) return load;
  if (r >= 37) return null;
  final epley = load * (1 + r / 30);
  final brzycki = load * 36 / (37 - r);
  return (epley + brzycki) / 2;
}

/// True when an estimate from [reps] is reliable enough to show without a
/// strong warning.
bool estimateIsReliable(int reps) => reps >= 1 && reps <= 10;

/// Load for [reps] hard reps from a one-rep max. Inverse of
/// [estimateOneRepMax], so the two round-trip.
double loadForReps(double oneRepMax, int reps) {
  if (reps <= 1) return oneRepMax;
  final epley = 1 + reps / 30;
  final brzycki = 36 / (37 - reps);
  // Solve (L*epley + L*brzycki) / 2 = 1RM for L.
  return oneRepMax * 2 / (epley + brzycki);
}

/// Rounds a load down to the next step the user can load, so a suggestion
/// is never heavier than the maths. Kg bars use 2.5, lb bars use 5.
double roundDownToStep(double load, double step) => step <= 0 ? load : (load / step + 1e-9).floorToDouble() * step;

double defaultStep(String unit) => unit == 'lb' ? 5 : 2.5;

/// One completed working set for progression.
class DoneSet {
  const DoneSet(this.load, this.reps);
  final double load;
  final int reps;
}

enum NextStep { addLoad, addReps, lighten }

class Suggestion {
  const Suggestion(this.step, this.load, this.reason);
  final NextStep step;
  final double load;
  final String reason;
}

/// Double progression: add reps inside the range, then add load.
///
/// - Every set reached the top of the range: add [increment].
/// - Any set fell below the bottom: drop about 5% (rounded down).
/// - Otherwise keep the load and try one more rep per set.
///
/// Uses the heaviest load of the last session's working sets.
Suggestion? nextSessionSuggestion(
  List<DoneSet> lastSession, {
  required int low,
  required int high,
  required double increment,
}) {
  final sets = lastSession.where((s) => s.load > 0 && s.reps > 0).toList();
  if (sets.isEmpty) return null;
  final top = sets.map((s) => s.load).reduce(math.max);
  final atTop = sets.where((s) => s.load == top).toList();
  if (atTop.every((s) => s.reps >= high)) {
    return Suggestion(NextStep.addLoad, top + increment, 'You hit $high reps on every set. Add $increment.');
  }
  if (atTop.any((s) => s.reps < low)) {
    final lighter = roundDownToStep(top * 0.95, increment);
    return Suggestion(NextStep.lighten, lighter, 'A set fell under $low reps. Go a little lighter.');
  }
  return Suggestion(NextStep.addReps, top, 'Keep the weight. Try for one more rep on each set.');
}
