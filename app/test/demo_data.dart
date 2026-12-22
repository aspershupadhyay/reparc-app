import 'dart:math' as math;

import 'package:drift/drift.dart';
import 'package:reparc/core/dates.dart';
import 'package:reparc/data/body_repository.dart';
import 'package:reparc/data/database.dart';
import 'package:reparc/data/models.dart';
import 'package:reparc/data/program_repository.dart';
import 'package:reparc/data/settings_repository.dart';
import 'package:reparc/domain/heart.dart';
import 'package:reparc/domain/readiness.dart';
import 'package:reparc/domain/roadmap.dart';
import 'package:reparc/domain/sleep.dart';
import 'package:reparc/domain/targets.dart';
import 'package:reparc/domain/track.dart';
import 'package:reparc/health/health_service.dart';

import 'fake_health.dart';

/// A made-up person with weeks of records, for screens, renders, and speed
/// checks. Every value is synthetic and the same on each run.
class Demo {
  Demo(this.db, this.now, {this.weeks = 12});
  final AppDatabase db;
  final DateTime now;
  final int weeks;
  final health = FakeHealth();
  final _r = math.Random(7);
  final activityIds = <String>[], sessionIds = <String>[];
  late String programId;

  DateTime get today => dayOf(now);

  static const _days = [
    (
      'Push',
      [
        ('bench-press', 'Bench press', 70.0, 8),
        ('overhead-press', 'Overhead press', 40.0, 8),
        ('lateral-raise', 'Lateral raise', 8.0, 14),
        ('triceps-pushdown', 'Triceps pushdown', 25.0, 12),
      ],
    ),
    (
      'Pull',
      [
        ('deadlift', 'Deadlift', 110.0, 5),
        ('lat-pulldown', 'Lat pulldown', 55.0, 10),
        ('barbell-row', 'Barbell row', 55.0, 9),
        ('barbell-curl', 'Barbell curl', 25.0, 11),
      ],
    ),
    (
      'Legs',
      [
        ('back-squat', 'Back squat', 90.0, 6),
        ('romanian-deadlift', 'Romanian deadlift', 75.0, 9),
        ('leg-extension', 'Leg extension', 45.0, 12),
        ('push-up', 'Push-up', 0.0, 15),
      ],
    ),
  ];

  Future<void> fill() async {
    final settings = SettingsRepository(db);
    await settings.setOnboarded();
    await settings.setIntroSeen();
    await settings.setProfile(
      const Profile(
        sex: Sex.male,
        ageYears: 31,
        heightCm: 178,
        weightKg: 79.4,
        activity: Activity.moderate,
        goal: BodyGoal.gain,
      ),
    );
    await settings.setTargetsOn(true);
    for (final f in HealthFeature.values) {
      if (!f.writes) await settings.setHealth(f.name, true);
    }
    DateTime clock() => now;
    final plan = buildProgram(
      goal: RoadmapGoal.aesthetic,
      level: RoadmapLevel.intermediate,
      setup: GymSetup.fullGym,
      days: 4,
    );
    programId = await ProgramRepository(db, clock).adopt(plan);
    final offset = now.timeZoneOffset.inMinutes;
    await db.batch((b) {
      final t0 = now.toUtc();
      final names = <String, String>{};
      for (final (_, list) in _days) {
        for (final (id, name, _, _) in list) {
          names[id] = name;
        }
      }
      for (final e in names.entries) {
        b.insert(
          db.exercises,
          ExercisesCompanion.insert(
            id: 'ex-${e.key}',
            name: e.value,
            createdAt: t0,
            updatedAt: t0,
            catalogId: Value(e.key),
          ),
        );
      }
      final total = weeks * 7;
      var n = 0;
      for (var i = total - 1; i >= 0; i--) {
        final day = addDays(today, -i), wd = day.weekday;
        if (const [1, 3, 5].contains(wd) && !(i == 23 || i == 24)) _workout(b, day, n++, offset);
        if (wd == DateTime.sunday || wd == DateTime.wednesday && i % 2 == 0) _run(b, day, offset);
        if (i < 60 && i % 9 != 4) _food(b, day);
        if (i % 3 == 0) {
          final at = DateTime(day.year, day.month, day.day, 7, 40).toUtc();
          b.insert(
            db.bodyWeights,
            BodyWeightsCompanion.insert(
              id: 'w$i',
              day: dayKey(day),
              value: double.parse((78 + (total - i) * 0.017 + _r.nextDouble() * 0.8 - 0.4).toStringAsFixed(1)),
              unit: 'kg',
              measuredAt: at,
              createdAt: at,
              updatedAt: at,
            ),
          );
        }
      }
    });
    final body = BodyRepository(db, clock);
    for (var i = 40; i >= 1; i--) {
      await body.saveCheckIn(
        CheckIn(
          day: addDays(today, -i),
          energy: 3 + _r.nextInt(2),
          sleep: 3 + _r.nextInt(3),
          soreness: 3 + _r.nextInt(2),
          mood: 3 + _r.nextInt(3),
        ),
      );
    }
    _health();
  }

  void _workout(Batch b, DateTime day, int n, int offset) {
    final (name, list) = _days[n % 3];
    final start = DateTime(day.year, day.month, day.day, 18, 5), end = start.add(Duration(minutes: 48 + n % 9));
    if (end.isAfter(now)) return;
    final id = 's$n', at = start.toUtc();
    sessionIds.add(id);
    b.insert(
      db.workoutSessions,
      WorkoutSessionsCompanion.insert(
        id: id,
        name: name,
        status: SessionStatus.finished,
        startedAt: at,
        endedAt: Value(end.toUtc()),
        utcOffsetMinutes: offset,
        timeZoneName: 'local',
        createdAt: at,
        updatedAt: at,
        programId: Value(programId),
        programDay: Value(n % 4),
        effort: Value(addDays(today, -2).isBefore(day) ? null : 5 + n % 4),
      ),
    );
    for (final (i, (ex, _, load, reps)) in list.indexed) {
      b.insert(
        db.sessionExercises,
        SessionExercisesCompanion.insert(
          id: '$id-$i',
          sessionId: id,
          exerciseId: 'ex-$ex',
          position: i,
          createdAt: at,
          updatedAt: at,
        ),
      );
      final gain = (n ~/ 3) * (load > 60 ? 1.25 : 0.5);
      for (var s = 0; s < 4; s++) {
        b.insert(
          db.setEntries,
          SetEntriesCompanion.insert(
            id: '$id-$i-$s',
            sessionExerciseId: '$id-$i',
            position: s,
            setType: s == 0 ? SetType.warmup : SetType.working,
            createdAt: at,
            updatedAt: at,
            reps: Value(reps + (s == 3 ? -1 : 0) + _r.nextInt(2)),
            load: Value(load == 0 ? null : (s == 0 ? load * 0.6 : load + gain).roundToDouble()),
            loadUnit: Value(load == 0 ? null : 'kg'),
            completed: const Value(true),
            completedAt: Value(at.add(Duration(minutes: 4 * i + s))),
          ),
        );
      }
    }
    _beats(start, end, 112, 26);
  }

  void _run(Batch b, DateTime day, int offset) {
    final start = DateTime(day.year, day.month, day.day, 7, 10);
    final kind = day.weekday == DateTime.sunday ? ActivityKind.run : ActivityKind.walk;
    final run = kind == ActivityKind.run;
    final week = weeks - daysAgo(day) ~/ 7;
    final speed = run ? 2.75 + week * 0.02 : 1.5; // m/s
    final minutes = run ? 32 + week : 28;
    final end = start.add(Duration(minutes: minutes));
    if (end.isAfter(now)) return;
    final id = 'a${dayKey(day)}', at = start.toUtc();
    activityIds.add(id);
    // A loop around a lake, one point every five seconds.
    final points = minutes * 12;
    const lat0 = 12.9716, lon0 = 77.5946;
    final metres = speed * minutes * 60, radius = metres / (2 * math.pi * 1.4);
    b.insert(
      db.activities,
      ActivitiesCompanion.insert(
        id: id,
        kind: kind,
        name: run ? 'Morning run' : 'Morning walk',
        status: ActivityStatus.finished,
        startedAt: at,
        endedAt: Value(end.toUtc()),
        utcOffsetMinutes: offset,
        timeZoneName: 'local',
        createdAt: at,
        updatedAt: at,
        distanceM: Value(metres),
        movingSec: Value(minutes * 60),
        elevationGainM: Value(run ? 38 : 9),
        maxSpeed: Value(speed * 1.3),
        distanceSource: const Value('gps'),
        steps: Value((metres / (run ? 1.05 : 0.72)).round()),
        effort: Value(run ? 6 : 2),
      ),
    );
    // Only the newest activities keep points, so the seed stays quick.
    if (daysAgo(day) < 9) {
      for (var i = 0; i <= points; i++) {
        final a = i / points * 2 * math.pi * 1.4;
        final wobble = 1 + 0.25 * math.sin(3 * a);
        b.insert(
          db.activityPoints,
          ActivityPointsCompanion.insert(
            activityId: id,
            at: at.add(Duration(seconds: i * 5)),
            lat: lat0 + radius * wobble * math.sin(a) / 111320,
            lon: lon0 + radius * wobble * math.cos(a) / (111320 * math.cos(lat0 * math.pi / 180)),
            accuracy: 5,
            altitude: Value(900 + 12 * math.sin(a)),
            segment: 0,
          ),
        );
      }
    }
    _beats(start, end, run ? 158 - week * 0.7 : 108, run ? 10 : 6);
  }

  int daysAgo(DateTime day) => today.difference(day).inHours ~/ 24;

  void _beats(DateTime start, DateTime end, double base, double swing) {
    for (var t = start; t.isBefore(end); t = t.add(const Duration(minutes: 1))) {
      final k = t.difference(start).inMinutes;
      final warm = math.min(1, k / 5);
      health.beats.add(Beat(t, base * (0.72 + 0.28 * warm) + swing * math.sin(k / 3)));
    }
  }

  static const _menu = [
    ('slot-breakfast', 'Oats with milk', 420.0, 19.0, 62.0, 10.0, 8.0),
    ('slot-breakfast', 'Boiled eggs', 155.0, 13.0, 1.1, 11.0, 0.0),
    ('slot-lunch', 'Rice', 260.0, 5.4, 56.0, 0.6, 0.8),
    ('slot-lunch', 'Dal', 230.0, 14.0, 34.0, 4.5, 9.0),
    ('slot-lunch', 'Chicken curry', 390.0, 38.0, 9.0, 22.0, 2.0),
    ('slot-snacks', 'Banana', 105.0, 1.3, 27.0, 0.4, 3.1),
    ('slot-snacks', 'Whey shake', 130.0, 25.0, 4.0, 2.0, 0.0),
    ('slot-dinner', 'Roti', 240.0, 8.0, 46.0, 3.0, 7.0),
    ('slot-dinner', 'Paneer bhurji', 380.0, 24.0, 10.0, 27.0, 2.0),
  ];

  void _food(Batch b, DateTime day) {
    final at = day.toUtc();
    for (final (i, (slot, name, kcal, protein, carbs, fat, fibre)) in _menu.indexed) {
      // Today is only half logged.
      if (day == today && i > 5) continue;
      if (i == 6 && day.day % 3 == 0) continue;
      final k = 0.9 + _r.nextDouble() * 0.35;
      b.insert(
        db.mealEntries,
        MealEntriesCompanion.insert(
          id: 'm${dayKey(day)}-$i',
          day: dayKey(day),
          slotId: slot,
          name: name,
          source: 'User entry',
          status: day == today && i == 5 ? MealStatus.planned : MealStatus.eaten,
          timeZoneName: 'local',
          createdAt: at,
          updatedAt: at,
          energyKcal: Value(kcal),
          proteinG: Value(protein),
          carbsG: Value(carbs),
          fatG: Value(fat),
          fiberG: Value(fibre),
          amount: Value(double.parse(k.toStringAsFixed(2))),
          amountUnit: const Value('serving'),
        ),
      );
    }
  }

  void _health() {
    for (var i = 79; i >= 0; i--) {
      final day = addDays(today, -i), k = dayKey(day);
      health.steps[k] = 5200 + _r.nextInt(6200);
      health.distance[k] = health.steps[k]! * 0.72;
      health.energy[k] = 260 + _r.nextInt(380).toDouble();
      health.resting[k] = 55 - (79 - i) * 0.03 + _r.nextDouble() * 4 - 2;
      health.variability[k] = 52 + (79 - i) * 0.05 + _r.nextDouble() * 14 - 7;
      if (i % 11 == 5) continue;
      final late = day.weekday >= 6 ? 70 : 0;
      final prev = addDays(day, -1);
      var t = DateTime(prev.year, prev.month, prev.day, 23, 5).add(Duration(minutes: late + _r.nextInt(50) - 20));
      final end = DateTime(day.year, day.month, day.day, 6, 35).add(Duration(minutes: late + _r.nextInt(40) - 15));
      const cycle = [
        (SleepStage.light, 38),
        (SleepStage.deep, 26),
        (SleepStage.light, 20),
        (SleepStage.rem, 18),
        (SleepStage.awake, 4),
      ];
      for (var c = 0; t.isBefore(end); c++) {
        final (stage, min) = cycle[c % cycle.length];
        var to = t.add(Duration(minutes: min + _r.nextInt(6)));
        if (to.isAfter(end)) to = end;
        health.sleepSpans.add(SleepSpan(t, to, stage, 'Watch'));
        t = to;
      }
    }
  }
}
