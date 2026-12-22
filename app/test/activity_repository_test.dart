import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:reparc/core/dates.dart';
import 'package:reparc/data/activity_repository.dart';
import 'package:reparc/data/data_controls.dart';
import 'package:reparc/data/models.dart';
import 'package:reparc/domain/track.dart';

import 'helpers.dart';

const _mPerDeg = 6371008.8 * pi / 180;

void main() {
  List<TrackPoint> run(DateTime from, int seconds, {double startMetres = 0}) => [
    for (var s = 0; s <= seconds; s++)
      TrackPoint(
        at: from.add(Duration(seconds: s)),
        lat: 12.97 + (startMetres + s * 3) / _mPerDeg,
        lon: 77.59,
        accuracy: 5,
        altitude: 900,
      ),
  ];

  test('record, pause, resume, and finish a run', () async {
    final db = memoryDb();
    addTearDown(db.close);
    final clock = FakeClock(DateTime(2026, 3, 2, 6, 30));
    final repo = ActivityRepository(db, clock.call);

    final id = await repo.start(ActivityKind.run);
    expect(await repo.start(ActivityKind.ride), id, reason: 'Only one activity records at a time');
    final a = (await repo.live())!;
    expect((a.name, a.status), ('Morning run', ActivityStatus.recording));

    await repo.addPoints(id, run(clock.now.toUtc(), 200));
    clock.advance(const Duration(seconds: 200));
    await repo.pause(id);
    // Fixes while paused are not saved.
    expect(await repo.addPoints(id, run(clock.now.toUtc(), 10, startMetres: 900)), 0);
    clock.advance(const Duration(minutes: 5));
    await repo.resume(id);
    await repo.addPoints(id, run(clock.now.toUtc(), 100, startMetres: 2000));
    clock.advance(const Duration(seconds: 100));

    final live = (await repo.live())!;
    expect(repo.elapsed(live), const Duration(seconds: 300), reason: 'The 5 minute pause is left out');
    await repo.finish(id);

    final done = (await repo.detail(id))!;
    expect(done.activity.status, ActivityStatus.finished);
    expect(done.activity.distanceM, closeTo(900, 2), reason: '600 m + 300 m; nothing across the pause');
    expect(done.activity.movingSec, 300);
    expect(done.points.map((p) => p.segment).toSet(), {0, 1});
    expect(await repo.live(), isNull);
    expect((await repo.watchHistory().first).single.id, id);
  });

  test('export, restore, and delete include activities', () async {
    final db = memoryDb();
    addTearDown(db.close);
    final clock = FakeClock(DateTime(2026, 3, 2, 18));
    final repo = ActivityRepository(db, clock.call);
    final id = await repo.start(ActivityKind.ride);
    await repo.addPoints(id, run(clock.now.toUtc(), 60));
    await repo.finish(id);

    final controls = DataControls(db, clock.call);
    final full = await controls.exportJson(appVersion: '0.5.0');
    final tables = (jsonDecode(full) as Map)['tables'] as Map;
    expect((tables['activities'] as List).single['name'], 'Evening ride');
    expect(tables['activityPoints'] as List, hasLength(61));
    final noRoutes = jsonDecode(await controls.exportJson(appVersion: '0.5.0', scopes: {'workout'})) as Map;
    expect((noRoutes['tables'] as Map)['activityPoints'], isEmpty, reason: 'Routes only with the activity scope');

    await controls.deleteAll();
    expect(await db.select(db.activities).get(), isEmpty);
    expect(await db.select(db.activityPoints).get(), isEmpty);

    await controls.importJson(full);
    final back = (await repo.detail(id))!;
    expect(back.points, hasLength(61));
    expect(back.activity.distanceM, closeTo(180, 2));
  });

  test('deleting an activity deletes its points', () async {
    final db = memoryDb();
    addTearDown(db.close);
    final clock = FakeClock(DateTime(2026, 3, 2, 18));
    final repo = ActivityRepository(db, clock.call);
    final id = await repo.start(ActivityKind.walk);
    await repo.addPoints(id, run(clock.now.toUtc(), 30));
    await repo.delete(id);
    expect(await db.select(db.activityPoints).get(), isEmpty);
  });

  test('a live activity measures its new points and agrees with a full read', () async {
    final db = memoryDb();
    addTearDown(db.close);
    final clock = FakeClock(DateTime(2026, 3, 2, 6, 30));
    final repo = ActivityRepository(db, clock.call);
    final id = await repo.start(ActivityKind.run);
    final seen = <ActivityDetail?>[];
    final sub = repo.watchDetail(id).listen(seen.add);
    addTearDown(sub.cancel);
    Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 40));
    Future<void> agrees() async {
      await settle();
      final a = seen.last!, b = (await repo.detail(id))!;
      expect(a.points.length, b.points.length);
      expect(a.stats.distance, b.stats.distance);
      expect(a.stats.moving, b.stats.moving);
      expect([for (final x in a.stats.splits) (x.index, x.time)], [for (final x in b.stats.splits) (x.index, x.time)]);
      expect(a.activity.status, b.activity.status);
    }

    await agrees();
    expect(seen.last!.stats.distance, 0);
    final all = run(clock.now.toUtc(), 900);
    await repo.addPoints(id, all.sublist(0, 400));
    await agrees();
    final before = seen.last!;
    await repo.addPoints(id, all.sublist(500));
    await agrees();
    expect(identical(before.stats.used, seen.last!.stats.used), isFalse, reason: 'A drawing sees the change');
    expect(before.points, hasLength(400), reason: 'What was shown does not change behind the screen');
    // Fixes that arrive late are put in their place.
    await repo.addPoints(id, all.sublist(400, 500));
    await agrees();
    clock.advance(const Duration(seconds: 900));
    await repo.pause(id);
    await repo.finish(id);
    await agrees();
    expect(seen.last!.activity.distanceM, closeTo(2700, 2));
    await repo.delete(id);
    await settle();
    expect(seen.last, isNull);
  });

  test('an activity over midnight and a clock change keeps its day and its length', () async {
    final db = memoryDb();
    addTearDown(db.close);
    final clock = FakeClock(DateTime(2026, 3, 28, 23, 40));
    final repo = ActivityRepository(db, clock.call);
    final id = await repo.start(ActivityKind.walk);
    final from = clock.now.toUtc();
    await repo.addPoints(id, run(from, 1800));
    clock.advance(const Duration(minutes: 30));
    await repo.finish(id);
    final a = (await repo.detail(id))!.activity;
    expect(a.startedAt.toUtc(), from);
    expect(repo.elapsed(a), const Duration(minutes: 30));
    expect(localDayOfInstant(a.startedAt, a.utcOffsetMinutes), DateTime(2026, 3, 28), reason: 'The day it began');
    expect(a.movingSec, 1800);
  });
}
