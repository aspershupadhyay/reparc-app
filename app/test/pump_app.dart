import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:reparc/ai/ai_controller.dart';
import 'package:reparc/app/app.dart';
import 'package:reparc/app/router.dart';
import 'package:reparc/core/chalk.dart';
import 'package:reparc/core/clock.dart';
import 'package:reparc/data/database.dart';
import 'package:reparc/data/program_repository.dart';
import 'package:reparc/data/providers.dart';
import 'package:reparc/data/settings_repository.dart';
import 'package:reparc/data/workout_repository.dart';
import 'package:reparc/features/exercises/library/library.dart';
import 'package:reparc/features/workout/lock_alerts.dart';
import 'package:reparc/features/workout/voice.dart';
import 'package:reparc/health/health_service.dart';
import 'package:reparc/health/live_steps.dart';
import 'package:reparc/updates/update_controller.dart';

import 'demo_data.dart';
import 'fake_guide.dart';
import 'fake_health.dart';
import 'helpers.dart';

/// The whole app on a screen so tall that every row is on it, over a
/// database in memory with a made-up person's records.
class TestApp {
  TestApp({this.weeks = 1});

  /// Weeks of demo records.
  final int weeks;

  /// Wednesday evening, before the day's workout ends.
  final now = DateTime(2026, 3, 4, 18, 20);
  late AppDatabase db;
  late Demo demo;
  static final library = ExerciseLibrary.parse(File('assets/exercises/library.json').readAsStringSync());

  DateTime clock() => now;
  WorkoutRepository get workouts => WorkoutRepository(db, clock);
  ProgramRepository get plans => ProgramRepository(db, clock);
  SettingsRepository get settings => SettingsRepository(db);

  /// Call it once in `main`.
  void install() {
    setUpAll(() async {
      // A tap that lands on something else is a button nobody can press.
      WidgetController.hitTestWarningShouldBeFatal = true;
      final font = File('assets/fonts/Inter-Variable.ttf').readAsBytesSync();
      await (FontLoader('Inter')..addFont(Future.value(ByteData.sublistView(font)))).load();
    });
    setUp(() {
      db = memoryDb();
      demo = Demo(db, now, weeks: weeks);
    });
    // A test that failed leaves its page open, which would hold the close.
    tearDown(() => db.close().timeout(const Duration(seconds: 1), onTimeout: () {}));
  }

  /// Opens [at]. [still] turns the phone's reduced motion setting on, for
  /// pages where something always moves.
  Future<void> pump(
    WidgetTester tester,
    String Function() at, {
    Size size = const Size(390, 4200),
    double text = 1,
    bool filled = true,
    bool still = false,
    Future<void> Function()? before,
  }) async {
    tester.view.physicalSize = size * 2;
    tester.view.devicePixelRatio = 2;
    tester.platformDispatcher.textScaleFactorTestValue = text;
    if (still) {
      tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
        disableAnimations: true,
      );
    }
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.runAsync(() async {
      if (filled) await demo.fill();
      await settings.setOnboarded();
      await settings.setIntroSeen();
      await before?.call();
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(clock),
          libraryProvider.overrideWith((ref) async => library),
          healthSourceProvider.overrideWithValue(demo.health),
          secretStoreProvider.overrideWithValue(MemorySecrets()),
          stepSensorProvider.overrideWithValue(FakeStepSensor()),
          motionSourceProvider.overrideWithValue(FakeMotion()),
          voicePlayerProvider.overrideWithValue(FakeVoice()),
          lockAlertsProvider.overrideWithValue(FakeAlerts()),
          packageInfoProvider.overrideWith(
            (ref) async => PackageInfo(appName: 'RepArc', packageName: 'test', version: '0.6.0', buildNumber: '1'),
          ),
          installedVersionProvider.overrideWith((ref) async => '0.6.0'),
          fetchJsonProvider.overrideWithValue((url) async => throw StateError('no network')),
        ],
        child: ReparcApp(router: buildRouter(initialLocation: at())),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Drift closes its queries on a zero-length timer; let it run.
  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 6));
  }

  Future<T> read<T>(WidgetTester tester, Future<T> Function() f) async => (await tester.runAsync(f)) as T;

  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  /// Opens the page's menu and picks from it.
  Future<void> menu(WidgetTester tester, String tooltip, String item) async {
    await tap(tester, find.byTooltip(tooltip));
    await tap(tester, find.widgetWithText(PopupMenuItem<String>, item));
  }

  /// Types into the open dialog and confirms.
  Future<void> answer(WidgetTester tester, String text, {String confirm = 'Save'}) async {
    await tester.enterText(find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField)), text);
    await tap(tester, find.descendant(of: find.byType(AlertDialog), matching: find.text(confirm)));
  }

  Finder row(String title) => find.widgetWithText(LineRow, title);
  Finder inRow(String title, String text) => find.descendant(of: row(title), matching: find.text(text));

  /// The titles of the rows on screen, from the top.
  List<String> titles(WidgetTester tester) => [
    for (final r in tester.widgetList<LineRow>(find.byType(LineRow))) r.title,
  ];
}
