import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reparc/activity/activity_format.dart';
import 'package:reparc/activity/activity_widgets.dart';
import 'package:reparc/activity/location_source.dart';
import 'package:reparc/activity/recorder.dart';
import 'package:reparc/activity/route_map.dart';
import 'package:reparc/app/app.dart';
import 'package:reparc/app/router.dart';
import 'package:reparc/core/charts.dart';
import 'package:reparc/core/clock.dart';
import 'package:reparc/core/palette.dart';
import 'package:reparc/core/theme.dart';
import 'package:reparc/data/activity_repository.dart';
import 'package:reparc/data/database.dart';
import 'package:reparc/data/providers.dart';
import 'package:reparc/data/settings_repository.dart';
import 'package:reparc/domain/heart.dart';
import 'package:reparc/domain/targets.dart';
import 'package:reparc/domain/track.dart';
import 'package:reparc/features/exercises/library/library.dart';
import 'package:reparc/health/health_service.dart';
import 'package:reparc/health/live_steps.dart';

import 'fake_health.dart';
import 'fake_location.dart';
import 'helpers.dart';

const _mPerDeg = 6371008.8 * pi / 180;

/// The run, walk, and ride screens in each state they can be in.
void main() {
  late AppDatabase db;
  late FakeClock clock;
  late FakeLocation gps;
  late FakeStepSensor steps;
  late FakeHealth health;
  late ProviderContainer box;
  final library = ExerciseLibrary.parse(File('assets/exercises/library.json').readAsStringSync());

  setUp(() {
    db = memoryDb();
    clock = FakeClock(DateTime(2026, 3, 2, 6, 30));
    gps = FakeLocation();
    steps = FakeStepSensor();
    health = FakeHealth();
    box = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(clock.call),
        libraryProvider.overrideWith((ref) async => library),
        locationSourceProvider.overrideWithValue(gps),
        stepSensorProvider.overrideWithValue(steps),
        healthSourceProvider.overrideWithValue(health),
      ],
    );
  });
  // A failed test leaves its page open, which would keep the database busy.
  tearDown(() => Future.any([db.close(), Future<void>.delayed(const Duration(seconds: 1))]));

  ActivityRepository repo() => box.read(activityRepoProvider);

  /// A track north at [speed] m/s, one fix a second.
  List<TrackPoint> track(int seconds, double Function(int s) speed, {double Function(int s)? height, int from = 0}) {
    var m = 0.0;
    return [
      for (var s = 0; s <= seconds; s++)
        TrackPoint(
          at: clock.now.toUtc().add(Duration(seconds: from + s)),
          lat: 12.97 + (m += s == 0 ? 0 : speed(s)) / _mPerDeg,
          lon: 77.59,
          accuracy: 5,
          altitude: height?.call(s),
        ),
    ];
  }

  /// Saves a finished activity and returns its id.
  Future<String> save(ActivityKind kind, List<TrackPoint> points, {Duration? length}) async {
    final id = await repo().start(kind);
    await repo().addPoints(id, points);
    clock.advance(length ?? (points.isEmpty ? Duration.zero : points.last.at.difference(points.first.at)));
    await repo().finish(id);
    return id;
  }

  Future<void> open(WidgetTester tester, String route, {Size size = const Size(390, 5200), double text = 1}) async {
    tester.view.physicalSize = size * 2;
    tester.view.devicePixelRatio = 2;
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.runAsync(() async {
      final s = SettingsRepository(db);
      await s.setOnboarded();
      await s.setIntroSeen();
    });
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: box,
        child: ReparcApp(router: buildRouter(initialLocation: route)),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    box.dispose();
    await tester.pump(const Duration(seconds: 1));
  }

  Future<T> real<T>(WidgetTester tester, Future<T> Function() f) async => (await tester.runAsync(f)) as T;

  testWidgets('a finished run: numbers, splits, best efforts, and predictions', (tester) async {
    // 5.4 km: 3 m/s, with the third kilometre at 4 m/s.
    final id = await real(
      tester,
      () => save(
        ActivityKind.run,
        track(1717, (s) => s > 667 && s <= 917 ? 4 : 3, height: (s) => 900 + 15 * sin(s / 150)),
      ),
    );
    await open(tester, '/workout/activity/$id');
    expect(find.text('Morning run'), findsWidgets);
    expect(find.textContaining(RegExp(r'^Monday 2 March, 6:30\sAM$')), findsOneWidget);
    expect(find.text('Distance'), findsOneWidget);
    expect(find.byType(RouteView), findsOneWidget);
    expect(find.text('Splits'), findsOneWidget);
    expect(find.text('Fastest'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'^Kilometre 3, 4:1\d /km, fastest$')), findsOneWidget);
    expect(find.text('Best efforts'), findsOneWidget);
    expect(find.text('5 km'), findsOneWidget);
    expect(find.text('Predicted times'), findsOneWidget);
    expect(find.text('Half marathon'), findsOneWidget);
    expect(find.text('Marathon'), findsNothing);
    expect(find.textContaining('stays on this phone'), findsOneWidget);
    // Not known, so not shown.
    expect(find.text('Energy'), findsNothing, reason: 'No weight in the profile');
    expect(find.text('Heart rate zones'), findsNothing, reason: 'Heart rate is off');
    expect(find.text('Heart rate'), findsNothing);
    expect(find.text('From start to finish'), findsNothing, reason: 'The same as the moving time');

    // Height has its own line on the chart.
    await tester.tap(find.text('Height'));
    await tester.pumpAndSettle();
    expect(find.text('Climbed in all, an estimate'), findsOneWidget);

    // A finger reads the pace at a place.
    await tester.tap(find.text('Pace').last);
    await tester.pumpAndSettle();
    final chart = tester.getRect(find.byType(ReadChart));
    final finger = await tester.startGesture(Offset(chart.center.dx, chart.bottom - 80));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Average. Higher is faster'), findsNothing);
    expect(find.textContaining(RegExp(r'^\d\.\d km$')), findsWidgets);
    await finger.up();
    await tester.pumpAndSettle();
    expect(find.text('Average. Higher is faster'), findsOneWidget);
    await close(tester);
  });

  testWidgets('miles: a last part under a mile is not a split', (tester) async {
    await tester.runAsync(() => SettingsRepository(db).setDistanceUnit('mi'));
    final id = await real(tester, () => save(ActivityKind.run, track(1000, (_) => 3)));
    await open(tester, '/workout/activity/$id');
    expect(find.text('Pace for each mile'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('^Mile 1, ')), findsOneWidget);
    expect(find.text('0.86 mi'), findsOneWidget);
    expect(find.text('Fastest'), findsNothing, reason: 'One mile has nothing to compare with');
    await close(tester);
  });

  testWidgets('energy and heart rate show when there is enough to work from', (tester) async {
    await tester.runAsync(() async {
      final s = SettingsRepository(db);
      await s.setProfile(const Profile(weightKg: 70, ageYears: 35));
      await s.setHealth(HealthFeature.heartRate.name, true);
    });
    final from = clock.now;
    final id = await real(tester, () => save(ActivityKind.run, track(1200, (_) => 3)));
    for (var i = 0; i <= 20; i++) {
      health.beats.add(Beat(from.add(Duration(minutes: i)), 150));
    }
    await open(tester, '/workout/activity/$id');
    // 3 m/s is 6.7 mph: 10.5 METs × 70 kg × 1/3 h = 245 kcal.
    expect(find.text('About 250 kcal'), findsOneWidget);
    expect(find.text('Heart rate zones'), findsOneWidget);
    // 3600 m in 20 minutes at 150: 1.2 m for each beat.
    expect(find.text('Metres for each heartbeat'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'^1\.2 m ')), findsOneWidget);
    await tester.tap(find.text('Heart rate'));
    await tester.pumpAndSettle();
    expect(find.text('Average. Highest 150'), findsOneWidget);
    await close(tester);
  });

  testWidgets('too few heart readings show nothing about the heart', (tester) async {
    await tester.runAsync(() => SettingsRepository(db).setHealth(HealthFeature.heartRate.name, true));
    final from = clock.now;
    final id = await real(tester, () => save(ActivityKind.run, track(1200, (_) => 3)));
    health.beats.addAll([for (var i = 0; i < 5; i++) Beat(from.add(Duration(minutes: i)), 150)]);
    await open(tester, '/workout/activity/$id');
    expect(find.text('Heart rate zones'), findsNothing);
    expect(find.text('Heart rate'), findsNothing);
    expect(find.text('Metres for each heartbeat'), findsNothing);
    await close(tester);
  });

  for (final (name, seconds) in [('no points', -1), ('a few seconds', 6)]) {
    testWidgets('$name open without an error', (tester) async {
      final points = track(seconds, (_) => 2);
      final id = await real(tester, () => save(ActivityKind.walk, points, length: const Duration(seconds: 6)));
      await open(tester, '/workout/activity/$id');
      expect(tester.takeException(), isNull);
      expect(find.text('Morning walk'), findsWidgets);
      expect(find.text('Splits'), findsNothing);
      expect(find.byType(ReadChart), findsNothing);
      expect(find.text('Energy'), findsNothing);
      await close(tester);
    });
  }

  testWidgets('how hard it was, a new name, and delete', (tester) async {
    final id = await real(tester, () => save(ActivityKind.ride, track(900, (_) => 6)));
    await open(tester, '/workout/activity/$id', size: const Size(390, 1400));
    expect(find.text('21.6'), findsWidgets, reason: '6 m/s in km/h');
    expect(find.text('Speed'), findsWidgets);
    expect(find.text('Best efforts'), findsNothing, reason: 'Only for runs');
    await tester.tap(find.text('How hard was it?'));
    await tester.pumpAndSettle();
    await tester.tapAt(tester.getCenter(find.text('Slide or tap')) + const Offset(0, 60));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.textContaining(' of 10, '), findsOneWidget);
    expect((await real(tester, () => repo().detail(id)))!.activity.effort, isNotNull);

    await tester.tap(find.byTooltip('Activity options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rename'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'To the lake');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('To the lake'), findsWidgets);

    await tester.tap(find.byTooltip('Activity options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Delete To the lake?'), findsOneWidget);
    await tester.tap(find.text('Delete').last);
    await tester.pumpAndSettle();
    expect(await real(tester, () => db.select(db.activities).get()), isEmpty);
    expect(find.text('To the lake'), findsNothing);
    await close(tester);
  });

  group('while recording', () {
    Future<String> begin(WidgetTester tester, ActivityKind kind) async {
      // Started in the test's own time, so [WidgetTester.pump] runs the
      // recorder's save timer.
      LocationAccess? access;
      box.read(recorderProvider.notifier).start(kind).then((v) => access = v).ignore();
      for (var i = 0; i < 20 && access == null; i++) {
        await tester.pump(const Duration(milliseconds: 10));
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
      }
      expect(access, LocationAccess.allowed);
      return real(tester, () async => (await repo().live())!.id);
    }

    Future<void> fixes(WidgetTester tester, List<TrackPoint> points) async {
      await tester.runAsync(() async {
        points.forEach(gps.add);
        await Future<void>.delayed(const Duration(milliseconds: 20));
      });
      clock.advance(points.last.at.difference(points.first.at));
      await tester.pump(const Duration(seconds: 4));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
      await tester.pumpAndSettle();
    }

    Color page(WidgetTester tester) => tester
        .widget<Scaffold>(find.ancestor(of: find.text('Finish'), matching: find.byType(Scaffold)).first)
        .backgroundColor!;

    testWidgets('time comes first, then distance; black while it runs', (tester) async {
      final id = await begin(tester, ActivityKind.run);
      await open(tester, '/track/$id', size: const Size(390, 844));
      expect(find.text('Searching for GPS'), findsOneWidget);
      expect(find.text('0:00'), findsOneWidget, reason: 'The clock is the large number until GPS measures');
      expect(find.text('Average /km'), findsNothing);
      expect(page(tester), Palette.work.bg);

      clock.advance(const Duration(seconds: 31));
      await tester.pump(const Duration(seconds: 1));
      expect(find.textContaining('Still no GPS'), findsOneWidget);

      await fixes(tester, track(700, (_) => 3));
      expect(find.text('GPS ready'), findsOneWidget);
      expect(find.text('2.10'), findsOneWidget);
      expect(find.text('5:33'), findsNWidgets(2), reason: 'Pace now and average');
      expect(find.text('Kilometre 2'), findsOneWidget);
      expect(find.text('Kilometre 3'), findsNothing, reason: 'Not finished yet');
      expect(find.byType(RouteView), findsOneWidget);

      await tester.tap(find.text('Pause'));
      await tester.pumpAndSettle();
      expect(page(tester), Palette.light.bg, reason: 'The look says it is paused');
      expect(find.text('Paused'), findsOneWidget);
      expect(gps.on, isFalse);
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(page(tester), Palette.work.bg);
      expect(gps.on, isTrue);
      await close(tester);
    });

    testWidgets('weak and lost GPS say so', (tester) async {
      final id = await begin(tester, ActivityKind.ride);
      await open(tester, '/track/$id', size: const Size(390, 844));
      gps.add(TrackPoint(at: clock.now.toUtc(), lat: 12.97, lon: 77.59, accuracy: 180));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(find.textContaining('Weak GPS, ±180 m'), findsOneWidget);
      gps.controller!.addError(StateError('off'));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('GPS lost. Is location on?'), findsOneWidget);
      expect(await real(tester, () => repo().live()), isNotNull, reason: 'Recording goes on');
      await close(tester);
    });

    testWidgets('nothing measured: end without a second question', (tester) async {
      final id = await begin(tester, ActivityKind.run);
      await open(tester, '/track/$id', size: const Size(390, 844));
      await tester.tap(find.text('Finish'));
      await tester.pumpAndSettle();
      expect(find.text('No distance yet'), findsOneWidget);
      expect(find.text('Save run'), findsNothing);
      await tester.tap(find.text('End without saving'));
      await tester.pumpAndSettle();
      expect(await real(tester, () => db.select(db.activities).get()), isEmpty);
      expect(gps.on, isFalse);
      await close(tester);
    });

    testWidgets('a measured run asks before it is thrown away', (tester) async {
      final id = await begin(tester, ActivityKind.run);
      await open(tester, '/track/$id', size: const Size(390, 844));
      await fixes(tester, track(100, (_) => 3));
      await tester.tap(find.text('Finish'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Discard run'));
      await tester.pumpAndSettle();
      expect(find.text('Discard this run?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(await real(tester, () => repo().live()), isNotNull);
      await close(tester);
    });

    testWidgets('an activity that is gone', (tester) async {
      await open(tester, '/track/nothing', size: const Size(390, 844));
      expect(find.text('This activity was deleted'), findsOneWidget);
      await close(tester);
    });

    testWidgets('an activity that is already saved opens its page', (tester) async {
      final id = await real(tester, () => save(ActivityKind.run, track(300, (_) => 3)));
      await open(tester, '/track/$id', size: const Size(390, 844));
      expect(find.text('Moving time'), findsOneWidget);
      await close(tester);
    });

    testWidgets('the quiet line shows the time and opens the recording', (tester) async {
      final id = await begin(tester, ActivityKind.walk);
      clock.advance(const Duration(seconds: 75));
      await open(tester, '/workout', size: const Size(390, 2000));
      expect(find.byType(LiveActivityCard), findsWidgets);
      expect(find.text('1:15'), findsWidgets);
      await tester.tap(find.byType(LiveActivityCard).first);
      await tester.pumpAndSettle();
      expect(find.text('Pause'), findsOneWidget);
      expect((await real(tester, () => repo().live()))!.id, id);
      await close(tester);
    });

    for (final (size, text) in [
      (const Size(340, 640), 1.0),
      (const Size(340, 640), 2.0),
      (const Size(844, 390), 1.0),
    ]) {
      testWidgets('fits ${size.width.round()} × ${size.height.round()} at $text text', (tester) async {
        final id = await begin(tester, ActivityKind.run);
        await open(tester, '/track/$id', size: size, text: text);
        expect(tester.takeException(), isNull);
        await fixes(tester, track(1500, (_) => 2.8));
        expect(tester.takeException(), isNull);
        await tester.tap(find.text('Pause'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Finish'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.ensureVisible(find.text('Save run'));
        await tester.tap(find.text('Save run'));
        await tester.pumpAndSettle();
        expect(find.text('Morning run'), findsWidgets);
        // The whole saved page, part by part.
        for (var i = 0; i < 30; i++) {
          await tester.drag(find.byType(CustomScrollView).last, const Offset(0, -300));
          await tester.pump(const Duration(milliseconds: 300));
          expect(tester.takeException(), isNull);
        }
        await tester.pumpAndSettle();
        await close(tester);
      });
    }
  });

  test('numbers keep their unit, and a dash stands for unknown', () {
    expect(paceOrSpeed(ActivityKind.run, metresPerSec: 4, unit: 'km'), ('4:10', '/km'));
    expect(paceOrSpeed(ActivityKind.run, metresPerSec: 4, unit: 'mi'), ('6:42', '/mi'));
    expect(paceOrSpeed(ActivityKind.ride, metresPerSec: 10, unit: 'km'), ('36.0', 'km/h'));
    expect(paceOrSpeed(ActivityKind.run, unit: 'km'), ('–', '/km'));
    expect(fmtActivityTime(const Duration(seconds: 65)), '1:05');
    expect(fmtActivityTime(const Duration(hours: 1, minutes: 2, seconds: 5)), '1:02:05');
    expect(fmtAbout(const Duration(minutes: 7, seconds: 28)), '7:30');
    expect(fmtAbout(const Duration(minutes: 19, seconds: 59)), '20:00');
    expect(fmtAbout(const Duration(minutes: 51, seconds: 40)), '52 min');
    expect(fmtAbout(const Duration(hours: 1, minutes: 59, seconds: 45)), '2 h 0 min');
    expect(heightParts(64.4, 'km'), ('64', 'm'));
    expect(heightParts(100, 'mi'), ('328', 'ft'));
    expect(fmtPlace(2412, 'km'), '2.4 km');
  });

  testWidgets('a route draws with no points, one point, and a pause', (tester) async {
    final a = track(20, (_) => 3);
    for (final points in [
      const <TrackPoint>[],
      a.take(1).toList(),
      [
        ...a,
        for (final p in a) TrackPoint(at: p.at, lat: p.lat + 0.01, lon: p.lon + 0.01, accuracy: 5, segment: 1),
      ],
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          key: UniqueKey(),
          theme: buildTheme(Palette.light),
          home: Padding(
            padding: const EdgeInsets.all(20),
            child: RouteView(points: points, label: 'The route'),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 700));
      expect(tester.takeException(), isNull);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
    box.dispose();
  });
}
