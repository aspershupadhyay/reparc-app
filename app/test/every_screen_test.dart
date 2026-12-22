import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reparc/ai/ai_controller.dart';
import 'package:reparc/app/app.dart';
import 'package:reparc/app/router.dart';
import 'package:reparc/core/clock.dart';
import 'package:reparc/data/providers.dart';
import 'package:reparc/data/settings_repository.dart';
import 'package:reparc/data/workout_repository.dart';
import 'package:reparc/domain/findings.dart';
import 'package:reparc/features/analytics/analytics_screen.dart';
import 'package:reparc/features/analytics/metric_screen.dart';
import 'package:reparc/features/exercises/library/library.dart';
import 'package:reparc/health/health_service.dart';
import 'package:reparc/health/live_steps.dart';
import 'package:reparc/updates/update_controller.dart';

import 'demo_data.dart';
import 'fake_health.dart';
import 'helpers.dart';

/// Opens every screen as a person with 12 weeks of records, as a new user,
/// with a health store that fails, and on a small phone with large text.
/// A screen passes when it draws without an exception or an overflow.
void main() {
  final library = ExerciseLibrary.parse(File('assets/exercises/library.json').readAsStringSync());
  setUpAll(() async {
    // Real letters are narrower than the test font's squares, so an overflow
    // here is an overflow on a phone.
    final font = File('assets/fonts/Inter-Variable.ttf').readAsBytesSync();
    await (FontLoader('Inter')..addFont(Future.value(ByteData.sublistView(font)))).load();
  });
  const now = (2026, 3, 4, 18, 20);
  DateTime clock() => DateTime(now.$1, now.$2, now.$3, now.$4, now.$5);

  // {plan}, {session}, {run}, and {live} are filled in from the demo person.
  final routes = {
    'Home': '/home',
    'Workout': '/workout',
    'Meal': '/meal',
    'Nutrients': '/meal/nutrients',
    for (final v in InsightView.values) 'Analytics ${v.label}': '/analytics?${v.name}',
    'Me': '/me',
    'Every method': '/how',
    'A method': '/how/hrv',
    'An unknown method': '/how/nothing',
    for (final m in TrendMetric.values) 'Trend ${m.name}': '/trend/${m.name}',
    'Workout records': '/analytics/sources/workouts?from=2026-01-01&to=2026-03-04',
    'Food records': '/analytics/sources/meals?from=2026-02-20&to=2026-03-04',
    'Library': '/workout/library',
    'Plate calculator': '/workout/calculator',
    'Body map': '/workout/body',
    'Body area': '/workout/area/back',
    'Muscle': '/workout/muscle/lats',
    'Browse': '/workout/browse',
    'Guide': '/workout/guide/bench-press',
    'New plan': '/workout/plan/new?goal=aesthetic',
    for (final p in ['ai', 'ai/setup', 'ai/file', 'health', 'backup', 'body', 'updates', 'data', 'privacy', 'training'])
      'Me $p': '/me/$p',
    'A plan that is gone': '/workout/plan/none',
    'A workout that is gone': '/workout/session/none',
    'A run that is gone': '/workout/activity/none',
    'An exercise that is gone': '/workout/exercise/none',
  };
  final withRecords = {
    ...routes,
    'Plan': '/workout/plan/{plan}',
    'Plan day': '/workout/plan/{plan}/day/0',
    'Finished workout': '/workout/session/{session}',
    'Finished run': '/workout/activity/{run}',
    'Exercise with history': '/workout/exercise/ex-deadlift',
    'Live workout': '/live/{live}',
  };

  Future<void> open(WidgetTester tester, String at, {bool filled = true, bool broken = false}) async {
    final db = memoryDb();
    final demo = Demo(db, clock(), weeks: 8);
    await tester.runAsync(() async {
      if (filled) {
        await demo.fill();
        if (at.contains('{live}')) {
          final id = await WorkoutRepository(db, clock).startProgramDay(programId: demo.programId, dayIndex: 0);
          at = at.replaceAll('{live}', id);
        }
        at = at
            .replaceAll('{plan}', demo.programId)
            .replaceAll('{session}', demo.sessionIds.last)
            .replaceAll('{run}', demo.activityIds.last);
        return;
      }
      final s = SettingsRepository(db);
      await s.setOnboarded();
      await s.setIntroSeen();
    });
    demo.health.broken = broken;
    final box = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(clock),
        libraryProvider.overrideWith((ref) async => library),
        healthSourceProvider.overrideWithValue(demo.health),
        secretStoreProvider.overrideWithValue(MemorySecrets()),
        stepSensorProvider.overrideWithValue(FakeStepSensor()),
        motionSourceProvider.overrideWithValue(FakeMotion()),
        installedVersionProvider.overrideWith((ref) async => '0.6.0'),
        fetchJsonProvider.overrideWithValue((url) async => throw StateError('no network')),
      ],
    );
    final [path, ...rest] = at.split('?');
    if (path == '/analytics') {
      box.read(analyticsViewProvider.notifier).show(InsightView.values.byName(rest.single));
    }
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: box,
        child: ReparcApp(router: buildRouter(initialLocation: path == '/analytics' ? path : at)),
      ),
    );
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 400));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
    }
    final error = tester.takeException();
    // Leave nothing running, also after a failure.
    await tester.pumpWidget(const SizedBox());
    box.dispose();
    await tester.pump(const Duration(seconds: 1));
    await tester.runAsync(db.close);
    expect(error, isNull, reason: at);
    expect(tester.takeException(), isNull, reason: '$at, while it closed');
  }

  void size(WidgetTester tester, Size s, {double text = 1}) {
    tester.view.physicalSize = s * 2;
    tester.view.devicePixelRatio = 2;
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
  }

  for (final MapEntry(key: name, value: at) in withRecords.entries) {
    testWidgets('$name draws with records, and on a small phone with large text', (tester) async {
      size(tester, const Size(390, 844));
      await open(tester, at);
      size(tester, const Size(320, 568), text: 2);
      await open(tester, at);
    });
  }
  for (final MapEntry(key: name, value: at) in routes.entries) {
    testWidgets('$name draws for a new user, and when the health store fails', (tester) async {
      size(tester, const Size(360, 740));
      await open(tester, at, filled: false);
      await open(tester, at, broken: true);
    });
  }
}
