import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/dates.dart';
import '../../core/format.dart';
import '../../data/providers.dart';
import '../../data/workout_repository.dart';
import '../../domain/plates.dart';
import '../../domain/roadmap.dart';
import '../../domain/set_hints.dart';
import '../../domain/strength.dart';
import '../../domain/week_plan.dart';
import '../analytics/insight_data.dart' show todayProvider;
import '../exercises/library/library.dart';

/// This week of the followed plan: done, next, and still to do.
final weekPlanProvider = Provider.autoDispose<WeekPlan>((ref) {
  final program = ref.watch(activeProgramProvider).value;
  final history = ref.watch(historyProvider).value ?? const <SessionSummary>[];
  return weekPlanOf(
    plan: program?.plan,
    nextDay: program?.nextDay ?? 0,
    today: ref.watch(todayProvider),
    since: program?.row.createdAt.toLocal(),
    done: [
      for (final h in history)
        (id: h.session.id, day: localDayOfInstant(h.session.startedAt, h.session.utcOffsetMinutes)),
    ],
  );
});

/// What to do on one exercise of a plan day: a suggestion, never a record.
class DayPick {
  const DayPick({
    required this.item,
    required this.kind,
    required this.unit,
    required this.why,
    this.load,
    this.reps,
    this.best,
    this.first = false,
  });

  final PlanItem item;
  final LoadKind kind;
  final String unit;

  /// Null when the phone does not know a weight for this person yet, or the
  /// exercise uses none.
  final double? load;
  final int? reps;

  /// Best estimate for one rep, in [unit].
  final double? best;

  /// Where the numbers come from, in one or two short sentences.
  final String why;

  /// Never done before.
  final bool first;

  double get effort => load == null || best == null || best! <= 0 ? 0 : load! / best!;

  /// "80 kg", "12 reps", or "30 sec".
  String get value {
    if (load != null) return '${plateText(load!)} $unit';
    if (reps != null) return '$reps reps';
    if (item.seconds case final s?) return s < 60 ? '$s sec' : '${fmtNum(s / 60)} min';
    return '';
  }
}

/// The exercises of a plan day with what to lift on each.
final dayPicksProvider = Provider.autoDispose.family<List<DayPick>, (String, int)>((ref, key) {
  final program = ref.watch(programProvider(key.$1)).value;
  if (program == null || key.$2 >= program.plan.days.length) return const [];
  return [for (final item in program.plan.days[key.$2].work) _pickOf(ref, item)];
});

/// What to do next time on one exercise, by the id a plan uses for it. It
/// takes the sets and reps of the followed plan when the exercise is in it.
final exercisePickProvider = Provider.autoDispose.family<DayPick, String>((ref, exerciseId) {
  final plan = ref.watch(activeProgramProvider).value?.plan;
  final planned = [
    for (final d in plan?.days ?? const <PlanDay>[])
      for (final i in d.work)
        if (i.exerciseId == exerciseId) i,
  ].firstOrNull;
  return _pickOf(ref, planned ?? PlanItem(kind: ItemKind.accessory, exerciseId: exerciseId, name: ''));
});

DayPick _pickOf(Ref ref, PlanItem item) {
  final settings = ref.watch(currentSettingsProvider), own = userRefId(item.exerciseId);
  final row = own != null
      ? ref.watch(exerciseProvider(own)).value
      : ref.watch(catalogExerciseProvider(item.exerciseId)).value;
  final memory = row == null ? null : ref.watch(liftMemoryProvider(row.id)).value;
  final kit = row?.equipment ?? ref.watch(libraryProvider).value?.byCatalogId[item.exerciseId]?.equipment;
  return pickFor(item, kind: loadKindOf(kit), memory: memory, unit: settings.loadUnit, bar: settings.barFor);
}

/// The next step for [item] from what was done last time.
DayPick pickFor(
  PlanItem item, {
  required LoadKind kind,
  required LiftMemory? memory,
  required String unit,
  required double Function(LoadKind kind, String unit) bar,
}) {
  final low = item.repsLow, high = item.repsHigh ?? low;
  if (memory == null) {
    if (kind.hasPlates) {
      return DayPick(
        item: item,
        kind: kind,
        unit: unit,
        load: bar(kind, unit),
        reps: low,
        first: true,
        why: 'Your first time. Start with the empty bar, and add weight until two or three more reps would be hard.',
      );
    }
    return DayPick(
      item: item,
      kind: kind,
      unit: unit,
      reps: low,
      first: true,
      why: item.seconds != null
          ? 'Stop earlier if your form slips.'
          : kind == LoadKind.none
          ? 'Your first time. Stop when two more would be hard.'
          : 'Your first time. Start light, and add weight until two or three more reps would be hard.',
    );
  }
  final done = memory.unit ?? unit, top = memory.topLoad, reps = [for (final s in memory.last) ?s.reps];
  DayPick at({double? load, int? next, required String why}) =>
      DayPick(item: item, kind: kind, unit: done, load: load, reps: next, best: memory.bestEstimate, why: why);

  if (top == null || top == 0) {
    if (reps.isEmpty) return at(next: low, why: 'You have done this before, without reps saved.');
    final least = reps.reduce((a, b) => a < b ? a : b);
    return at(next: least + 1, why: 'Last time: ${reps.join(', ')}. Try one more.');
  }
  final step = low == null ? null : nextStepFor(memory, (low, high!));
  if (step == null || low == null) return at(load: top, next: reps.firstOrNull, why: 'The same as last time.');
  final sets = [
    for (final s in memory.last)
      if (s.load == top) ?s.reps,
  ];
  switch (step.step) {
    case NextStep.addLoad:
      return at(
        load: step.load,
        next: low,
        why: '$high on every set last time, so add ${plateText(step.load - top)} $done.',
      );
    case NextStep.lighten:
      return at(load: step.load, next: low, why: 'A set fell under $low last time, so go a little lighter.');
    case NextStep.addReps:
      final aim = ((sets.isEmpty ? low : sets.reduce((a, b) => a < b ? a : b)) + 1).clamp(low, high!);
      return at(load: step.load, next: aim, why: 'Same weight as last time. Aim for $aim on every set.');
  }
}

/// The lift that leads a day: the first one on a bar, else with dumbbells,
/// else on a machine, else the first exercise.
DayPick? mainPick(List<DayPick> picks) {
  for (final kinds in const [
    {LoadKind.barbell, LoadKind.ezBar},
    {LoadKind.dumbbell},
    {LoadKind.stack},
  ]) {
    for (final p in picks) {
      if (kinds.contains(p.kind)) return p;
    }
  }
  return picks.firstOrNull;
}
