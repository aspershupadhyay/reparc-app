import 'package:flutter_test/flutter_test.dart';
import 'package:reparc/data/database.dart';
import 'package:reparc/data/models.dart';
import 'package:reparc/data/workout_repository.dart';
import 'package:reparc/domain/lifts.dart';
import 'package:reparc/domain/plates.dart';
import 'package:reparc/domain/roadmap.dart';
import 'package:reparc/domain/set_hints.dart';
import 'package:reparc/domain/week_plan.dart';
import 'package:reparc/features/workout/next_up.dart';

/// Wednesday, March 4, 2026.
final _wednesday = DateTime(2026, 3, 4);
DateTime _on(int weekday) => DateTime(2026, 3, 1 + weekday, 18);

ProgramPlan _plan(List<int> weekdays, {int days = 3}) => ProgramPlan(
  weekdays: weekdays,
  days: [for (var i = 0; i < days; i++) PlanDay(name: 'Day ${i + 1}', focus: '', items: const [])],
);

/// Each slot in a few letters: "Mon done", "Wed day 2", "Sat extra".
List<String> _read(WeekPlan w) => [
  for (final s in w.slots)
    [
      s.weekday == null ? 'any' : weekdayShort(s.weekday!),
      s.done ? (s.planned ? 'done' : 'extra') : 'day ${s.planDay! + 1}',
    ].join(' '),
];

SetRecord _set(
  int daysAgo, {
  double? load,
  int? reps,
  String unit = 'kg',
  int position = 0,
  bool warmup = false,
}) {
  final at = DateTime.utc(2026, 3, 4, 12).subtract(Duration(days: daysAgo));
  return SetRecord(
    SetEntry(
      id: 's$daysAgo-$position',
      createdAt: at,
      updatedAt: at,
      sessionExerciseId: 'x',
      position: position,
      setType: warmup ? SetType.warmup : SetType.working,
      reps: reps,
      load: load,
      loadUnit: load == null ? null : unit,
      completed: true,
    ),
    Exercise(id: 'a', name: 'Lift', createdAt: at, updatedAt: at, archived: false),
    WorkoutSession(
      id: 'w$daysAgo',
      createdAt: at,
      updatedAt: at,
      name: 'Day',
      status: SessionStatus.finished,
      startedAt: at,
      pausedMs: 0,
      utcOffsetMinutes: 0,
      timeZoneName: 'UTC',
    ),
  );
}

void main() {
  group('the week', () {
    WeekPlan week(ProgramPlan? plan, List<int> done, {int next = 0, DateTime? today, DateTime? since}) => weekPlanOf(
      plan: plan,
      nextDay: next,
      today: today ?? _wednesday,
      since: since,
      done: [for (final (i, wd) in done.indexed) (id: 's$i', day: _on(wd))],
    );

    test('a workout takes its own day, and the plan continues from there', () {
      final w = week(_plan([1, 3, 5]), [1], next: 1);
      expect(_read(w), ['Mon done', 'Wed day 2', 'Fri day 3']);
      expect((w.next, w.when, w.today, w.done, w.planned, w.finished), (1, 'Today', true, 1, 3, false));
    });

    test("Monday's workout done on Tuesday is not a missed Monday", () {
      final w = week(_plan([1, 3, 5]), [2], next: 1);
      expect(_read(w), ['Tue done', 'Wed day 2', 'Fri day 3']);
      expect(w.when, 'Today');
    });

    test('a day that passed is missed; it comes last, and only then it says so', () {
      final w = week(_plan([1, 5]), [], next: 0);
      expect(_read(w), ['Mon day 2', 'Fri day 1'], reason: 'The next workout is the one still ahead');
      expect((w.when, w.today), ('Friday', false));
      final late = week(_plan([1, 2]), []);
      expect((late.when, late.today), ('Missed on Monday', false));
    });

    test('tomorrow is named so', () {
      expect(week(_plan([1, 4]), [1], next: 1).when, 'Tomorrow');
    });

    test('a workout beyond the plan is extra, and the week stays finished', () {
      final w = week(_plan([1, 2], days: 2), [1, 2, 3], next: 0);
      expect(_read(w), ['Mon done', 'Tue done', 'Wed extra']);
      expect((w.done, w.planned, w.finished, w.when), (3, 2, true, 'Next Monday'));
    });

    test('two workouts on one day fill two planned days', () {
      final w = week(_plan([1, 3, 5]), [1, 1], next: 2);
      expect(w.done, 2);
      expect(w.slots.where((s) => !s.planned), isEmpty);
      expect(w.slots.where((s) => !s.done).single.weekday, 5);
    });

    test('days before the plan started are left out, but not one that was done', () {
      expect(_read(week(_plan([1, 3, 5]), [], since: _wednesday)), ['Wed day 1', 'Fri day 2']);
      expect(_read(week(_plan([1, 3, 5]), [1], next: 1, since: _wednesday)), ['Mon done', 'Wed day 2', 'Fri day 3']);
    });

    test('a plan that starts next week shows that week, empty', () {
      final w = week(_plan([1, 2]), [], since: _wednesday);
      expect(_read(w), ['Mon day 1', 'Tue day 2']);
      expect((w.when, w.today), ('Next Monday', false));
      expect(_read(week(_plan([1, 2]), [3], since: _wednesday)), ['Mon day 1', 'Tue day 2', 'Wed extra']);
    });

    test('only workouts of this week count, from Monday to Sunday', () {
      WeekPlan at(DateTime day) => weekPlanOf(
        plan: _plan([1, 3, 5]),
        nextDay: 0,
        today: _wednesday,
        done: [(id: 'x', day: day)],
      );
      expect(at(DateTime(2026, 3, 1, 23, 59)).done, 0, reason: 'Last Sunday');
      expect(at(DateTime(2026, 3, 2)).done, 1, reason: 'Monday at midnight');
      expect(at(DateTime(2026, 3, 8, 23, 59)).done, 1, reason: 'Sunday night');
      expect(at(DateTime(2026, 3, 9)).done, 0, reason: 'Next Monday');
    });

    test('without weekdays there is one open slot for each plan day, and no day name', () {
      final w = week(_plan([]), [2], next: 1);
      expect(_read(w), ['Tue done', 'any day 2', 'any day 3']);
      expect((w.next, w.when, w.today), (1, null, true));
      expect(_read(week(_plan([], days: 1), [1, 2])), ['Mon done', 'Tue extra']);
    });

    test('without a plan the workouts are still there', () {
      final w = week(null, [1, 3]);
      expect(_read(w), ['Mon extra', 'Wed extra']);
      expect((w.next, w.when, w.today, w.finished), (null, null, false, false));
      expect(week(_plan([1], days: 0), []).next, null);
    });

    test('the next day never points past the end of a plan that got shorter', () {
      expect(week(_plan([1, 3, 5], days: 2), [], next: 5).next, 1);
      expect(week(_plan([], days: 2), [], next: 5).slots.map((s) => s.planDay), [1, 0]);
    });
  });

  group('the next set', () {
    const bench = PlanItem(kind: ItemKind.main, exerciseId: 'bench-press', name: 'Bench', repsLow: 6, repsHigh: 8);
    DayPick pick(PlanItem item, {LoadKind kind = LoadKind.barbell, List<SetRecord>? sets, String unit = 'kg'}) =>
        pickFor(
          item,
          kind: kind,
          memory: sets == null ? null : LiftMemory.from(sets),
          unit: unit,
          bar: (kind, unit) => unit == 'lb' ? 45 : 20,
        );
    List<SetRecord> last(double? load, List<int?> reps, {String unit = 'kg'}) => [
      for (final (i, n) in reps.indexed) _set(2, load: load, reps: n, unit: unit, position: i),
    ];

    test('the first time starts from the empty bar, in the unit of the user', () {
      final p = pick(bench);
      expect((p.first, p.load, p.reps, p.value, p.effort), (true, 20, 6, '20 kg', 0));
      expect(p.why, contains('empty bar'));
      expect(pick(bench, unit: 'lb').value, '45 lb');
    });

    test('the first time invents no weight for dumbbells, machines, or body weight', () {
      for (final kind in [LoadKind.dumbbell, LoadKind.stack, LoadKind.none]) {
        final p = pick(bench, kind: kind);
        expect((p.first, p.load, p.value), (true, null, '6 reps'), reason: kind.name);
        expect(p.why, startsWith('Your first time.'));
      }
      expect(pick(bench, kind: LoadKind.none).why, isNot(contains('weight')));
    });

    test('a hold shows its time', () {
      PlanItem hold(int s) => PlanItem(kind: ItemKind.accessory, exerciseId: 'plank', name: 'Plank', seconds: s);
      expect(pick(hold(45), kind: LoadKind.none).value, '45 sec');
      expect(pick(hold(90), kind: LoadKind.none).value, '1.5 min');
    });

    test('every set at the top of the range adds one step and starts the range again', () {
      final p = pick(bench, sets: last(80, [8, 8, 8]));
      expect((p.load, p.reps, p.first), (82.5, 6, false));
      expect(p.why, '8 on every set last time, so add 2.5 kg.');
      expect(p.effort, closeTo(82.5 / p.best!, 1e-9));
    });

    test('inside the range it keeps the weight and aims one higher than the weakest set', () {
      final p = pick(bench, sets: last(80, [8, 7, 6]));
      expect((p.load, p.reps), (80, 7));
      expect(p.why, 'Same weight as last time. Aim for 7 on every set.');
      expect(pick(bench, sets: last(80, [8, 8, 7])).reps, 8, reason: 'Never past the range');
    });

    test('a set under the range goes lighter, never heavier', () {
      final p = pick(bench, sets: last(80, [6, 5]));
      expect(p.load, lessThan(80));
      expect((p.load! % 2.5, p.reps), (0, 6));
      expect(p.why, 'A set fell under 6 last time, so go a little lighter.');
    });

    test('a lift logged in pounds stays in pounds', () {
      final p = pick(bench, sets: last(185, [8, 8], unit: 'lb'));
      expect((p.unit, p.load), ('lb', 190));
      expect(p.why, endsWith('add 5 lb.'));
    });

    test('without a rep range it repeats last time', () {
      const free = PlanItem(kind: ItemKind.accessory, exerciseId: 'x', name: 'X');
      final p = pick(free, sets: last(60, [10, 9]));
      expect((p.load, p.reps, p.why), (60, 10, 'The same as last time.'));
    });

    test('body weight counts reps: one more than the weakest set', () {
      final p = pick(bench, kind: LoadKind.none, sets: last(null, [8, 7]));
      expect((p.load, p.value, p.why), (null, '8 reps', 'Last time: 8, 7. Try one more.'));
    });

    test('the lead lift is on a bar, else dumbbells, else a machine, else the first', () {
      DayPick on(LoadKind kind) => pick(bench, kind: kind);
      final press = on(LoadKind.barbell), curl = on(LoadKind.dumbbell);
      final row = on(LoadKind.stack), dip = on(LoadKind.none);
      expect(mainPick([dip, row, curl, press]), same(press));
      expect(mainPick([dip, row, curl]), same(curl));
      expect(mainPick([dip, row]), same(row));
      expect(mainPick([dip]), same(dip));
      expect(mainPick(const []), null);
    });
  });

  group('a new best', () {
    test('needs an earlier workout to beat', () {
      expect(isNewBest([_set(0, load: 80, reps: 5)], 'w0'), isFalse);
      expect(isNewBest(const [], 'w0'), isFalse);
      expect(isNewBest([_set(5, load: 80, reps: 5)], 'w0'), isFalse, reason: 'Not done in that workout');
    });

    test('is a higher estimate, not only more weight', () {
      expect(isNewBest([_set(5, load: 80, reps: 5), _set(0, load: 80, reps: 6)], 'w0'), isTrue);
      expect(isNewBest([_set(5, load: 80, reps: 5), _set(0, load: 80, reps: 5)], 'w0'), isFalse, reason: 'The same');
      expect(isNewBest([_set(5, load: 80, reps: 8), _set(0, load: 82.5, reps: 3)], 'w0'), isFalse);
    });

    test('looks only at workouts before it', () {
      final sets = [_set(9, load: 80, reps: 5), _set(5, load: 85, reps: 5), _set(0, load: 90, reps: 5)];
      expect(isNewBest(sets, 'w5'), isTrue, reason: 'It was a best on that day');
      expect(isNewBest(sets, 'w9'), isFalse);
    });

    test('leaves warm-ups out', () {
      expect(isNewBest([_set(5, load: 80, reps: 5), _set(0, load: 100, reps: 5, warmup: true)], 'w0'), isFalse);
    });

    test('compares pounds with kilograms', () {
      expect(isNewBest([_set(5, load: 100, reps: 5), _set(0, load: 200, reps: 5, unit: 'lb')], 'w0'), isFalse);
      expect(isNewBest([_set(5, load: 100, reps: 5), _set(0, load: 225, reps: 5, unit: 'lb')], 'w0'), isTrue);
    });

    test('uses the heaviest set for high reps, and reps without weight', () {
      expect(isNewBest([_set(5, load: 40, reps: 20), _set(0, load: 42.5, reps: 20)], 'w0'), isTrue);
      expect(isNewBest([_set(5, load: 40, reps: 20), _set(0, load: 40, reps: 22)], 'w0'), isFalse);
      expect(isNewBest([_set(5, reps: 12), _set(0, reps: 13)], 'w0'), isTrue);
      expect(isNewBest([_set(5, reps: 12), _set(0, reps: 12)], 'w0'), isFalse);
    });
  });

  test('a lift done on one day has a line only when one day is enough', () {
    final sets = [_set(0, load: 80, reps: 5)];
    expect(liftLines(sets, unit: 'kg'), isEmpty);
    final line = liftLines(sets, unit: 'kg', minDays: 1).single;
    expect((line.byDay.length, line.measure, line.change, line.growth), (1, LiftMeasure.oneRep, null, 0));
    expect(line.latest, line.best);
  });
}
