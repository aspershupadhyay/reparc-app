import 'package:drift/drift.dart';

import '../core/dates.dart';
import '../domain/analytics.dart';
import '../domain/load.dart';
import '../domain/track.dart';
import 'database.dart';
import 'meal_repository.dart';
import 'models.dart';
import 'watch.dart';
import 'workout_repository.dart';

/// One finished workout, run, walk, or ride, without its sets or points.
class WorkDone {
  const WorkDone({
    required this.id,
    required this.name,
    required this.kind,
    required this.day,
    required this.start,
    required this.end,
    required this.minutes,
    required this.effort,
    this.metres,
  });
  final String id;
  final String name;

  /// Null for a workout with sets.
  final ActivityKind? kind;
  final DateTime day;

  /// In UTC.
  final DateTime start;
  final DateTime end;

  /// Time without pauses.
  final double minutes;

  /// 0 to 10, or null when the person did not answer.
  final int? effort;
  final double? metres;

  bool get isLift => kind == null;
  Duration get moving => Duration(seconds: (minutes * 60).round());
  LoadItem get asLoad => LoadItem(id: id, day: day, minutes: minutes, effort: effort);
}

class AnalyticsRepository {
  AnalyticsRepository(this.db, this.workouts, this.meals);

  final AppDatabase db;
  final WorkoutRepository workouts;
  final MealRepository meals;

  Stream<ProgressSummary> watchRange(DateTime fromDay, DateTime toDay) => watchTables(
    db,
    [db.workoutSessions, db.sessionExercises, db.setEntries, db.exercises, db.mealEntries],
    () => load(fromDay, toDay),
  );

  Future<ProgressSummary> load(DateTime fromDay, DateTime toDay) async {
    // Read one extra day on each side, then filter by the day the session
    // was recorded in. Time zones can move an instant across a day line.
    final fromUtc = addDays(fromDay, -1).toUtc();
    final toUtc = addDays(toDay, 2).toUtc();
    bool inRange(DateTime day) => !day.isBefore(fromDay) && !day.isAfter(toDay);
    DateTime dayOf(WorkoutSession s) => localDayOfInstant(s.startedAt, s.utcOffsetMinutes);

    final sessions = (await workouts.sessionSummaries(
      fromUtc: fromUtc,
      toUtc: toUtc,
    )).where((s) => inRange(dayOf(s.session))).toList();
    final sets = (await workouts.completedSets(
      fromUtc: fromUtc,
      toUtc: toUtc,
    )).where((r) => inRange(dayOf(r.session))).toList();
    final mealEntries = await meals.entriesInRange(dayKey(fromDay), dayKey(toDay));
    return ProgressSummary(fromDay: fromDay, toDay: toDay, sessions: sessions, sets: sets, meals: mealEntries);
  }

  Stream<List<PersonalRecord>> watchRecords() => watchTables(
    db,
    [db.workoutSessions, db.sessionExercises, db.setEntries, db.exercises],
    workouts.heaviestLoadRecords,
  );

  /// Finished workouts and activities from [fromDay], oldest first.
  Stream<List<WorkDone>> watchWork(DateTime fromDay) =>
      watchTables(db, [db.workoutSessions, db.activities], () => work(fromDay));

  Future<List<WorkDone>> work(DateTime fromDay) async {
    final fromUtc = addDays(fromDay, -1).toUtc();
    final s = db.workoutSessions, a = db.activities;
    final (lifts, moves) = await (
      (db.select(s)
            ..where((x) => x.startedAt.isBiggerOrEqualValue(fromUtc))
            ..where((x) => x.endedAt.isNotNull())
            ..where((x) => x.status.isNotInValues([SessionStatus.active, SessionStatus.paused])))
          .get(),
      (db.select(a)
            ..where((x) => x.startedAt.isBiggerOrEqualValue(fromUtc))
            ..where((x) => x.endedAt.isNotNull())
            ..where((x) => x.status.equalsValue(ActivityStatus.finished)))
          .get(),
    ).wait;
    double minutes(DateTime start, DateTime end, int pausedMs) {
      final ms = end.difference(start).inMilliseconds - pausedMs;
      return ms <= 0 ? 0 : ms / 60000;
    }

    final out = [
      for (final x in lifts)
        WorkDone(
          id: x.id,
          name: x.name,
          kind: null,
          day: localDayOfInstant(x.startedAt, x.utcOffsetMinutes),
          start: x.startedAt,
          end: x.endedAt!,
          minutes: minutes(x.startedAt, x.endedAt!, x.pausedMs),
          effort: x.effort,
        ),
      for (final x in moves)
        WorkDone(
          id: x.id,
          name: x.name,
          kind: x.kind,
          day: localDayOfInstant(x.startedAt, x.utcOffsetMinutes),
          start: x.startedAt,
          end: x.endedAt!,
          minutes: x.movingSec != null && x.movingSec! > 0
              ? x.movingSec! / 60
              : minutes(x.startedAt, x.endedAt!, x.pausedMs),
          effort: x.effort,
          metres: x.distanceM,
        ),
    ];
    return [
      for (final w in out)
        if (!w.day.isBefore(fromDay)) w,
    ]..sort((x, y) => x.start.compareTo(y.start));
  }
}
