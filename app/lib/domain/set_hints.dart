/// What a set starts from: the set before it, the last workout, or the
/// plan (handbook 4.5 and 4.15).
///
/// A hint is a suggestion. It is shown as one, and it is saved only when the
/// user taps the set done.
library;

import '../data/database.dart';
import '../data/models.dart';
import '../data/workout_repository.dart';
import 'analytics.dart';
import 'guide.dart';
import 'strength.dart';

/// What the phone remembers about one exercise from saved workouts.
class LiftMemory {
  const LiftMemory({required this.last, required this.day, this.best, this.bestEstimate});

  /// Working sets of the last saved workout with this exercise, in order.
  final List<SetEntry> last;

  /// The day of that workout, in the time zone it was logged in.
  final WorkoutSession day;

  /// The heaviest completed set, in the unit of the last workout.
  final SetEntry? best;

  /// Best estimated one-rep max, in the same unit.
  final double? bestEstimate;

  String? get unit => last.map((s) => s.loadUnit).nonNulls.firstOrNull;

  /// The heaviest weight of the last workout.
  double? get topLoad => last.map((s) => s.load).nonNulls.fold<double?>(null, (a, b) => a == null || b > a ? b : a);

  /// Reads the memory from every completed set of one exercise.
  static LiftMemory? from(List<SetRecord> sets) {
    final work = workingSets(sets).where((r) => r.set.reps != null || r.set.load != null).toList();
    if (work.isEmpty) return null;
    final newest = work.reduce((a, b) => b.session.startedAt.isAfter(a.session.startedAt) ? b : a).session;
    final last = [
      for (final r in work)
        if (r.session.id == newest.id) r.set,
    ]..sort((a, b) => a.position.compareTo(b.position));
    final unit = last.map((s) => s.loadUnit).nonNulls.firstOrNull;
    final same = work.where((r) => r.set.loadUnit == unit && unit != null).toList();
    double? estimate;
    for (final r in same) {
      final e = setEstimate(r);
      if (e != null && (estimate == null || e > estimate)) estimate = e;
    }
    return LiftMemory(
      last: last,
      day: newest,
      best: heaviestLoads(same).firstOrNull?.source.set,
      bestEstimate: estimate,
    );
  }
}

/// The fewest and most reps the plan asks for: "Target: 3 × 6–10" is (6, 10).
(int, int)? targetRangeFromNote(String? note) {
  final m = RegExp(r'Target: (?:\d+ × )?(\d+)(?:–(\d+))?(?: reps)?(?: ·|$|\n)').firstMatch(note ?? '');
  if (m == null) return null;
  final low = int.parse(m.group(1)!);
  return (low, int.tryParse(m.group(2) ?? '') ?? low);
}

/// The next step for an exercise: more weight, more reps, or a little
/// lighter. Null without a rep range or a last workout with weight.
Suggestion? nextStepFor(LiftMemory? memory, (int, int)? range) {
  final unit = memory?.unit;
  if (memory == null || range == null || unit == null) return null;
  return nextSessionSuggestion(
    [
      for (final s in memory.last)
        if (s.load != null && s.reps != null) DoneSet(s.load!, s.reps!),
    ],
    low: range.$1,
    high: range.$2,
    increment: defaultStep(unit),
  );
}

typedef SetHint = ({double? load, String? unit, int? reps});

const SetHint noHint = (load: null, unit: null, reps: null);

/// The share and reps of a ramp-up set from the exercise note, or null.
({int percent, int reps})? _ramp(SessionExerciseView e, SetEntry s) {
  if (s.setType != SetType.warmup || e.sets.every((x) => x.setType == SetType.warmup)) return null;
  final ramp = e.sets.where((x) => x.setType == SetType.warmup).toList();
  return rampUpFromNote(e.item.note, ramp.indexWhere((x) => x.id == s.id));
}

/// The weight and reps [set] starts from.
///
/// - A ramp-up set: its share of the working weight, once that is known
///   from this workout or the last one.
/// - A working set: the set of the same type before it. The first one takes
///   the next step for the plan's rep range, else what was done last time.
/// - Reps fall back to the plan's target.
SetHint hintFor(SessionExerciseView view, SetEntry set, LiftMemory? memory) {
  final before = view.sets.takeWhile((x) => x.id != set.id).where((x) => x.setType == set.setType).toList();
  final target = targetRepsFromNote(view.item.note);
  final step = nextStepFor(memory, targetRangeFromNote(view.item.note));
  final planned = step?.load ?? memory?.topLoad;

  if (set.setType == SetType.warmup) {
    final r = _ramp(view, set);
    if (r == null) {
      final prev = before.lastOrNull;
      return (load: prev?.load, unit: prev?.loadUnit, reps: prev?.reps ?? target);
    }
    final work = view.sets.where((x) => x.setType != SetType.warmup && x.load != null).firstOrNull;
    final load = work?.load ?? planned;
    final unit = work?.loadUnit ?? memory?.unit;
    if (load == null || unit == null) return (load: null, unit: null, reps: r.reps);
    return (load: rampUpLoad(load, r.percent, unit), unit: unit, reps: r.reps);
  }

  final prev = before.lastOrNull;
  if (prev != null && (prev.load != null || prev.reps != null)) {
    return (load: prev.load, unit: prev.loadUnit, reps: prev.reps ?? target);
  }
  if (memory == null || memory.last.isEmpty) return (load: null, unit: null, reps: target);
  final i = before.length;
  final then = memory.last[i < memory.last.length ? i : memory.last.length - 1];
  if (step == null) return (load: then.load, unit: then.loadUnit, reps: then.reps ?? target);
  final range = targetRangeFromNote(view.item.note)!;
  return (
    load: step.load,
    unit: memory.unit,
    reps: switch (step.step) {
      NextStep.addReps => ((then.reps ?? range.$1) + 1).clamp(range.$1, range.$2),
      // More weight starts again at the bottom of the range.
      NextStep.addLoad => range.$1,
      NextStep.lighten => range.$1,
    },
  );
}

/// "60 kg × 10, 10, 8" for sets at one weight, else "60 × 10, 62.5 × 8 kg".
String lastTimeText(List<SetEntry> sets, String Function(double) number) {
  if (sets.isEmpty) return '';
  final loads = {for (final s in sets) s.load};
  final unit = sets.map((s) => s.loadUnit).nonNulls.firstOrNull;
  if (loads.length == 1) {
    final load = loads.first;
    final reps = [for (final s in sets) ?s.reps].join(', ');
    if (load == null) return reps.isEmpty ? '' : '$reps reps';
    final w = [number(load), ?unit].join(' ');
    return reps.isEmpty ? w : '$w × $reps';
  }
  final parts = [
    for (final s in sets)
      if (s.load != null) s.reps == null ? number(s.load!) : '${number(s.load!)} × ${s.reps}',
  ];
  return [parts.join(', '), ?unit].join(' ');
}

/// Moves from the library that are held, not repeated, by catalog ID. Their
/// sets get a time to aim for instead of reps.
const heldMoves = {
  'plank',
  'lib:Plank',
  'lib:Side_Bridge',
  'lib:Push_Up_to_Side_Plank',
  'lib:One_Handed_Hang',
  'lib:Isometric_Chest_Squeezes',
  'lib:Isometric_Neck_Exercise_-_Front_And_Back',
  'lib:Isometric_Neck_Exercise_-_Sides',
};

/// The first aim for a hold, in seconds. After that it is the time held
/// last time.
const firstHoldSec = 30;
