import 'package:flutter_test/flutter_test.dart';
import 'package:reparc/data/database.dart';
import 'package:reparc/data/models.dart';
import 'package:reparc/data/workout_repository.dart';
import 'package:reparc/domain/set_hints.dart';

/// Where a set starts from (handbook 4.5 and 4.15).
void main() {
  final day = DateTime.utc(2026, 3, 2, 17);
  final exercise = Exercise(id: 'bench', createdAt: day, updatedAt: day, name: 'Bench press', archived: false);

  WorkoutSession session(String id, DateTime at) => WorkoutSession(
    id: id,
    createdAt: at,
    updatedAt: at,
    name: 'Push',
    status: SessionStatus.finished,
    startedAt: at,
    pausedMs: 0,
    utcOffsetMinutes: 0,
    timeZoneName: 'UTC',
  );

  SetEntry set(
    int position, {
    double? load,
    int? reps,
    SetType type = SetType.working,
    String unit = 'kg',
    bool done = false,
  }) => SetEntry(
    id: 's$position',
    createdAt: day,
    updatedAt: day,
    sessionExerciseId: 'item',
    position: position,
    setType: type,
    load: load,
    loadUnit: load == null ? null : unit,
    reps: reps,
    completed: done,
  );

  SessionExerciseView view(List<SetEntry> sets, {String? note}) => SessionExerciseView(
    SessionExercise(
      id: 'item',
      createdAt: day,
      updatedAt: day,
      sessionId: 'now',
      exerciseId: 'bench',
      position: 0,
      skipped: false,
      note: note,
    ),
    exercise,
    sets,
  );

  LiftMemory memory(List<(double?, int?)> last, {List<(double?, int?)> before = const []}) => LiftMemory.from([
    for (final (i, s) in last.indexed)
      SetRecord(set(i, load: s.$1, reps: s.$2, done: true), exercise, session('last', day)),
    for (final (i, s) in before.indexed)
      SetRecord(
        set(i, load: s.$1, reps: s.$2, done: true),
        exercise,
        session('before', day.subtract(const Duration(days: 7))),
      ),
  ])!;

  test('memory keeps the last workout, the best set, and the best estimate', () {
    final m = memory([(60, 10), (60, 9)], before: [(70, 3), (50, 10)]);
    expect(m.last.map((s) => s.reps), [10, 9]);
    expect(m.topLoad, 60);
    expect(m.best!.load, 70);
    expect(m.bestEstimate, greaterThan(75));
    expect(m.day.id, 'last');
  });

  test('memory leaves warm-up sets out and is null before the first set', () {
    expect(LiftMemory.from(const []), isNull);
    final warm = SetRecord(set(0, load: 20, reps: 10, type: SetType.warmup, done: true), exercise, session('a', day));
    expect(LiftMemory.from([warm]), isNull);
  });

  test('memory does not mix units', () {
    final m = LiftMemory.from([
      SetRecord(set(0, load: 100, reps: 5, unit: 'lb', done: true), exercise, session('old', day)),
      SetRecord(set(0, load: 60, reps: 5, done: true), exercise, session('new', day.add(const Duration(days: 2)))),
    ])!;
    expect(m.best!.load, 60);
    expect(m.unit, 'kg');
  });

  test('the rep range comes from the plan note', () {
    expect(targetRangeFromNote('Target: 3 × 6–10 · 2 min rest'), (6, 10));
    expect(targetRangeFromNote('Target: 5 × 5'), (5, 5));
    expect(targetRangeFromNote('Target: 3 × 30 s'), isNull);
    expect(targetRangeFromNote(null), isNull);
  });

  group('the first working set', () {
    const note = 'Target: 3 × 6–10 · 2 min rest';
    test('adds weight when every set reached the top of the range', () {
      final sets = [set(0), set(1)];
      expect(hintFor(view(sets, note: note), sets[0], memory([(60, 10), (60, 10)])), (
        load: 62.5,
        unit: 'kg',
        reps: 6,
      ));
    });
    test('adds a rep inside the range', () {
      final sets = [set(0), set(1)];
      expect(hintFor(view(sets, note: note), sets[0], memory([(60, 8), (60, 7)])), (load: 60.0, unit: 'kg', reps: 9));
    });
    test('goes lighter after a set under the range', () {
      final sets = [set(0)];
      expect(hintFor(view(sets, note: note), sets[0], memory([(60, 5)])), (load: 55.0, unit: 'kg', reps: 6));
    });
    test('repeats last time without a plan', () {
      final sets = [set(0)];
      expect(hintFor(view(sets), sets[0], memory([(60, 8)])), (load: 60.0, unit: 'kg', reps: 8));
    });
    test('has only the target reps without a last time', () {
      final sets = [set(0)];
      expect(hintFor(view(sets, note: note), sets[0], null), (load: null, unit: null, reps: 10));
    });
  });

  test('a later set starts from the set before it, never from a ramp-up set', () {
    final sets = [
      set(0, load: 30, reps: 8, type: SetType.warmup, done: true),
      set(1),
      set(2),
    ];
    // A ramp-up of 30 kg must not become the hint of the first working set.
    expect(hintFor(view(sets), sets[1], null), noHint);
    final after = [
      sets[0],
      set(1, load: 65, reps: 7, done: true),
      set(2),
    ];
    expect(hintFor(view(after), after[2], memory([(60, 8)])), (load: 65.0, unit: 'kg', reps: 7));
  });

  test('ramp-up sets take their share of the working weight', () {
    const note = 'Target: 3 × 6–10\nRamp-up sets first: 50% × 8, 70% × 5 of your working weight';
    final sets = [set(0, type: SetType.warmup), set(1, type: SetType.warmup), set(2)];
    final m = memory([(80, 8)]);
    expect(hintFor(view(sets, note: note), sets[0], m), (load: 40.0, unit: 'kg', reps: 8));
    expect(hintFor(view(sets, note: note), sets[1], m), (load: 55.0, unit: 'kg', reps: 5));
    expect(hintFor(view(sets, note: note), sets[0], null), (load: null, unit: null, reps: 8));
    // The weight typed today wins over last time.
    final typed = [sets[0], sets[1], set(2, load: 100)];
    expect(hintFor(view(typed, note: note), typed[0], m).load, 50);
  });

  test('last time reads as one short line', () {
    String n(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : '$v';
    expect(lastTimeText(memory([(60, 10), (60, 9)]).last, n), '60 kg × 10, 9');
    expect(lastTimeText(memory([(60, 10), (62.5, 8)]).last, n), '60 × 10, 62.5 × 8 kg');
    expect(lastTimeText(memory([(null, 12), (null, 10)]).last, n), '12, 10 reps');
    expect(lastTimeText(const [], n), '');
  });
}
