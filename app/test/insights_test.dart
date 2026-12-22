import 'package:flutter_test/flutter_test.dart';
import 'package:reparc/core/dates.dart';
import 'package:reparc/data/activity_repository.dart';
import 'package:reparc/data/analytics_repository.dart';
import 'package:reparc/data/body_repository.dart';
import 'package:reparc/data/database.dart';
import 'package:reparc/data/meal_repository.dart';
import 'package:reparc/data/models.dart';
import 'package:reparc/data/workout_repository.dart';
import 'package:reparc/domain/analytics.dart';
import 'package:reparc/domain/body_trend.dart';
import 'package:reparc/domain/findings.dart';
import 'package:reparc/domain/heart.dart';
import 'package:reparc/domain/lifts.dart';
import 'package:reparc/domain/load.dart';
import 'package:reparc/domain/methods.dart';
import 'package:reparc/domain/nutrition.dart';
import 'package:reparc/domain/readiness.dart';
import 'package:reparc/domain/sleep.dart';
import 'package:reparc/domain/stats.dart';
import 'package:reparc/domain/targets.dart';
import 'package:reparc/domain/track.dart';
import 'package:reparc/features/analytics/insight_data.dart';
import 'package:reparc/health/health_service.dart';

import 'demo_data.dart';
import 'helpers.dart';

final today = DateTime(2026, 3, 4);
DateTime ago(int n) => addDays(today, -n);

SetRecord _set(int daysAgo, {double? load, int? reps, String unit = 'kg', String id = 'a', bool warmup = false}) {
  final at = DateTime.utc(2026, 3, 4, 12).subtract(Duration(days: daysAgo));
  return SetRecord(
    SetEntry(
      id: 's$daysAgo$id$load$reps',
      createdAt: at,
      updatedAt: at,
      sessionExerciseId: 'x',
      position: 0,
      setType: warmup ? SetType.warmup : SetType.working,
      reps: reps,
      load: load,
      loadUnit: load == null ? null : unit,
      completed: true,
    ),
    Exercise(id: id, name: 'Lift $id', createdAt: at, updatedAt: at, archived: false),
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
  group('lift lines', () {
    test('keep the best estimated one-rep max of each day, warm-ups out', () {
      final l = liftLines([
        _set(20, load: 100, reps: 5),
        _set(20, load: 90, reps: 5),
        _set(20, load: 200, reps: 5, warmup: true),
        _set(10, load: 105, reps: 5),
      ], unit: 'kg').single;
      expect(l.byDay.keys, [ago(20), ago(10)], reason: 'Oldest first');
      expect(
        l.byDay.values.first,
        closeTo((100 * (1 + 5 / 30) + 100 * 36 / 32) / 2, 0.01),
        reason: 'Epley and Brzycki',
      );
      expect(l.unit, 'kg');
      expect(l.latest, l.best);
    });

    test('turn pounds into the unit the person uses', () {
      final sets = [_set(9, load: 220.462, reps: 1, unit: 'lb'), _set(2, load: 100, reps: 1)];
      final l = liftLines(sets, unit: 'kg').single;
      expect(l.byDay.values.first, closeTo(l.byDay.values.last, 0.01));
      expect(liftLines(sets, unit: 'lb').single.latest, closeTo(l.latest / 0.45359237, 0.01));
    });

    test('use reps for a move without weight, and need two days', () {
      expect(liftLines([_set(3, reps: 12)], unit: 'kg'), isEmpty);
      final l = liftLines([_set(3, reps: 12), _set(1, reps: 14), _set(1, reps: 10)], unit: 'kg').single;
      expect((l.unit, l.latest), ('reps', 14));
    });

    test('sets of 12 show the heaviest weight, not a shaky estimate', () {
      final l = liftLines([_set(9, load: 40, reps: 12), _set(2, load: 45, reps: 12)], unit: 'kg').single;
      expect((l.measure, l.latest, l.isWeight), (LiftMeasure.heaviest, 45, true));
      final once = liftLines([
        for (var i = 1; i < 6; i++) _set(i * 7, load: 40, reps: i < 3 ? 10 : 12),
      ], unit: 'kg').single;
      expect(once.measure, LiftMeasure.heaviest, reason: 'Two days of five would hide the other three');
    });

    test('a change shows only when the days agree on one', () {
      final up = liftLines([for (var i = 0; i < 8; i++) _set(56 - i * 7, load: 100 + i * 2.5, reps: 5)], unit: 'kg');
      expect(up.single.change, greaterThan(15));
      final noise = liftLines([
        for (var i = 0; i < 8; i++) _set(56 - i * 7, load: i.isEven ? 100 : 104, reps: 5),
      ], unit: 'kg');
      expect(noise.single.change, isNull);
      expect(topLift(noise), isNull, reason: 'No claim from noise');
      expect(topLift([...noise, ...up]), up.single);
    });

    test('a lift that falls is never the top lift', () {
      final down = liftLines([for (var i = 0; i < 8; i++) _set(56 - i * 7, load: 120 - i * 3, reps: 5)], unit: 'kg');
      expect(down.single.change, lessThan(0));
      expect(topLift(down), isNull);
    });
  });

  group('findings', () {
    WeightPace pace(double kgPerWeek, {double at = 80}) =>
        weightPace({for (var i = 27; i >= 0; i -= 3) ago(i): at + (27 - i) / 7 * kgPerWeek}, today: today)!;
    List<String> texts(FindingInput i) => [for (final f in findingsOf(i)) f.text];

    test('nothing is said without data', () => expect(findingsOf(FindingInput(today: today)), isEmpty));

    test('a loss over 1% a week comes first and says to eat more', () {
      final f = findingsOf(
        FindingInput(today: today, pace: pace(-1.2), minutes: const ActiveMinutes(200, 0), goal: BodyGoal.lose),
      );
      expect(f.first.care, isTrue);
      expect(f.first.text, contains('Eat a little more'));
      expect(f.first.view, InsightView.body);
    });

    test('a slow loss is fine, unless the goal is to gain', () {
      expect(texts(FindingInput(today: today, pace: pace(-0.4), goal: BodyGoal.lose)).single, contains('keep muscle'));
      expect(
        texts(FindingInput(today: today, pace: pace(-0.4), goal: BodyGoal.gain)).single,
        contains('your goal is to gain'),
      );
      expect(
        texts(FindingInput(today: today, pace: pace(0.3), goal: BodyGoal.lose)).single,
        contains('your goal is to lose'),
      );
    });

    test('pounds stay pounds', () {
      expect(texts(FindingInput(today: today, unit: 'lb', pace: pace(0.45359237))).single, contains('1 lb a week'));
    });

    test('a heavier week than usual asks for an easy day', () {
      LoadItem item(int d, double minutes) => LoadItem(id: '$d', day: ago(d), minutes: minutes, effort: 5);
      final load = compareLoad([
        for (final d in [30, 23, 16, 9]) item(d, 60),
        item(2, 60),
        item(1, 90),
      ], today);
      final f = findingsOf(FindingInput(today: today, load: load)).single;
      expect(f.text, startsWith('This week is 150% heavier'));
      expect(f.care, isTrue);
    });

    test('short nights and good weeks of sleep', () {
      SleepNight night(int d, int hours) => nightsFrom([
        SleepSpan(ago(d).add(Duration(hours: 7 - hours)), ago(d).add(const Duration(hours: 7)), SleepStage.asleep, 'w'),
      ]).single;
      final short = findingsOf(
        FindingInput(today: today, age: 30, nights: [for (var i = 0; i < 6; i++) night(i, i < 4 ? 6 : 8)]),
      ).single;
      expect(short.text, 'You slept under 7 hours on 4 of 6 nights.');
      expect(short.care, isTrue);
      final good = findingsOf(
        FindingInput(today: today, age: 30, nights: [for (var i = 0; i < 5; i++) night(i, 8)]),
      ).single;
      expect(good.text, 'You slept 7 hours or more every night.');
      expect(
        findingsOf(FindingInput(today: today, nights: [night(0, 5), night(1, 5), night(2, 5)])),
        isEmpty,
        reason: 'Three nights are too few',
      );
    });

    test('protein, minutes, and missing answers', () {
      expect(texts(FindingInput(today: today, proteinHit: (0, 5))).single, contains('under your target on all 5'));
      expect(texts(FindingInput(today: today, proteinHit: (5, 5))).single, contains('every logged day'));
      expect(texts(FindingInput(today: today, proteinHit: (1, 2))), isEmpty);
      expect(
        texts(FindingInput(today: today, minutes: const ActiveMinutes(50, 40))).single,
        '20 more active minutes reach the weekly 150.',
        reason: '50 + 2 × 40 = 130',
      );
      expect(texts(FindingInput(today: today, unrated: 1, workouts: 3)).single, contains('One workout'));
    });

    test('no finding claims a cause, shouts, or ends without a full stop', () {
      final all = findingsOf(
        FindingInput(
          today: today,
          pace: pace(-1.5),
          proteinHit: (2, 6),
          minutes: const ActiveMinutes(10, 0),
          unrated: 2,
          workouts: 3,
        ),
      );
      expect(all.length, 4);
      for (final f in all) {
        expect(f.text, endsWith('.'));
        expect(f.text, isNot(contains('!')));
        expect(f.text.toLowerCase(), isNot(contains('because')));
        expect(f.basis, isNotEmpty);
      }
    });
  });

  group('whole days', () {
    NutritionTotals day(double g) => totalsOf([
      NutritionInput(
        servingAmount: 1,
        servingUnit: 'serving',
        amount: 1,
        amountUnit: 'serving',
        energyKcal: null,
        proteinG: g,
        carbsG: null,
        fatG: null,
        isEstimate: false,
        status: MealStatus.eaten,
      ),
    ]);
    test('today does not pull an average down', () {
      final m = {'2026-03-02': day(120), '2026-03-03': day(140), '2026-03-04': day(20)};
      expect(dailyAverage(wholeDays(m, '2026-03-04'), Nutrient.protein).value, 130);
      expect(wholeDays({'2026-03-04': day(20)}, '2026-03-04'), hasLength(1), reason: 'The first day still shows');
      expect(wholeDays(m, '2026-03-05'), hasLength(3));
    });
  });

  group('heart summary', () {
    final start = DateTime.utc(2026, 3, 3, 7), end = start.add(const Duration(minutes: 30));
    WorkDone work({ActivityKind? kind, double? metres}) => WorkDone(
      id: 'a',
      name: 'Run',
      kind: kind,
      day: ago(1),
      start: start,
      end: end,
      minutes: 30,
      effort: 5,
      metres: metres,
    );
    List<Beat> beats(double bpm, [int minutes = 30]) => [
      for (var i = 0; i < minutes; i++) Beat(start.add(Duration(minutes: i)), bpm),
    ];

    test('zones and minutes come from the heart when it was measured', () {
      final b = beats(150),
          s = heartSummary([
            WorkHeart(work(kind: ActivityKind.run, metres: 5000), b, beatCoverage(b, start, end)),
          ], age: 30);
      expect(s.measured, 1);
      expect(s.max!.bpm, 187, reason: '208 − 0.7 × 30');
      expect(s.zones.values.fold(Duration.zero, (a, b) => a + b).inMinutes, closeTo(30, 1));
      expect(s.minutesIn(ago(6), today).equivalent, greaterThan(0));
      expect(s.minutesIn(today, today).equivalent, 0);
      expect(s.perBeat.single.$2, closeTo(5000 / (150 * 30), 0.05));
    });

    test('a run without a heart rate still counts from its speed; a lift does not', () {
      final run = heartSummary([WorkHeart(work(kind: ActivityKind.run, metres: 5000), const [], 0)], age: 30);
      expect(run.minutesIn(ago(6), today).vigorous, closeTo(30, 0.1));
      expect((run.measured, run.zones.isEmpty, run.perBeat.isEmpty), (0, true, true));
      final lift = heartSummary([WorkHeart(work(), const [], 0)], age: 30);
      expect(lift.minutesByDay, isEmpty);
    });

    test('a few stray readings are not a measured workout', () {
      final b = beats(180, 4), s = heartSummary([WorkHeart(work(), b, beatCoverage(b, start, end))], age: 30);
      expect(s.measured, 0);
      expect(s.max!.measured, isFalse);
    });

    test('no age and no hard effort means no zones', () {
      final b = beats(110), s = heartSummary([WorkHeart(work(), b, 1)], age: null);
      expect(s.max, isNull);
      expect(s.zones, isEmpty);
    });
  });

  group('records', () {
    late AppDatabase db;
    late FakeClock clock;
    setUp(() {
      db = memoryDb();
      clock = FakeClock(DateTime(2026, 3, 4, 18));
    });
    tearDown(() => db.close());

    test('a check-in is one a day: a second one replaces it', () async {
      final repo = BodyRepository(db, clock.call);
      CheckIn c(int energy) => CheckIn(day: today, energy: energy, sleep: 3, soreness: 3, mood: 3);
      await repo.saveCheckIn(c(2));
      await repo.saveCheckIn(c(5));
      expect((await repo.watchCheckIns(ago(7)).first).single.energy, 5);
      await expectLater(repo.saveCheckIn(c(6)), throwsStateError);
      await expectLater(repo.saveCheckIn(c(0)), throwsStateError);
      await repo.deleteCheckIn(today);
      expect(await repo.watchCheckIns(ago(7)).first, isEmpty);
    });

    test('work lists finished lifts and activities with their effort, minus pauses', () async {
      final workouts = WorkoutRepository(db, clock.call), moves = ActivityRepository(db, clock.call);
      final repo = AnalyticsRepository(db, workouts, MealRepository(db, clock.call));
      final id = await workouts.startSession();
      clock.advance(const Duration(minutes: 20));
      await workouts.pause(id);
      clock.advance(const Duration(minutes: 10));
      await workouts.resume(id);
      expect(await repo.work(ago(3)), isEmpty, reason: 'A workout that runs is not done');
      clock.advance(const Duration(minutes: 20));
      await workouts.end(id, finished: true);
      final run = await moves.start(ActivityKind.run, gps: false);
      clock.advance(const Duration(minutes: 25));
      await moves.finish(run);

      var w = await repo.work(ago(3));
      expect(w.map((x) => x.isLift), [true, false]);
      expect(w.first.minutes, closeTo(40, 0.1));
      expect(w.first.effort, isNull, reason: 'No answer is not an easy workout');
      expect(w.first.asLoad.load, isNull);
      await workouts.setSessionEffort(id, 7);
      await moves.setEffort(run, 4);
      w = await repo.work(ago(3));
      expect(w.map((x) => x.effort), [7, 4]);
      expect(w.first.asLoad.load, closeTo(280, 1));
      expect(await repo.work(addDays(today, 1)), isEmpty);
    });

    test('three months of records are read in well under a second', () async {
      final demo = Demo(db, DateTime(2026, 3, 4, 18, 20));
      await demo.fill();
      final repo = AnalyticsRepository(db, WorkoutRepository(db, clock.call), MealRepository(db, clock.call));
      final t = Stopwatch()..start();
      final work = await repo.work(ago(84));
      final s = await repo.load(ago(89), today);
      final lines = liftLines(s.sets, unit: 'kg');
      expect(t.elapsedMilliseconds, lessThan(900));
      expect(work.length, greaterThan(40));
      expect(lines.length, 12);
      expect(topLift(lines), isNotNull);
    });
  });

  test('a sleep record from Android is read, and a broken one is skipped', () {
    final a = DateTime(2026, 3, 3, 23), b = DateTime(2026, 3, 4, 1);
    final s = sleepSpanFrom({
      'start': a.millisecondsSinceEpoch,
      'end': b.millisecondsSinceEpoch,
      'stage': 'deep',
      'source': 'Watch',
    })!;
    expect((s.start, s.end, s.stage, s.source), (a, b, SleepStage.deep, 'Watch'));
    expect(sleepSpanFrom({'start': 1, 'end': 2, 'stage': 'new kind', 'source': 'x'})!.stage, SleepStage.asleep);
    expect(sleepSpanFrom({'start': 1}), isNull);
    expect(sleepSpanFrom({'start': 'x', 'end': 2, 'stage': 'rem', 'source': 'x'}), isNull);
  });

  test('every method says how it works, its limits, and links to a secure page', () {
    expect({for (final m in methods) m.id}, hasLength(methods.length));
    for (final m in methods) {
      expect(m.how.length, greaterThan(40), reason: m.id);
      expect(m.limits, isNotEmpty, reason: m.id);
      expect(m.sources.isNotEmpty || m.ownRule, isTrue, reason: '${m.id} needs a source or says it is our own');
      for (final s in m.sources) {
        expect(s.url, startsWith('https://'));
      }
    }
  });

  test('a spread needs at least two values', () => expect(sdOf([3]), 0));
}
