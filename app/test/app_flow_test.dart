import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reparc/app/app.dart';
import 'package:reparc/app/router.dart';
import 'package:reparc/core/chalk.dart';
import 'package:reparc/core/clock.dart';
import 'package:reparc/core/dial.dart';
import 'package:reparc/core/format.dart';
import 'package:reparc/data/database.dart';
import 'package:reparc/data/models.dart';
import 'package:reparc/data/program_repository.dart';
import 'package:reparc/data/providers.dart';
import 'package:reparc/data/settings_repository.dart';
import 'package:reparc/domain/roadmap.dart';
import 'package:reparc/features/exercises/body3d/clay_model.dart';
import 'package:reparc/features/exercises/library/library.dart';
import 'package:reparc/features/me/ai_connections_screen.dart';
import 'package:reparc/features/me/me_screen.dart';
import 'package:reparc/features/workout/live_stage.dart';
import 'package:reparc/features/workout/lock_alerts.dart';
import 'package:reparc/features/workout/voice.dart';
import 'package:reparc/domain/meal_plan.dart';
import 'package:reparc/health/health_service.dart';

import 'fake_guide.dart';
import 'fake_health.dart';
import 'helpers.dart';

/// The app as a whole: from tab to tab, and from a tap to the record. The
/// screens have their own tests.
void main() {
  late AppDatabase db;
  late FakeClock clock;
  // Asset loading is real I/O, which never settles under fake async.
  final library = ExerciseLibrary.parse(File('assets/exercises/library.json').readAsStringSync());
  final foods = FoodLibrary.parse(File('assets/foods/foods.json').readAsStringSync());
  setUpAll(() => ClayMesh.use(ByteData.sublistView(File('assets/body/bodies.bin').readAsBytesSync())));

  setUp(() {
    db = memoryDb();
    // A Monday evening.
    clock = FakeClock(DateTime(2026, 3, 2, 18));
  });
  // Close outside the fake-async test zone.
  tearDown(() => closeDb(db));

  Future<void> pumpApp(WidgetTester tester, {String at = '/home', ProgramPlan? plan}) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    // Reduced motion keeps the photo loops still, so the test can settle.
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.runAsync(() async {
      final s = SettingsRepository(db);
      await s.setOnboarded();
      await s.setIntroSeen();
      if (plan != null) await ProgramRepository(db, clock.call).adopt(plan);
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(clock.call),
          libraryProvider.overrideWith((ref) async => library),
          foodLibraryProvider.overrideWith((ref) async => foods),
          healthSourceProvider.overrideWithValue(FakeHealth()),
          voicePlayerProvider.overrideWithValue(FakeVoice()),
          lockAlertsProvider.overrideWithValue(FakeAlerts()),
        ],
        child: ReparcApp(router: buildRouter(initialLocation: at)),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tab(WidgetTester tester, String name, int n) async {
    await tester.tap(find.bySemanticsLabel('$name, tab $n of 5'));
    await tester.pumpAndSettle();
  }

  testWidgets('five labelled tabs in the accepted order, each honest on day one', (tester) async {
    await pumpApp(tester);
    for (final (i, l) in ['Home', 'Workout', 'Meal', 'Analytics', 'Me'].indexed) {
      expect(find.bySemanticsLabel('$l, tab ${i + 1} of 5'), findsOneWidget);
    }
    expect(find.text('No plan yet'), findsOneWidget);
    expect(find.text('Nothing logged yet'), findsOneWidget);
    await tab(tester, 'Workout', 2);
    expect(find.text('No plan yet'), findsOneWidget);
    await tab(tester, 'Meal', 3);
    expect(find.text('Your plate is empty'), findsOneWidget);
    expect(find.text(missingText), findsNothing, reason: 'An empty day is not rows of dashes');
    await tab(tester, 'Analytics', 4);
    expect(find.text('Not enough to say yet'), findsOneWidget, reason: 'No verdict without data');
    await tester.tap(find.text('Training'));
    await tester.pumpAndSettle();
    expect(find.text('Nothing to show yet'), findsOneWidget, reason: 'No zeros before the first workout');
    expect(find.text('Sets a week, by muscle'), findsNothing);
    await tab(tester, 'Me', 5);
    expect(find.text('Not set'), findsWidgets, reason: 'Missing is not zero');
    await unmount(tester);
  });

  testWidgets('a plan day from Home, set by set, to the record, the week, and the analysis', (tester) async {
    final plan = ProgramPlan(
      goal: null,
      level: null,
      setup: GymSetup.fullGym,
      weekdays: const [1, 4],
      progression: '',
      deload: '',
      days: [
        for (final n in ['A', 'B'])
          PlanDay(
            name: 'Day $n',
            focus: '',
            items: const [
              PlanItem(
                kind: ItemKind.main,
                exerciseId: 'back-squat',
                name: 'Back squat',
                sets: 2,
                repsLow: 5,
                repsHigh: 8,
                restSec: 90,
              ),
            ],
          ),
      ],
    );
    await pumpApp(tester, plan: plan);
    expect(find.text('Day A'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('0 of 2')), findsWidgets, reason: 'The week bar is empty');
    await tab(tester, 'Workout', 2);
    // No weight is invented for a first time.
    expect(find.textContaining('empty bar'), findsOneWidget);

    Future<void> wait([int ms = 1200]) async {
      for (var t = 0; t < ms; t += 200) {
        clock.advance(const Duration(milliseconds: 200));
        await tester.pump(const Duration(milliseconds: 200));
      }
    }

    Future<void> dial(Finder f, String value) async {
      await tester.tap(f);
      await wait(400);
      await tester.enterText(find.byType(TextField), value);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await wait(600);
    }

    await tester.tap(find.text('Start workout'));
    await wait();
    expect(find.byType(LiveStage), findsWidgets);
    await dial(find.byType(StepDial).first, '60');
    await dial(find.byType(StepDial).last, '8');
    for (final n in [1, 2]) {
      await tester.tap(find.text('Start set $n').last);
      await wait(20000);
      await tester.tap(find.text('Set done').last);
      await wait();
    }
    await wait(3000);
    final session = (await db.select(db.workoutSessions).get()).single;
    expect(session.status, SessionStatus.finished, reason: 'The last set ends the workout');
    final sets = await db.select(db.setEntries).get();
    expect(sets.where((s) => s.completed && s.load == 60 && s.reps == 8), hasLength(2));
    await tester.tap(find.text('Back to Home'));
    await wait(2000);
    await tester.pumpAndSettle();

    await tab(tester, 'Home', 1);
    expect(find.bySemanticsLabel(RegExp('1 of 2')), findsWidgets, reason: 'One plate on the week bar');
    await tab(tester, 'Workout', 2);
    await tester.tap(find.text('History'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Day A'), findsWidgets);
    await tab(tester, 'Analytics', 4);
    await tester.tap(find.text('Training'));
    await tester.pumpAndSettle();
    expect(find.text('Sets a week, by muscle'), findsOneWidget);
    expect(find.textContaining('is up'), findsNothing, reason: 'One workout is not a trend');
    await unmount(tester);
  });

  testWidgets('log a meal; missing values stay missing', (tester) async {
    await pumpApp(tester, at: '/meal');
    // One button adds food, and an empty meal in the list does the same.
    expect(find.text('Add food'), findsOneWidget);
    await bring(tester, find.text('Breakfast'));
    await tester.tap(find.text('Breakfast'));
    await tester.pumpAndSettle();
    expect(find.text('Add to breakfast'), findsOneWidget);
    // Search comes first; the manual form opens on request.
    await tester.tap(find.byTooltip('Enter a food yourself'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Food name'), 'Oats');
    await tester.enterText(find.widgetWithText(TextField, 'Serving size'), '40');
    await tester.enterText(find.widgetWithText(TextField, 'Energy'), '150');
    await tester.enterText(find.widgetWithText(TextField, 'Amount'), '2');
    await tester.pumpAndSettle();
    expect(find.textContaining('For this amount: 300 kcal'), findsOneWidget);
    // A tap on plain text closes the number pad (iPhone's has no Done key).
    expect(FocusManager.instance.primaryFocus?.context?.findAncestorWidgetOfExactType<EditableText>(), isNotNull);
    await tester.ensureVisible(find.textContaining('For this amount: 300 kcal'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('For this amount: 300 kcal'));
    await tester.pumpAndSettle();
    expect(FocusManager.instance.primaryFocus?.context?.findAncestorWidgetOfExactType<EditableText>(), isNull);
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Save'));
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();

    final e = (await db.select(db.mealEntries).get()).single;
    expect(e.status, MealStatus.eaten);
    expect(e.energyKcal, 150);
    expect(e.amount, 2);
    expect(e.amountUnit, 'serving');
    expect(e.proteinG, isNull);
    expect(e.slotId, 'slot-breakfast');
    // The meal's line on the page, then the food in its sheet.
    expect(find.text('Oats'), findsOneWidget);
    expect(find.text('300'), findsWidgets);
    await bring(tester, find.text('Breakfast'));
    await tester.tap(find.text('Breakfast'));
    await tester.pumpAndSettle();
    expect(find.text('300 kcal'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('Me shows honest connection states', (tester) async {
    await pumpApp(tester, at: '/me');
    await tester.scrollUntilVisible(
      find.text('Back up and restore'),
      300,
      scrollable: _scrollableIn(find.byType(MeScreen)),
    );
    expect(
      find.descendant(of: find.widgetWithText(LineRow, 'Health'), matching: find.text('Off')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: find.widgetWithText(LineRow, 'AI connections'), matching: find.text('Off')),
      findsOneWidget,
    );
    await tester.ensureVisible(find.text('AI connections'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('AI connections'));
    await tester.pumpAndSettle();
    // Every data category starts off, and both ways in are off.
    final switches = tester.widgetList<SwitchRow>(find.byType(SwitchRow));
    expect(switches, hasLength(4));
    expect(switches.every((s) => !s.value), isTrue);
    await tester.scrollUntilVisible(
      find.text('Set up my gateway'),
      300,
      scrollable: _scrollableIn(find.byType(AiConnectionsScreen)),
    );
    expect(find.text('Turn on'), findsOneWidget);
    await unmount(tester);
  });
}

/// Removes the app inside the test zone so stream queries and timers end.
Future<void> unmount(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 1));
}

Finder _scrollableIn(Finder screen) => find.descendant(of: screen, matching: find.byType(Scrollable)).first;
