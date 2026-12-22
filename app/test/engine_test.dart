import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:reparc/core/dates.dart';
import 'package:reparc/domain/body_trend.dart';
import 'package:reparc/domain/efforts.dart';
import 'package:reparc/domain/heart.dart';
import 'package:reparc/domain/load.dart';
import 'package:reparc/domain/methods.dart';
import 'package:reparc/domain/nutrition.dart';
import 'package:reparc/domain/readiness.dart';
import 'package:reparc/domain/sleep.dart';
import 'package:reparc/domain/stats.dart';
import 'package:reparc/domain/targets.dart';
import 'package:reparc/domain/track.dart';

final today = DateTime(2026, 6, 30);
DateTime ago(int n) => addDays(today, -n);

/// [count] days ending [end] days ago, with values from [f].
Map<DateTime, double> series(int count, double Function(int i) f, {int end = 0}) => {
  for (var i = 0; i < count; i++) ago(end + count - 1 - i): f(i),
};

SleepNight night(DateTime wakeDay, {int bed = 23, double hours = 8, String source = 'Watch'}) {
  final start = bed >= 12
      ? DateTime(wakeDay.year, wakeDay.month, wakeDay.day - 1, bed)
      : DateTime(wakeDay.year, wakeDay.month, wakeDay.day, bed);
  final end = start.add(Duration(minutes: (hours * 60).round()));
  return SleepNight(day: wakeDay, spans: [SleepSpan(start, end, SleepStage.asleep, source)], source: source);
}

void main() {
  group('baseline', () {
    test('uses the 60 days before this week and half a standard deviation', () {
      final v = {...series(60, (i) => i.isEven ? 50 : 54, end: 7), ...series(7, (_) => 90)};
      final b = baselineOf(v, today: today)!;
      expect(b.mean, closeTo(52, 1e-9));
      expect(b.days, 60);
      expect(b.half, closeTo(sdOf([for (var i = 0; i < 60; i++) i.isEven ? 50.0 : 54.0]) / 2, 1e-9));
    });

    test('says nothing before 14 days, and a missing day is not a zero', () {
      expect(baselineOf(series(13, (_) => 50, end: 7), today: today), isNull);
      final b = baselineOf(series(14, (_) => 50, end: 7), today: today)!;
      expect(b.mean, 50);
      expect(b.half, 0);
      expect(baselineOf(series(14, (_) => 50, end: 7), today: today, minHalf: 1)!.half, 1);
    });

    test('a week needs three readings', () {
      expect(weekAverage(series(2, (_) => 5), today), isNull);
      expect(weekAverage(series(3, (i) => i.toDouble()), today)!.mean, 1);
      expect(weekAverage(series(20, (i) => i.toDouble()), today)!.days, 7);
    });
  });

  group('trend line', () {
    test('finds an exact slope, over a clock change too', () {
      final v = {for (var i = 0; i < 30; i++) DateTime(2026, 3, 15 + i): 100 + 0.1 * i};
      final t = trendLine(v)!;
      expect(t.perDay, closeTo(0.1, 1e-9));
      expect(t.days, 29);
      expect(t.change, closeTo(2.9, 1e-9));
      expect(t.isClear, isTrue);
    });

    test('scatter with no slope is not called a change', () {
      final r = math.Random(4);
      expect(trendLine(series(30, (_) => 80 + r.nextDouble()))!.isClear, isFalse);
    });

    test('needs four points over two weeks', () {
      expect(trendLine(series(3, (i) => i.toDouble())), isNull);
      expect(trendLine(series(10, (i) => i.toDouble())), isNull);
      expect(trendLine({}), isNull);
    });

    test('smoothing keeps the length and never leaves the range', () {
      final s = smooth([1, 9, 1, 9, 1]);
      expect(s, hasLength(5));
      expect(s.every((v) => v >= 1 && v <= 9), isTrue);
      expect(smooth([]), isEmpty);
    });
  });

  group('sleep', () {
    DateTime t(int d, int h, [int m = 0]) => DateTime(2026, 6, d, h, m);

    test('counts asleep time once, without time awake', () {
      final n = nightsFrom([
        SleepSpan(t(1, 23), t(2, 2), SleepStage.light, 'Watch'),
        SleepSpan(t(2, 2), t(2, 2, 30), SleepStage.awake, 'Watch'),
        SleepSpan(t(2, 2, 30), t(2, 4), SleepStage.deep, 'Watch'),
        SleepSpan(t(2, 3, 30), t(2, 6), SleepStage.rem, 'Watch'),
      ]).single;
      expect(n.day, DateTime(2026, 6, 2));
      expect(n.asleepMin, 3 * 60 + 90 + 120);
      expect(n.inBedMin, 7 * 60);
      expect(n.stageMin(SleepStage.awake), 30);
    });

    test('two devices for one night are never added up', () {
      final n = nightsFrom([
        SleepSpan(t(1, 22, 30), t(2, 7), SleepStage.asleep, 'Phone'),
        SleepSpan(t(1, 23), t(2, 3), SleepStage.light, 'Watch'),
        SleepSpan(t(2, 3), t(2, 6, 30), SleepStage.deep, 'Watch'),
      ]).single;
      expect(n.source, 'Watch');
      expect(n.asleepMin, 450);
    });

    test('a device that saw a piece of the night does not win with stages', () {
      final n = nightsFrom([
        SleepSpan(t(1, 23), t(2, 7), SleepStage.asleep, 'Phone'),
        SleepSpan(t(2, 5), t(2, 7), SleepStage.deep, 'Watch'),
      ]).single;
      expect(n.source, 'Phone');
      expect(n.asleepMin, 480);
    });

    test('a nap is not the night, and an hour is the least', () {
      final n = nightsFrom([
        SleepSpan(t(1, 23), t(2, 6), SleepStage.asleep, 'Watch'),
        SleepSpan(t(2, 14), t(2, 15, 30), SleepStage.asleep, 'Watch'),
        SleepSpan(t(3, 14), t(3, 14, 40), SleepStage.asleep, 'Watch'),
      ]);
      expect(n, hasLength(1));
      expect(n.single.hours, 7);
    });

    test('lying awake before and after is not part of the night', () {
      final n = nightsFrom([
        SleepSpan(t(1, 22), t(1, 23), SleepStage.awake, 'Watch'),
        SleepSpan(t(1, 23), t(2, 6), SleepStage.asleep, 'Watch'),
        SleepSpan(t(2, 6), t(2, 7), SleepStage.awake, 'Watch'),
      ]).single;
      expect(n.inBedMin, 420);
    });

    test('regularity is 100 for the same sleep and lower for shifted nights', () {
      final same = [for (var i = 0; i < 14; i++) night(ago(i))];
      expect(sleepRegularity(same, today: today)!.value, 100);
      final shifted = [for (var i = 0; i < 14; i++) night(ago(i), bed: i.isEven ? 22 : 2)];
      // Four of 24 hours differ at each end: 8 of 24 hours out of step.
      expect(sleepRegularity(shifted, today: today)!.value, closeTo(-100 + 200 * 16 / 24, 0.01));
      expect(sleepRegularity([for (var i = 0; i < 5; i++) night(ago(i))], today: today), isNull);
      expect(sleepRegularity([for (var i = 0; i < 14; i += 2) night(ago(i))], today: today), isNull);
    });

    test('usual times go over midnight without breaking', () {
      final u = usualTimes([night(ago(0), bed: 23), night(ago(1), bed: 0), night(ago(2), bed: 1)])!;
      expect(u.bedMinute, 0);
      expect(u.wakeMinute, 8 * 60);
      expect(usualTimes([night(today)]), isNull);
    });

    test('hours to aim for follow age', () {
      expect(sleepRange(15), (low: 8.0, high: 10.0));
      expect(sleepRange(30).low, 7);
      expect(sleepRange(70).high, 8);
      expect(sleepRange(null).low, 7);
      final a = sleepAverage(
        [for (var i = 0; i < 4; i++) night(ago(i), hours: i == 0 ? 5 : 8)],
        today: today,
        age: 30,
      )!;
      expect(a.hours, 7.25);
      expect(a.short, 1);
    });
  });

  group('heart', () {
    test('highest rate comes from age until a higher one is measured', () {
      expect(maxRateFromAge(30), 187);
      expect(maxRate(age: 30, measured: 170)!.measured, isFalse);
      expect(maxRate(age: 30, measured: 193)!.bpm, 193);
      expect(maxRate(age: 30, measured: 240)!.bpm, 187, reason: 'a sensor fault');
      expect(maxRate(age: null, measured: 180)!.bpm, 180);
      expect(maxRate(age: null), isNull);
    });

    test('zones cover 50% and up with no gap', () {
      expect(HeartZone.of(99, 200), isNull);
      expect(HeartZone.of(100, 200), HeartZone.z1);
      expect(HeartZone.of(120, 200), HeartZone.z2);
      expect(HeartZone.of(179.9, 200), HeartZone.z4);
      expect(HeartZone.of(210, 200), HeartZone.z5);
      expect(HeartZone.z1.range(200), (100, 119));
      expect(HeartZone.z5.range(200), (180, 200));
    });

    List<Beat> beats(int n, double bpm, {int step = 60}) => [
      for (var i = 0; i < n; i++) Beat(DateTime(2026, 6, 1, 8).add(Duration(seconds: i * step)), bpm),
    ];

    test('zone time adds up and a lost pulse is not counted', () {
      final b = beats(31, 150);
      expect(zoneTimes(b, 200), {HeartZone.z3: const Duration(minutes: 30)});
      final gap = [b.first, Beat(b.first.at.add(const Duration(minutes: 20)), 150)];
      expect(zoneTimes(gap, 200)[HeartZone.z3], const Duration(minutes: 1));
      expect(zoneTimes([], 200), isEmpty);
    });

    test('coverage shows how much of a workout has readings', () {
      final start = DateTime(2026, 6, 1, 8);
      expect(beatCoverage(beats(60, 120), start, start.add(const Duration(hours: 1))), 1);
      expect(beatCoverage(beats(30, 120), start, start.add(const Duration(hours: 1))), closeTo(0.5, 0.02));
      expect(beatCoverage([], start, start.add(const Duration(hours: 1))), 0);
    });

    test('active minutes: vigorous counts twice', () {
      final end = DateTime(2026, 6, 1, 8, 10);
      final m = minutesFromHeart(beats(10, 130), 200, end: end);
      expect((m.moderate, m.vigorous), (10.0, 0.0));
      final v = minutesFromHeart(beats(10, 160), 200, end: end);
      expect(v.equivalent, 20);
      expect(minutesFromHeart(beats(10, 100), 200, end: end).equivalent, 0);
    });

    test('active minutes from speed', () {
      const h = Duration(minutes: 30);
      expect(minutesFromSpeed(ActivityKind.run, metres: 5000, moving: h).vigorous, 30);
      expect(minutesFromSpeed(ActivityKind.walk, metres: 2500, moving: h).moderate, 30);
      expect(minutesFromSpeed(ActivityKind.walk, metres: 1000, moving: h).equivalent, 0);
      expect(minutesFromSpeed(ActivityKind.ride, metres: 6000, moving: h).moderate, 30);
      expect(minutesFromSpeed(ActivityKind.ride, metres: 10000, moving: h).vigorous, 30);
      expect(minutesFromSpeed(ActivityKind.run, metres: 0, moving: Duration.zero).equivalent, 0);
    });

    test('fitness is a range, and only from sane inputs', () {
      final f = fitnessEstimate(max: maxRate(age: 30, measured: 190), resting: 50)!;
      expect(f.vo2max, closeTo(58.14, 0.01));
      expect(f.low, lessThan(f.vo2max));
      expect(fitnessEstimate(max: maxRate(age: 30), resting: 60)!.error, greaterThanOrEqualTo(4.7));
      expect(fitnessEstimate(max: null, resting: 50), isNull);
      expect(fitnessEstimate(max: maxRate(age: 30), resting: 0), isNull);
    });

    test('metres for each heartbeat is distance over beats', () {
      expect(metresPerBeat(metres: 5000, moving: const Duration(minutes: 25), beats: beats(25, 160)), 1.25);
      expect(metresPerBeat(metres: 500, moving: const Duration(minutes: 25), beats: beats(25, 160)), isNull);
    });
  });

  group('load', () {
    LoadItem w(int daysAgo, {int? effort = 5, double min = 60}) =>
        LoadItem(day: ago(daysAgo), minutes: min, effort: effort);

    test('a week is minutes times effort, with rest days as zero', () {
      final k = loadWeek([w(0), w(2, effort: 8, min: 30), w(7)], today);
      expect(k.total, 300 + 240);
      expect(k.items, 2);
      expect(k.byDay.where((d) => d == 0), hasLength(5));
      final m = meanOf(k.byDay), sd = sdOf(k.byDay);
      expect(k.monotony, closeTo(m / sd, 1e-9));
      expect(k.strain, closeTo(k.total * m / sd, 1e-6));
    });

    test('an unrated workout is missing, not zero', () {
      final k = loadWeek([w(0), w(1, effort: null)], today);
      expect(k.rated, 1);
      expect(k.isComplete, isFalse);
      expect(compareLoad([w(0), w(1, effort: null), for (var i = 7; i < 35; i += 2) w(i)], today).state, isNull);
    });

    test('compares with three or more of the four weeks before', () {
      final steady = [for (var i = 7; i < 35; i += 2) w(i)];
      expect(compareLoad([...steady, w(0), w(2), w(4), w(6)], today).state, Against.within);
      expect(compareLoad([...steady, for (var i = 0; i < 7; i++) w(i, effort: 9)], today).state, Against.above);
      expect(compareLoad([...steady, w(0, min: 20)], today).state, Against.below);
      expect(compareLoad([w(0), w(8), w(16)], today).usual, isNull);
      expect(compareLoad([], today).week.monotony, isNull);
    });

    test('the effort scale has a word for each answer', () => expect(effortWords, hasLength(11)));
  });

  group('readiness', () {
    CheckIn c(int daysAgo, int v, {bool unwell = false}) =>
        CheckIn(day: ago(daysAgo), energy: v, sleep: v, soreness: v, mood: v, unwell: unwell);
    final goodNights = [for (var i = 0; i < 10; i++) night(ago(i))];

    test('says so when there is not enough', () {
      expect(readinessOf(ReadinessInput(today: today)).verdict, Verdict.unknown);
      expect(readinessOf(ReadinessInput(today: today, checkIns: [c(0, 4)])).verdict, Verdict.unknown);
    });

    test('all normal is ready', () {
      final r = readinessOf(ReadinessInput(today: today, checkIns: [c(0, 4)], nights: goodNights));
      expect(r.verdict, Verdict.ready);
      expect(r.low, isEmpty);
    });

    test('one low signal keeps reps in hand, two make it easy', () {
      final one = readinessOf(ReadinessInput(today: today, checkIns: [c(0, 2)], nights: goodNights));
      expect(one.verdict, Verdict.steady);
      expect(one.advice, contains('You feel worse than usual.'));
      final two = readinessOf(
        ReadinessInput(today: today, checkIns: [c(0, 2)], nights: [night(today, hours: 5)]),
      );
      expect(two.verdict, Verdict.easy);
    });

    test('HRV under the band asks for an easy day on its own', () {
      final hrv = {...series(60, (i) => i.isEven ? 60 : 66, end: 7), ...series(7, (_) => 40)};
      final r = readinessOf(ReadinessInput(today: today, checkIns: [c(0, 4)], nights: goodNights, hrvMs: hrv));
      expect(r.verdict, Verdict.easy);
      expect(r.low.single.kind, SignalKind.hrv);
      expect(r.low.single.value, '40 ms');
    });

    test('a higher resting heart rate is low, a lower one is fine', () {
      Map<DateTime, double> rhr(double week) => {
        ...series(60, (i) => i.isEven ? 54 : 56, end: 7),
        ...series(7, (_) => week),
      };
      Signal s(double v) => readinessOf(
        ReadinessInput(today: today, restingBpm: rhr(v)),
      ).signals.single;
      expect(s(60).state, SignalState.low);
      expect(s(55.5).state, SignalState.good, reason: 'inside one beat');
      expect(s(50).state, SignalState.good);
      expect(s(60).hasBand, isTrue);
    });

    test('feeling unwell beats everything', () {
      final r = readinessOf(ReadinessInput(today: today, checkIns: [c(0, 5, unwell: true)], nights: goodNights));
      expect(r.verdict, Verdict.rest);
    });

    test('a watch with few days is learning, not normal', () {
      final r = readinessOf(ReadinessInput(today: today, hrvMs: series(5, (_) => 50), hasRestingSource: true));
      expect(r.signals.map((s) => s.state).toSet(), {SignalState.learning});
      expect(r.signals.first.have, 5);
      expect(r.verdict, Verdict.unknown);
    });

    test('hours read as people say them', () {
      expect(fmtHours(7), '7 h');
      expect(fmtHours(7.25), '7 h 15 min');
      expect(fmtHours(6.999), '7 h');
    });
  });

  group('weight and energy', () {
    test('pace is a share of body weight', () {
      final p = weightPace(series(28, (i) => 80 - 0.08 * i), today: today)!;
      expect(p.kgPerWeek, closeTo(-0.56, 1e-6));
      expect(p.percentPerWeek, closeTo(-0.7, 1e-6));
    });

    test('real maintenance is intake less the change in weight', () {
      final m = realMaintenance(
        kcalByDay: series(28, (_) => 2000, end: 1),
        kgByDay: series(28, (i) => 80 - 0.05 * i),
        today: today,
      )!;
      expect(m.kcal, closeTo(2000 + 0.05 * 7700, 0.5));
      expect(m.error, 50, reason: 'never claims to be exact');
      expect(m.loggedDays, 28);
    });

    test('real maintenance needs enough, and leaves out half-logged days', () {
      expect(
        realMaintenance(kcalByDay: series(13, (_) => 2000, end: 1), kgByDay: series(28, (_) => 80), today: today),
        isNull,
      );
      expect(
        realMaintenance(kcalByDay: series(28, (_) => 2000, end: 1), kgByDay: series(5, (_) => 80), today: today),
        isNull,
      );
      final m = realMaintenance(
        kcalByDay: series(28, (i) => i % 4 == 0 ? 300 : 2400, end: 1),
        kgByDay: series(28, (_) => 80),
        today: today,
      )!;
      expect(m.kcal, closeTo(2400, 1));
      expect(m.loggedDays, 21);
    });
  });

  group('safe targets', () {
    Profile p({Sex sex = Sex.female, int age = 30, double kg = 60, double cm = 165, BodyGoal goal = BodyGoal.lose}) =>
        Profile(sex: sex, ageYears: age, weightKg: kg, heightCm: cm, activity: Activity.sedentary, goal: goal);
    Target? energy(Profile x) => dailyTargets(x).where((t) => t.nutrient == Nutrient.energy).firstOrNull;

    test('never under the floor', () {
      final t = energy(p(kg: 48, cm: 150, age: 60))!;
      expect(t.amount, 1200);
      expect(t.note, SafetyNote.floor);
      expect(energy(p(sex: Sex.male, kg: 55, cm: 170, age: 70))!.amount, greaterThanOrEqualTo(1500));
    });

    test('no weight loss for someone underweight', () {
      final x = p(kg: 50, cm: 175);
      final t = energy(x)!;
      expect(bmi(50, 175), lessThan(underweightBmi));
      expect(t.note, SafetyNote.underweight);
      expect(t.amount, closeTo(maintenanceEnergy(x), 5));
    });

    test('no energy target under 18, but protein stays', () {
      final t = dailyTargets(p(age: 16));
      expect(t.map((x) => x.nutrient), [Nutrient.protein]);
    });

    test('a usual profile has no note', () => expect(energy(p())!.note, isNull));
  });

  group('best efforts', () {
    /// A straight run east on the equator at [speed] m/s, one fix a second.
    List<TrackPoint> run(int seconds, double Function(int s) speed, {int Function(int s)? segment}) {
      const perDegree = 111195.08;
      var m = 0.0;
      return [
        for (var s = 0; s <= seconds; s++)
          TrackPoint(
            at: DateTime.utc(2026, 6, 1, 6).add(Duration(seconds: s)),
            lat: 0,
            lon: (m += s == 0 ? 0 : speed(s)) / perDegree,
            accuracy: 4,
            segment: segment?.call(s) ?? 0,
          ),
      ];
    }

    test('finds the fast kilometre', () {
      final pts = run(1200, (s) => s > 400 && s <= 700 ? 4 : 2.5);
      final total = 900 * 2.5 + 300 * 4.0;
      final b = bestEffort(pts, 1000, total: total)!;
      expect(b.time.inSeconds, closeTo(250, 1));
      expect(b.startMetre, inInclusiveRange(990, 1210));
      expect(bestEffort(pts, 5000, total: total), isNull);
    });

    test('does not run through a pause', () {
      final pts = run(500, (_) => 3, segment: (s) => s < 250 ? 0 : 1);
      expect(bestEffort(pts, 1000, total: 1500), isNull);
      expect(bestEffort(pts, 700, total: 1500)!.time.inSeconds, closeTo(233, 2));
    });

    test('Riegel up to a half marathon and no further', () {
      const five = BestEffort(5000, Duration(minutes: 25), 0);
      expect(predictTime(five, 10000)!.inSeconds, closeTo(1500 * math.pow(2, 1.06), 1));
      expect(predictTime(five, 21097.5), isNotNull);
      expect(predictTime(five, 42195), isNull);
      expect(predictTime(const BestEffort(1000, Duration(minutes: 4), 0), 10000), isNull, reason: 'too far away');
      expect(predictTime(const BestEffort(1000, Duration(minutes: 3), 0), 1609.344), isNull, reason: 'too short');
    });

    test('finds an effort that begins between two fixes and crosses a slow part', () {
      // 4 m/s, a one-minute walk at 1.5 m/s, then 4 m/s again.
      final pts = run(900, (s) => s > 420 && s <= 480 ? 1.5 : 4);
      final total = 840 * 4 + 60 * 1.5;
      expect(bestEffort(pts, 1000, total: total)!.time.inSeconds, 250);
      // Any 3 km needs the slow minute: 60 s for 90 m, 2910 m at 4 m/s.
      expect(bestEffort(pts, 3000, total: total)!.time.inMilliseconds, closeTo((60 + 2910 / 4) * 1000, 1500));
      expect(bestEffort(const [], 1000, total: 0), isNull);
      expect(bestEffort(pts.take(1).toList(), 1000, total: 1000), isNull);
    });

    test('predictions start from the longest effort that is long enough', () {
      const e = [
        BestEffort(1000, Duration(minutes: 4), 0),
        BestEffort(5000, Duration(minutes: 25), 0),
      ];
      final r = raceTimes(e)!;
      expect(r.from.metres, 5000);
      expect(r.times.map((x) => x.$1), [10000, 21097.5]);
      expect(raceTimes(const []), isNull);
      expect(raceTimes(const [BestEffort(1000, Duration(seconds: 200), 0)]), isNull, reason: 'under 3.5 minutes');
      expect(raceTimes(const [BestEffort(21097.5, Duration(hours: 2), 0)]), isNull, reason: 'no marathon');
    });
  });

  group('energy of an activity', () {
    double? kcal(ActivityKind k, double mph, {int minutes = 60, double? kg = 70}) => activityEnergy(
      k,
      metres: mph * 1609.344 * minutes / 60,
      moving: Duration(minutes: minutes),
      weightKg: kg,
    );

    test('is METs times weight times hours, from the 2024 Compendium', () {
      expect(kcal(ActivityKind.run, 6.01), closeTo(9.3 * 70, 0.1), reason: 'code 12050');
      expect(kcal(ActivityKind.run, 7.01, minutes: 30), closeTo(11.0 * 35, 0.1), reason: 'code 12070');
      expect(kcal(ActivityKind.walk, 3.01), closeTo(3.8 * 70, 0.1), reason: 'code 17190');
      expect(kcal(ActivityKind.ride, 13), closeTo(8.0 * 70, 0.1), reason: 'code 01030');
    });

    test('is missing, not zero, when it cannot be known', () {
      expect(kcal(ActivityKind.run, 6, kg: null), isNull);
      expect(kcal(ActivityKind.run, 6, minutes: 4), isNull);
      expect(kcal(ActivityKind.run, 0), isNull);
      expect(kcal(ActivityKind.run, 2), isNull, reason: 'slower than any run in the table');
      expect(kcal(ActivityKind.walk, 7), isNull, reason: 'faster than any walk in the table');
    });
  });

  test('every method has a limit, plain text, and a source or says it is our own rule', () {
    expect(methods.map((m) => m.id).toSet(), hasLength(methods.length));
    for (final m in methods) {
      expect(m.how, isNotEmpty);
      expect(m.limits, isNotEmpty, reason: m.id);
      for (final s in m.sources) {
        expect(Uri.parse(s.url).isScheme('https'), isTrue, reason: s.url);
      }
      if (m.sources.isEmpty) expect(m.ownRule || m.id == 'strength', isTrue, reason: m.id);
    }
    expect(methodOf('hrv').title, 'Heart rate variability');
  });
}
