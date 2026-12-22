import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/database.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../data/settings_repository.dart';
import '../../data/workout_repository.dart';
import '../../domain/guide.dart' show nextAim;
import '../../domain/plates.dart';
import '../../domain/set_hints.dart';
import '../../domain/strength.dart';
import '../exercises/library/library.dart';
import 'guide_controller.dart';

/// What the person is turning on the dials now, before the record has it,
/// and the finished set they opened to correct (handbook 4.15).
class LiveDraft {
  const LiveDraft({this.setId, this.load, this.reps, this.sec, this.turning = false, this.editId, this.askedId});

  final String? setId;
  final double? load;
  final int? reps;

  /// Time of a timed set, in seconds.
  final int? sec;

  /// Still turning, or not saved yet.
  final bool turning;

  /// The finished set that is open for a change.
  final String? editId;

  /// A set that ended on its timer and was left without reps on purpose.
  final String? askedId;
}

class LiveDraftController extends Notifier<LiveDraft> {
  @override
  LiveDraft build() => const LiveDraft();

  void turn(String setId, {double? load, int? reps, int? sec}) {
    final d = state, same = d.setId == setId;
    state = LiveDraft(
      setId: setId,
      load: load ?? (same ? d.load : null),
      reps: reps ?? (same ? d.reps : null),
      sec: sec ?? (same ? d.sec : null),
      turning: true,
      editId: d.editId,
      askedId: d.askedId,
    );
  }

  /// The values reached the record, unless the dial turned on meanwhile.
  void saved(String setId, {double? load, int? reps, int? sec}) {
    final d = state;
    if (d.setId != setId ||
        (load != null && d.load != load) ||
        (reps != null && d.reps != reps) ||
        (sec != null && d.sec != sec)) {
      return;
    }
    state = LiveDraft(setId: d.setId, load: d.load, reps: d.reps, sec: d.sec, editId: d.editId, askedId: d.askedId);
  }

  /// The record changed: from here it speaks for itself.
  void recordChanged() {
    if (state.setId != null && !state.turning) drop();
  }

  void drop() => state = LiveDraft(editId: state.editId, askedId: state.askedId);

  /// Opens a finished set to correct it, or closes it when it is open.
  void edit(String setId) => state = LiveDraft(editId: state.editId == setId ? null : setId, askedId: state.askedId);

  /// Keeps a finished set open while its numbers are being changed.
  void hold(String setId) {
    final d = state;
    if (d.editId == setId) return;
    state = LiveDraft(
      setId: d.setId,
      load: d.load,
      reps: d.reps,
      sec: d.sec,
      turning: d.turning,
      editId: setId,
      askedId: d.askedId,
    );
  }

  /// Closes the set that was being corrected.
  void close(String setId) => state = LiveDraft(askedId: setId);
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

/// The set the dials and the bar show: a finished set that is open for a
/// change; the running set; a set that ended on its timer and still needs
/// its reps; else the next one.
(SessionExerciseView, SetEntry)? focusSet(SessionDetail d, GuideState g, LiveDraft draft) {
  final running = g.phase == GuidePhase.set ? _find(d, g.setId) : null;
  if (_find(d, draft.editId) case final open? when open.$2.completed) return open;
  if (running != null) return running;
  final next = nextSet(d);
  if (d.session.restStartedAt == null && next != null) return next;
  final done = lastDoneSet(d);
  return done != null && done.$2.id != draft.askedId && needsReps(done.$1, done.$2) ? done : next;
}

(SessionExerciseView, SetEntry)? _find(SessionDetail d, String? setId) {
  if (setId == null) return null;
  for (final e in d.exercises) {
    for (final s in e.sets) {
      if (s.id == setId) return (e, s);
    }
  }
  return null;
}

/// The weight and reps of every set of one exercise as the person sees them:
/// what is saved or on the dials, else what the set before it carries on,
/// else the suggestion. A weight is set once, not once a set.
List<SetHint> shownSets(
  SessionExerciseView view, {
  required LiftMemory? memory,
  required LiveDraft draft,
  required AppSettings settings,
}) {
  final out = <SetHint>[];
  // What the last set of the same type carries on.
  final loads = <bool, (double, String?)>{}, reps = <bool, int>{};
  for (final s in view.sets) {
    final warm = s.setType == SetType.warmup, turned = draft.setId == s.id;
    final hint = hintFor(view, s, memory);
    final ownLoad = (turned ? draft.load : null) ?? s.load, ownReps = (turned ? draft.reps : null) ?? s.reps;
    if (s.completed) {
      out.add((load: ownLoad, unit: s.loadUnit ?? settings.loadUnit, reps: ownReps));
    } else {
      final carry = warm ? null : loads[warm];
      final aim = carry == null
          ? null
          : nextAim(load: carry.$1, reps: reps[warm], unit: carry.$2, style: settings.loadStyle);
      out.add((
        load: ownLoad ?? aim?.load ?? hint.load,
        unit: (ownLoad == null ? carry?.$2 ?? hint.unit : s.loadUnit) ?? settings.loadUnit,
        reps: ownReps ?? aim?.reps ?? hint.reps,
      ));
    }
    if (ownLoad != null || loads[warm] != null) {
      if (out.last.load case final l?) loads[warm] = (l, out.last.unit);
    }
    if (s.completed && ownReps != null || reps[warm] != null) {
      if (out.last.reps case final r?) reps[warm] = r;
    }
  }
  return out;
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
    required this.sec,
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

  /// How long a timed set lasts, in seconds. Null for a set of reps.
  final int? sec;

  /// Weight as a share of the user's best estimate.
  double get effort {
    final best = memory?.bestEstimate;
    if (best == null || best <= 0 || load == null || memory!.unit != unit) return 0;
    return load! / best;
  }

  /// What the main button saves: the values shown.
  SetHint get shown => (load: showsLoad ? load : null, unit: unit, reps: showsReps ? reps : null);
}

/// "Set 2", or "Warm-up" for a warm-up move and for the lighter sets before
/// a big lift.
String setName(SessionExerciseView e, SetEntry s) {
  if (s.setType == SetType.warmup) return 'Warm-up';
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
  // The same numbers the list of sets shows.
  final at = view.sets.indexWhere((x) => x.id == set.id);
  final next = set.completed || at < 0 ? hint : shownSets(view, memory: memory, draft: draft, settings: settings)[at];
  final load = (turned ? draft.load : null) ?? set.load ?? (open ? next.load : null);
  final reps = (turned ? draft.reps : null) ?? set.reps ?? (open ? next.reps : null);
  final unit = set.loadUnit ?? (set.load == null ? next.unit : null) ?? settings.loadUnit;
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
    sec: !timed || warmup
        ? null
        : (turned ? draft.sec : null) ??
              (set.completed ? set.durationSec : null) ??
              set.targetSec ??
              set.durationSec ??
              40,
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
Future<void> saveDials(WidgetRef ref, LiveSet s, {double? load, int? reps, int? sec}) async {
  final draft = ref.read(liveDraftProvider.notifier);
  if (s.set.completed) draft.hold(s.set.id);
  try {
    final values = shownValues((load: load, unit: s.unit, reps: reps));
    await ref
        .read(workoutRepoProvider)
        .updateSet(
          s.set.id,
          sec == null
              ? values
              // The time of a set that is done is what was held; before that
              // it is the aim.
              : s.set.completed
              ? values.copyWith(durationSec: Value(sec))
              : values.copyWith(targetSec: Value(sec)),
        );
    if (sec != null && !s.set.completed) ref.read(guideProvider.notifier).setTime(s.set.id, sec);
  } catch (_) {
    draft.drop();
    rethrow;
  }
  draft.saved(s.set.id, load: load, reps: reps, sec: sec);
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

/// Every 5 seconds to 5 minutes, then every 30 seconds to an hour.
final timeStops = List<double>.unmodifiable([
  for (var i = 5; i < 300; i += 5) i.toDouble(),
  for (var i = 300; i <= 3600; i += 30) i.toDouble(),
]);
