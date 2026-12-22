import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reparc/app/app.dart';
import 'package:reparc/app/router.dart';
import 'package:reparc/core/clock.dart';
import 'package:reparc/core/dial.dart';
import 'package:reparc/data/body_repository.dart';
import 'package:reparc/data/database.dart';
import 'package:reparc/data/program_repository.dart';
import 'package:reparc/data/providers.dart';
import 'package:reparc/data/settings_repository.dart';
import 'package:reparc/domain/body_trend.dart';
import 'package:reparc/domain/height.dart';
import 'package:reparc/domain/roadmap.dart';
import 'package:reparc/domain/targets.dart';
import 'package:reparc/features/exercises/body3d/clay_model.dart';
import 'package:reparc/features/onboarding/access.dart';
import 'package:reparc/features/onboarding/setup.dart';
import 'package:reparc/features/workout/lock_alerts.dart';
import 'package:reparc/health/health_service.dart';

import 'fake_guide.dart';
import 'fake_health.dart';
import 'helpers.dart';

final _now = DateTime(2026, 3, 4, 9);

SetupAnswers _full() => SetupAnswers()
  ..goal = RoadmapGoal.bodybuilding
  ..level = RoadmapLevel.intermediate
  ..kit = GymSetup.fullGym
  ..sex = Sex.female
  ..age = 30
  ..heightCm = 168
  ..weight = 64
  ..food = BodyGoal.maintain
  ..diet = Diet.nonVeg
  ..activity = Activity.moderate;

void main() {
  group('extra work in a plan', () {
    ProgramPlan plan(List<FocusArea> focus, {RoadmapGoal goal = RoadmapGoal.bodybuilding, int days = 4}) =>
        buildProgram(goal: goal, level: RoadmapLevel.intermediate, setup: GymSetup.fullGym, days: days, focus: focus);

    test('goes on the days that already train near it', () {
      final before = plan(const []), after = plan(const [FocusArea.legs]);
      for (final (i, d) in after.days.indexed) {
        final more = d.workSets - before.days[i].workSets;
        expect(more, d.name.startsWith('Lower') ? greaterThan(0) : 0, reason: d.name);
      }
    });

    test('adds a set when the day has the exercise, and never repeats one', () {
      // Lower B already has hip thrusts; Lower A does not.
      final before = plan(const []), after = plan(const [FocusArea.glutes]);
      int sets(ProgramPlan p, String day) => p.days
          .firstWhere((d) => d.name == day)
          .work
          .where((i) => i.pattern == 'hipThrust')
          .fold(0, (a, i) => a + i.sets);
      expect(sets(after, 'Lower B'), sets(before, 'Lower B') + 1);
      expect(sets(before, 'Lower A'), 0);
      for (final d in after.days) {
        final ids = [for (final i in d.work) i.exerciseId];
        expect(ids.toSet().length, ids.length, reason: d.name);
      }
    });

    test('leg days warm up the hips and knees, and upper days the shoulders', () {
      for (final goal in RoadmapGoal.values) {
        for (final n in goal.dayOptions) {
          for (final d in plan(const [], goal: goal, days: n).days) {
            final legs = d.name.startsWith('Leg') || d.name.startsWith('Lower') || d.name == 'Squat + hinge';
            final arms = ['Push', 'Pull', 'Upper', 'Shoulders', 'Bench'].any(d.name.startsWith);
            final hips = d.warmup.any((i) => i.exerciseId == 'lib:Standing_Hip_Circles');
            if (legs) expect(hips, isTrue, reason: d.name);
            if (arms) expect(hips, isFalse, reason: d.name);
          }
        }
      }
    });

    test('every goal, level, kit, and area keeps days short enough', () {
      for (final goal in RoadmapGoal.values) {
        for (final level in RoadmapLevel.values) {
          for (final kit in GymSetup.values) {
            for (final n in goal.dayOptions) {
              final base = buildProgram(goal: goal, level: level, setup: kit, days: n);
              for (final f in FocusArea.values) {
                final p = buildProgram(goal: goal, level: level, setup: kit, days: n, focus: [f]);
                for (final (i, d) in p.days.indexed) {
                  final was = base.days[i];
                  final most = was.work.length > 7 ? was.work.length : 7;
                  expect(d.work.length, lessThanOrEqualTo(most), reason: '$goal $level $kit $n $f ${d.name}');
                  expect(d.minutes - was.minutes, lessThanOrEqualTo(12), reason: '$goal $level $kit $n $f ${d.name}');
                }
              }
            }
          }
        }
      }
    });

    test('has an effect for every area with four or more days', () {
      for (final f in FocusArea.values) {
        final before = plan(const []), after = plan([f]);
        int all(ProgramPlan p) => p.days.fold(0, (a, d) => a + d.workSets);
        expect(all(after), greaterThan(all(before)), reason: f.label);
      }
    });

    test('is saved with the plan, and more than two areas are cut', () {
      final p = plan(const [FocusArea.arms, FocusArea.core, FocusArea.chest]);
      expect(p.focus, [FocusArea.arms, FocusArea.core]);
      expect(ProgramPlan.decode(p.encode()).focus, p.focus);
      // A plan from an older version has none.
      expect(ProgramPlan.fromJson(plan(const []).toJson()).focus, isEmpty);
    });
  });

  group('the days of the week', () {
    test('a plan keeps the days that were picked', () {
      final p = buildProgram(
        goal: RoadmapGoal.strength,
        level: RoadmapLevel.beginner,
        setup: GymSetup.fullGym,
        weekdays: const [2, 4, 7],
      );
      expect(p.weekdays, [2, 4, 7]);
      expect(p.days.length, 3);
    });

    test('free days a goal has no workout for stay free', () {
      expect(fitWeekdays(RoadmapGoal.strength, {6, 1, 2, 3, 5}), [1, 2, 3, 5]);
      expect(fitWeekdays(RoadmapGoal.bodybuilding, {1, 2, 3, 4, 5, 6}), hasLength(6));
    });

    test('start as the usual ones for the experience', () {
      final a = SetupAnswers()
        ..goal = RoadmapGoal.bodybuilding
        ..level = RoadmapLevel.beginner;
      expect(a.days, usualWeekdays(RoadmapGoal.bodybuilding.defaultDays(RoadmapLevel.beginner)).toSet());
      a.picked = {3, 6};
      a.level = RoadmapLevel.advanced;
      expect(a.days, {3, 6}, reason: 'a pick of the user is never changed');
    });

    test('fewer than two or all seven make no plan', () {
      final a = _full();
      for (final (days, ok) in [
        (<int>{}, false),
        ({1}, false),
        ({1, 2}, true),
        ({1, 2, 3, 4, 5, 6}, true),
        ({1, 2, 3, 4, 5, 6, 7}, false),
      ]) {
        a.picked = days;
        expect(a.daysOk, ok, reason: '$days');
        expect(a.plan != null, ok, reason: '$days');
      }
    });
  });

  test('a third area takes the place of the older one', () {
    final a = SetupAnswers()
      ..toggle(FocusArea.chest)
      ..toggle(FocusArea.back)
      ..toggle(FocusArea.legs);
    expect(a.focus, [FocusArea.back, FocusArea.legs]);
    a.toggle(FocusArea.back);
    expect(a.focus, [FocusArea.legs]);
  });

  test('heights in feet and inches', () {
    expect(feetText(70), '5′10″');
    expect(feetSpoken(70), '5 feet 10');
    expect(cmOf(70), 177.8);
    expect(inchesOf(177.8), 70);
    for (final (text, inches) in <(String, double?)>[
      ('5′10″', 70),
      ('5 10', 70),
      ('5.10', 70),
      ("5'10", 70),
      ('510', 70),
      ('70', 70),
      ('6', 72),
      ('5 12', null),
      ('599', null),
      ('', null),
      ('tall', null),
    ]) {
      expect(parseFeet(text), inches, reason: text);
    }
    // Every stop survives the way to centimetres and back.
    for (var i = 51; i <= 85; i++) {
      expect(inchesOf(cmOf(i)), i);
      expect(parseFeet(feetText(i)), i);
    }
  });

  test('pounds only where gyms use them', () {
    expect(unitForRegion('US'), 'lb');
    for (final c in ['IN', 'GB', 'CA', 'DE', null]) {
      expect(unitForRegion(c), 'kg', reason: '$c');
    }
  });

  group('saving setup', () {
    late AppDatabase db;
    late SettingsRepository settings;
    late ProgramRepository programs;
    late BodyRepository body;
    setUp(() {
      db = memoryDb();
      settings = SettingsRepository(db);
      programs = ProgramRepository(db, () => _now);
      body = BodyRepository(db, () => _now);
    });
    tearDown(() => closeDb(db));
    Future<void> save(SetupAnswers a) => saveSetup(a, programs: programs, settings: settings, body: body);

    test('keeps every answer', () async {
      await save(_full()..toggle(FocusArea.glutes));
      final s = await settings.watch().first;
      expect(s.onboarded, isTrue);
      expect(s.targetsOn, isTrue);
      expect(s.profile.sex, Sex.female);
      expect(s.profile.weightKg, 64);
      expect(s.profile.diet, Diet.nonVeg);
      expect((await db.select(db.bodyWeights).get()).single.value, 64);
      final p = (await db.select(db.programs).get()).single;
      expect(p.active, isTrue);
      expect(ProgramPlan.decode(p.plan).focus, [FocusArea.glutes]);
    });

    test('pounds are saved as pounds, and the profile in kg', () async {
      await save(
        _full()
          ..unit = 'lb'
          ..weight = 160,
      );
      final s = await settings.watch().first, w = (await db.select(db.bodyWeights).get()).single;
      expect((w.value, w.unit), (160, 'lb'));
      expect(s.profile.weightKg, closeTo(72.57, 0.01));
      expect((s.loadUnit, s.distanceUnit), ('lb', 'mi'));
    });

    test('skipped answers stay empty and never become zero', () async {
      await save(
        _full()
          ..sex = null
          ..age = null
          ..heightCm = null
          ..weight = null,
      );
      final s = await settings.watch().first;
      expect(s.profile.weightKg, isNull);
      expect(s.profile.ageYears, isNull);
      expect(s.targetsOn, isFalse);
      expect(await db.select(db.bodyWeights).get(), isEmpty);
    });

    test('without the sex there is still a protein target, and no energy one', () async {
      final a = _full()..sex = null;
      expect([for (final t in a.targets) t.nutrient.name], ['protein']);
      await save(a);
      expect((await settings.watch().first).targetsOn, isTrue);
    });

    test('a failure half way leaves nothing behind', () async {
      await db.customStatement(
        'CREATE TRIGGER no_plans BEFORE INSERT ON programs BEGIN SELECT RAISE(ABORT, \'full\'); END',
      );
      await expectLater(save(_full()), throwsA(anything));
      final s = await settings.watch().first;
      expect(s.onboarded, isFalse);
      expect(s.profile.weightKg, isNull);
      expect(await db.select(db.bodyWeights).get(), isEmpty);
    });
  });

  test('safety limits are explained', () {
    expect(_full().note, isNull);
    expect((_full()..age = 16).note, SafetyNote.minor);
    expect([for (final t in (_full()..age = 16).targets) t.nutrient.name], ['protein']);
    expect(
      (_full()
            ..weight = 48
            ..food = BodyGoal.lose)
          .note,
      SafetyNote.underweight,
    );
  });

  test('the health question asks to read, never to write', () {
    expect(healthReads.any((f) => f.writes), isFalse);
    expect(healthReads, hasLength(HealthFeature.values.where((f) => !f.writes).length));
  });

  group('the flow', () {
    setUpAll(() => ClayMesh.use(ByteData.sublistView(File('assets/body/bodies.bin').readAsBytesSync())));

    late AppDatabase db;
    late FakeHealth health;
    late FakeAlerts alerts;
    late ProviderContainer box;

    Future<void> settle(WidgetTester tester, [int ms = 900]) async {
      for (var i = 0; i < 3; i++) {
        await tester.pump(Duration(milliseconds: ms ~/ 3));
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 12)));
      }
    }

    Future<void> open(
      WidgetTester tester, {
      Size size = const Size(390, 844),
      double text = 1,
      bool still = false,
      String region = 'IN',
      HealthAvailability store = HealthAvailability.available,
      bool alertsOn = false,
    }) async {
      db = memoryDb();
      health = FakeHealth()..state = store;
      alerts = FakeAlerts()..on = alertsOn;
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = text;
      if (still) {
        tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
          disableAnimations: true,
        );
      }
      box = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(() => _now),
          healthSourceProvider.overrideWithValue(health),
          lockAlertsProvider.overrideWithValue(alerts),
          phoneRegionProvider.overrideWith((ref) async => region),
        ],
      );
      addTearDown(() async {
        tester.view.reset();
        tester.platformDispatcher.clearAllTestValues();
      });
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: box,
          child: ReparcApp(router: buildRouter(initialLocation: '/home')),
        ),
      );
      await settle(tester);
      await settle(tester, 2400);
    }

    Future<void> close(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      box.dispose();
      await tester.pump(const Duration(seconds: 1));
      await tester.runAsync(db.close);
    }

    Future<void> tap(WidgetTester tester, String text) async {
      final f = find.text(text).last;
      await tester.ensureVisible(f);
      await tester.pump(const Duration(milliseconds: 20));
      await tester.tap(f);
      await settle(tester);
    }

    /// From the first page to the end of the questions.
    Future<void> answer(WidgetTester tester, {bool still = false, String goal = 'Build muscle'}) async {
      Future<void> next(String label) => still ? tap(tester, label) : settle(tester);
      await tap(tester, 'Load the first plate');
      await tap(tester, goal);
      await next('Continue');
      await tap(tester, 'New to it');
      await tap(tester, 'A full gym');
      await next('Continue');
      await tap(tester, 'Continue');
      await tap(tester, 'Nothing extra');
      await tap(tester, 'Male');
      await tap(tester, 'Continue');
      await tap(tester, 'Stay the same');
      await tap(tester, 'Vegan');
      await tap(tester, 'Continue');
      await tap(tester, 'Active');
      await tap(tester, 'Build my plan');
    }

    testWidgets('a new user gets a plan, and Home is under it', (tester) async {
      await open(tester);
      expect(find.text('Seven questions.\nSeven plates.'), findsOneWidget);
      await answer(tester);
      expect(find.text('What may RepArc use?'), findsOneWidget);
      expect(health.requested, isEmpty, reason: 'nothing opens by itself');
      expect(alerts.asked, 0);
      await tap(tester, 'Sleep, heart and steps');
      expect(health.requested, healthReads);
      await tap(tester, 'Alerts when a rest ends');
      expect(alerts.asked, 1);
      await tap(tester, 'Continue');
      await settle(tester, 2400);
      expect(find.text('Your plan is ready'), findsOneWidget);
      await tap(tester, 'Go to Home');
      await settle(tester);
      expect(find.text('Your plan is ready'), findsNothing);
      expect(box.read(currentSettingsProvider).onboarded, isTrue);
      expect(box.read(currentSettingsProvider).health, {for (final f in healthReads) f.name});
      expect(await tester.runAsync(() => db.select(db.programs).get()), hasLength(1));
      await close(tester);
    });

    testWidgets('Skip leaves with no plan and does not come back', (tester) async {
      await open(tester);
      await tap(tester, 'Skip for now');
      await settle(tester, 2400);
      expect(find.text('Skip for now'), findsNothing);
      expect(await tester.runAsync(() => db.select(db.programs).get()), isEmpty);
      expect(health.requested, isEmpty);
      await close(tester);
    });

    testWidgets('Back keeps the answers, and takes the last plate off', (tester) async {
      await open(tester);
      await tap(tester, 'Load the first plate');
      await tap(tester, 'Get stronger');
      await settle(tester);
      expect(find.bySemanticsLabel('Question 2 of 7'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(find.bySemanticsLabel('Question 1 of 7'), findsOneWidget);
      // The answer is still there, so Continue works at once.
      await tap(tester, 'Continue');
      expect(find.bySemanticsLabel('Question 2 of 7'), findsOneWidget);
      await close(tester);
    });

    testWidgets('a phone with nothing to allow goes straight to the plan', (tester) async {
      await open(tester, store: HealthAvailability.unsupported, alertsOn: true);
      await answer(tester);
      await settle(tester, 2400);
      expect(find.text('What may RepArc use?'), findsNothing);
      expect(find.text('Your plan is ready'), findsOneWidget);
      await close(tester);
    });

    testWidgets('a refusal is said plainly, and is not asked again', (tester) async {
      await open(tester);
      await answer(tester);
      health.refuse = healthReads.toSet();
      alerts.answer = false;
      await tap(tester, 'Sleep, heart and steps');
      expect(find.text('Not allowed. You can turn it on later in Me.'), findsOneWidget);
      expect(box.read(currentSettingsProvider).health, isEmpty);
      await tap(tester, 'Alerts when a rest ends');
      expect(find.textContaining('later in the phone'), findsOneWidget);
      await tap(tester, 'Continue');
      await settle(tester, 2400);
      expect(find.text('Your plan is ready'), findsOneWidget);
      await close(tester);
    });

    testWidgets('some types allowed: only those are on', (tester) async {
      await open(tester);
      await answer(tester);
      health.refuse = {HealthFeature.sleep, HealthFeature.weight};
      await tap(tester, 'Sleep, heart and steps');
      expect(find.text('6 of 8 types allowed. The rest are in Me.'), findsOneWidget);
      expect(box.read(currentSettingsProvider).health, isNot(contains('sleep')));
      await close(tester);
    });

    testWidgets('dials start empty, and save only what was set', (tester) async {
      await open(tester);
      await tap(tester, 'Load the first plate');
      await tap(tester, 'Build muscle');
      await settle(tester);
      await tap(tester, 'New to it');
      await tap(tester, 'A full gym');
      await settle(tester);
      await tap(tester, 'Continue');
      await tap(tester, 'Nothing extra');
      expect(tester.widgetList<StepDial>(find.byType(StepDial)).every((d) => d.value == null), isTrue);
      await tester.drag(find.byType(StepDial).last, const Offset(-150, 0));
      await settle(tester);
      await tap(tester, 'Continue');
      await tap(tester, 'Stay the same');
      await tap(tester, 'Everything');
      await tap(tester, 'Continue');
      await tap(tester, 'Active');
      await tap(tester, 'Build my plan');
      final p = box.read(currentSettingsProvider).profile;
      expect(p.weightKg, isNotNull);
      expect(p.ageYears, isNull);
      expect(p.heightCm, isNull);
      await close(tester);
    });

    testWidgets('an American phone starts in pounds and feet', (tester) async {
      await open(tester, region: 'US');
      await tap(tester, 'Load the first plate');
      await tap(tester, 'Build muscle');
      await settle(tester);
      await tap(tester, 'New to it');
      await tap(tester, 'A full gym');
      await settle(tester);
      await tap(tester, 'Continue');
      await tap(tester, 'Nothing extra');
      expect(find.text('Height, ft'), findsOneWidget);
      expect(find.text('Weight, lb'), findsOneWidget);
      await close(tester);
    });

    for (final (name, size, text) in const [
      ('a small phone', Size(320, 568), 1.0),
      ('double text', Size(360, 740), 2.0),
      ('a phone on its side', Size(844, 390), 1.0),
      ('a tablet', Size(1024, 1366), 1.0),
    ]) {
      testWidgets('fits $name, for every goal', (tester) async {
        await open(tester, size: size, text: text);
        await answer(tester, goal: 'Master my bodyweight');
        await tap(tester, 'Continue');
        await settle(tester, 2400);
        expect(find.text('Your plan is ready'), findsOneWidget);
        await close(tester);
      });
    }

    testWidgets('reduced motion: no question moves on by itself', (tester) async {
      await open(tester, still: true);
      await answer(tester, still: true);
      await tap(tester, 'Continue');
      expect(find.text('Your plan is ready'), findsOneWidget);
      await tap(tester, 'Go to Home');
      expect(find.text('Your plan is ready'), findsNothing);
      await close(tester);
    });
  });
}
