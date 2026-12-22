import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reparc/app/app.dart';
import 'package:reparc/app/router.dart';
import 'package:reparc/core/clock.dart';
import 'package:reparc/data/database.dart';
import 'package:reparc/data/providers.dart';
import 'package:reparc/data/settings_repository.dart';
import 'package:reparc/domain/sleep.dart';
import 'package:reparc/features/exercises/library/library.dart';
import 'package:reparc/health/health_service.dart';
import 'package:reparc/health/live_steps.dart';

import 'fake_health.dart';
import 'helpers.dart';

void main() {
  late AppDatabase db;
  late FakeHealth health;
  late FakeStepSensor sensor;
  final library = ExerciseLibrary.parse(File('assets/exercises/library.json').readAsStringSync());

  setUp(() {
    db = memoryDb();
    health = FakeHealth()
      ..steps = {'2026-03-01': 8000, '2026-03-02': 4321}
      ..distance = {'2026-03-01': 6000, '2026-03-02': 3250};
    sensor = FakeStepSensor();
  });
  tearDown(() => db.close());

  Future<void> pumpApp(WidgetTester tester, String at) async {
    // Tall enough that every card is built without scrolling.
    tester.view.physicalSize = const Size(1170, 9000);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.runAsync(() async {
      final s = SettingsRepository(db);
      await s.setHealth('steps', true);
      await s.setHealth('distance', true);
      await s.setOnboarded();
      await s.setIntroSeen();
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(() => DateTime(2026, 3, 2, 18)),
          libraryProvider.overrideWith((ref) async => library),
          healthSourceProvider.overrideWithValue(health),
          stepSensorProvider.overrideWithValue(sensor),
          motionSourceProvider.overrideWithValue(FakeMotion()),
        ],
        child: ReparcApp(router: buildRouter(initialLocation: at)),
      ),
    );
    await tester.pumpAndSettle();
  }

  // Drift closes its queries on a zero-length timer; let it run.
  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('Home shows today\'s steps and distance from the health store', (tester) async {
    await pumpApp(tester, '/home');
    expect(find.textContaining('4,321', findRichText: true), findsOneWidget);
    expect(find.textContaining('today · 3.25 km', findRichText: true), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('Live steps asks for the sensor permission and counts new steps', (tester) async {
    await pumpApp(tester, '/me/health');
    await tester.tap(find.text('Live steps'));
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(find.widgetWithText(SwitchListTile, 'Live steps')).value, isTrue);
    expect(find.text('Steps: 4321 '), findsOneWidget);
    sensor.controller
      ..add(900)
      ..add(912);
    await tester.pumpAndSettle();
    expect(find.text('Steps: 4333 '), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('Allow all asks for every type that is off in one sheet', (tester) async {
    health.refuse = {HealthFeature.weight};
    await pumpApp(tester, '/me/health');
    await tester.tap(find.text('Allow all'));
    await tester.pumpAndSettle();
    // Steps and distance were already on; the others go in one request.
    expect(health.requested, [
      HealthFeature.activeEnergy,
      HealthFeature.weight,
      HealthFeature.sleep,
      HealthFeature.restingHeart,
      HealthFeature.heartVariability,
      HealthFeature.heartRate,
      HealthFeature.writeWorkouts,
      HealthFeature.writeMeals,
    ]);
    expect(find.textContaining('Connected 7 of 8 types'), findsOneWidget);
    bool on(String label) => tester.widget<SwitchListTile>(find.widgetWithText(SwitchListTile, label)).value;
    expect(on('Active energy'), isTrue);
    expect(on('Body weight'), isFalse, reason: 'left unticked in the system sheet');
    expect(on('Workouts'), isTrue);
    // Let the write-back that Allow all started finish before the database closes.
    await tester.pump(const Duration(seconds: 4));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await unmount(tester);
  });

  testWidgets('Live steps stays off when the permission is refused', (tester) async {
    sensor.allow = false;
    await pumpApp(tester, '/me/health');
    await tester.tap(find.text('Live steps'));
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(find.widgetWithText(SwitchListTile, 'Live steps')).value, isFalse);
    expect(find.textContaining('Physical activity permission'), findsOneWidget);
    expect(sensor.listens, 0);
    await unmount(tester);
  });

  testWidgets('a tap on Home steps opens the steps trend, not the permission page', (tester) async {
    await pumpApp(tester, '/home');
    await tester.tap(find.textContaining('4,321', findRichText: true));
    await tester.pumpAndSettle();
    expect(find.text('Steps'), findsWidgets);
    expect(find.text('Allow all'), findsNothing, reason: 'Not Me → Health apps');
    expect(find.text('Day by day'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('6,161 steps')), findsWidgets, reason: 'The average of the 2 days with data');
    expect(find.textContaining('2 of 30 days'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('a trend whose health type is off connects it on the same page', (tester) async {
    await pumpApp(tester, '/trend/activeEnergy');
    expect(find.text('Connect Test Health'), findsOneWidget);
    health.energy = {'2026-03-02': 420};
    await tester.tap(find.text('Connect Test Health'));
    await tester.pumpAndSettle();
    expect(health.requested, [HealthFeature.activeEnergy]);
    expect(find.text('420 kcal'), findsWidgets);
    await tester.pump(const Duration(seconds: 4));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await unmount(tester);
  });

  testWidgets('Analytics shows steps a day and distance, with gaps for missing days', (tester) async {
    await pumpApp(tester, '/analytics');
    await tester.ensureVisible(find.text('Body'));
    await tester.tap(find.text('Body'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel(RegExp('6,161 a day')), findsWidgets, reason: '(8000 + 4321) / 2 days with data');
    expect(find.textContaining('2 of 90 days with data'), findsOneWidget);
    expect(find.text('9.25 km'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('one tap connects sleep where it is missing, with one system sheet', (tester) async {
    await pumpApp(tester, '/analytics');
    await tester.ensureVisible(find.text('Sleep'));
    await tester.tap(find.text('Sleep'));
    await tester.pumpAndSettle();
    health.sleepSpans = [
      for (var i = 0; i < 4; i++)
        SleepSpan(DateTime(2026, 2, 26 + i, 23), DateTime(2026, 2, 27 + i, 7), SleepStage.asleep, 'Watch'),
    ];
    await tester.tap(find.text('Connect Test Health'));
    await tester.pumpAndSettle();
    expect(health.requested, [HealthFeature.sleep], reason: 'Only what this view needs');
    expect(find.text('4 of 4 nights reached 7 hours'), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
    await unmount(tester);
  });

  testWidgets('a health store that fails says so, and never shows zero', (tester) async {
    await tester.runAsync(() => SettingsRepository(db).setHealth('sleep', true));
    health.broken = true;
    await pumpApp(tester, '/analytics');
    expect(find.textContaining('did not answer'), findsOneWidget);
    await unmount(tester);
  });
}
