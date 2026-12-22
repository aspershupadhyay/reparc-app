import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/database.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../data/settings_repository.dart';
import '../../data/workout_repository.dart';
import '../../domain/plates.dart';
import '../../domain/set_hints.dart';
import '../../domain/strength.dart';
import '../exercises/library/library.dart';
import 'guide_controller.dart';

/// What the user is turning on the dials now, before the record has it, and
/// which set they chose to look at in a rest (handbook 4.15).
class LiveDraft {
  const LiveDraft({this.setId, this.load, this.reps, this.turning = false, this.pickedId, this.pickedIn});

  final String? setId;
  final double? load;
  final int? reps;

  /// Still turning, or not saved yet.
  final bool turning;

  /// The set chosen in the rest that started at [pickedIn]. A new rest
  /// starts again with its own set.
  final String? pickedId;
  final DateTime? pickedIn;
}

class LiveDraftController extends Notifier<LiveDraft> {
  @override
  LiveDraft build() => const LiveDraft();

  LiveDraft _next({String? setId, double? load, int? reps, bool turning = false}) => LiveDraft(
    setId: setId,
    load: load,
    reps: reps,
    turning: turning,
    pickedId: state.pickedId,
    pickedIn: state.pickedIn,
  );

  void turn(String setId, {double? load, int? reps}) {
    final same = state.setId == setId;
    state = _next(
      setId: setId,
      load: load ?? (same ? state.load : null),
      reps: reps ?? (same ? state.reps : null),
      turning: true,
    );
  }

  void pick(String setId, DateTime? rest) => state = LiveDraft(
    setId: state.setId,
    load: state.load,
    reps: state.reps,
    turning: state.turning,
    pickedId: setId,
    pickedIn: rest,
  );

  /// The values reached the record, unless the dial turned on meanwhile.
  void saved(String setId, {double? load, int? reps}) {
    final d = state;
    if (d.setId != setId || (load != null && d.load != load) || (reps != null && d.reps != reps)) return;
    state = _next(setId: d.setId, load: d.load, reps: d.reps);
  }

  /// The record changed: from here it speaks for itself.
  void recordChanged() {
    if (state.setId != null && !state.turning) state = _next();
  }

  void drop() => state = _next();
}

final liveDraftProvider = NotifierProvider<LiveDraftController, LiveDraft>(LiveDraftController.new);

/// The last set the user finished.
(SessionExerciseView, SetEntry)? lastDoneSet(SessionDetail d) {
  (SessionExerciseView, SetEntry)? best;
  for (final e in d.exercises) {
    for (final s in e.sets) {
      if (!s.completed || s.completedAt == null) continue;
      if (best == null || s.completedAt!.isAfter(best.$2.completedAt!)) best = (e, s);
    }
  }
  return best;
}

/// True for a finished set the user has not given reps yet: it ended on its
/// timer, so the app does not know them.
bool needsReps(SessionExerciseView e, SetEntry s) =>
    s.completed && s.reps == null && !isTimedSet(s) && !isWarmupMove(e);

/// The set the dials and the bar show: the running set; in a rest, the set
/// the user picked, else the one just done while its reps are missing, else
/// the next one.
(SessionExerciseView, SetEntry)? focusSet(SessionDetail d, GuideState g, LiveDraft draft) {
  if (g.phase == GuidePhase.set) {
    for (final e in d.exercises) {
      for (final s in e.sets) {
        if (s.id == g.setId) return (e, s);
      }
    }
  }
  final next = nextSet(d);
  final rest = d.session.restStartedAt;
  if (rest == null) return next;
  final done = lastDoneSet(d);
  if (done == null) return next;
  if (draft.pickedIn == rest) return draft.pickedId == done.$2.id ? done : next;
  return needsReps(done.$1, done.$2) ? done : next ?? done;
}

/// Everything the live screen draws for one set.
class LiveSet {
  const LiveSet({
    required this.view,
    required this.set,
    required this.kind,
    required this.equipment,
    required this.unit,
    required this.load,
    required this.reps,
    required this.showsLoad,
    required this.showsReps,
    required this.memory,
    required this.bar,
    required this.plates,
  });

  final SessionExerciseView view;
  final SetEntry set;
  final LoadKind kind;

  /// "Dumbbells, bench".
  final String? equipment;
  final String unit;

  /// The values on the dials: turned, saved, or suggested, in that order.
  /// "Set done" saves what is shown.
  final double? load;
  final int? reps;

  final bool showsLoad;
  final bool showsReps;
  final LiftMemory? memory;

  /// The plates for [load], for a bar.
  final BarLoad? bar;

  /// The plates this gym has, heaviest first.
  final List<double> plates;

  /// Weight as a share of the user's best estimate.
  double get effort {
    final best = memory?.bestEstimate;
    if (best == null || best <= 0 || load == null || memory!.unit != unit) return 0;
    return load! / best;
  }

  /// "Set 2", "Ramp-up 1", "Warm-up".
  String get shortName => setName(view, set);

  /// What the main button saves: the values shown.
  SetHint get shown => (load: showsLoad ? load : null, unit: unit, reps: showsReps ? reps : null);
}

/// "Set 2", "Ramp-up 1", or "Warm-up".
String setName(SessionExerciseView e, SetEntry s) {
  if (s.setType == SetType.warmup) {
    if (isWarmupMove(e)) return 'Warm-up';
    final ramp = e.sets.where((x) => x.setType == SetType.warmup).toList();
    return ramp.length == 1 ? 'Ramp-up' : 'Ramp-up ${ramp.indexWhere((x) => x.id == s.id) + 1}';
  }
  final working = e.sets.where((x) => x.setType != SetType.warmup).toList();
  return 'Set ${working.indexWhere((x) => x.id == s.id) + 1}';
}

/// The kit of an exercise: its own text, else its guide's.
String? equipmentOf(Exercise e, ExerciseLibrary? library) =>
    e.equipment ?? library?.byCatalogId[e.catalogId]?.equipment;

/// Builds [LiveSet] from the record, the memory, and the dials.
LiveSet liveSetOf({
  required SessionExerciseView view,
  required SetEntry set,
  required LiveDraft draft,
  required LiftMemory? memory,
  required AppSettings settings,
  required ExerciseLibrary? library,
}) {
  final turned = draft.setId == set.id;
  final hint = hintFor(view, set, memory);
  final equipment = equipmentOf(view.exercise, library);
  final kind = loadKindOf(equipment);
  // A finished set with a weight or reps shows only what was saved.
  final open = !set.completed || (set.load == null && set.reps == null) || needsReps(view, set);
  final load = (turned ? draft.load : null) ?? set.load ?? (open ? hint.load : null);
  final reps = (turned ? draft.reps : null) ?? set.reps ?? (open ? hint.reps : null);
  final unit = set.loadUnit ?? (set.load == null ? hint.unit : null) ?? settings.loadUnit;
  final timed = isTimedSet(set);
  final warmup = isWarmupMove(view);
  final body = equipment != null && EquipKind.of(equipment) == EquipKind.bodyweight;
  final plates = settings.platesFor(unit);
  return LiveSet(
    view: view,
    set: set,
    kind: timed || warmup ? LoadKind.none : kind,
    equipment: equipment,
    unit: unit,
    load: load,
    reps: reps,
    showsLoad: !timed && !warmup && !(body && load == null),
    showsReps: !timed && !warmup,
    memory: memory,
    bar: !kind.hasPlates || load == null ? null : loadBar(load, bar: settings.barFor(kind, unit), plates: plates),
    plates: plates,
  );
}

/// The live set for [target], watched: it follows the dials, the record,
/// the memory, and the settings.
LiveSet watchLiveSet(WidgetRef ref, (SessionExerciseView, SetEntry) target) => liveSetOf(
  view: target.$1,
  set: target.$2,
  draft: ref.watch(liveDraftProvider),
  memory: ref.watch(liftMemoryProvider(target.$1.item.exerciseId)).value,
  settings: ref.watch(currentSettingsProvider),
  library: ref.watch(libraryProvider).value,
);

/// Saves the values the user turned to or typed.
Future<void> saveDials(WidgetRef ref, LiveSet s, {double? load, int? reps}) async {
  final draft = ref.read(liveDraftProvider.notifier);
  try {
    await ref.read(workoutRepoProvider).updateSet(s.set.id, shownValues((load: load, unit: s.unit, reps: reps)));
  } catch (_) {
    draft.drop();
    rethrow;
  }
  draft.saved(s.set.id, load: load, reps: reps);
}

/// Weight stops for the dial. A bar moves by its lightest pair of plates;
/// light dumbbells move by 1 kg.
List<double> loadStops(LoadKind kind, String unit, List<double> plates, double bar) {
  final key = '${kind.name} $unit $bar ${plates.join(',')}';
  return _stopsCache[key] ??= () {
    final max = unit == Units.lb ? 1200.0 : 550.0;
    final step = kind.hasPlates ? barStep(plates, unit) : defaultStep(unit);
    final out = <double>{0};
    if (kind.hasPlates) {
      for (var v = bar; v <= max; v += step) {
        out.add(v);
      }
      for (var v = bar - defaultStep(unit); v > 0; v -= defaultStep(unit)) {
        out.add(v);
      }
    } else {
      if (kind == LoadKind.dumbbell && unit == Units.kg) {
        for (var v = 1.0; v < 10; v += 1) {
          out.add(v);
        }
      }
      for (var v = kind == LoadKind.dumbbell && unit == Units.kg ? 10.0 : step; v <= max; v += step) {
        out.add(v);
      }
    }
    return out.toList()..sort();
  }();
}

final _stopsCache = <String, List<double>>{};

final repStops = List<double>.unmodifiable([for (var i = 0; i <= 100; i++) i.toDouble()]);
