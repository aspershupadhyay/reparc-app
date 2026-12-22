import 'dart:io';

import 'package:drift/drift.dart' show OrderingTerm, Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reparc/app/app.dart';
import 'package:reparc/app/router.dart';
import 'package:reparc/core/chalk.dart';
import 'package:reparc/core/clock.dart';
import 'package:reparc/core/format.dart';
import 'package:reparc/data/database.dart';
import 'package:reparc/data/models.dart';
import 'package:reparc/data/providers.dart';
import 'package:reparc/data/settings_repository.dart';
import 'package:reparc/features/exercises/library/library.dart';
import 'package:reparc/features/me/ai_connections_screen.dart';
import 'package:reparc/features/me/me_screen.dart';
import 'package:reparc/features/workout/live_session_screen.dart';
import 'package:reparc/features/workout/session_detail_screen.dart';

import 'helpers.dart';

void main() {
  late AppDatabase db;
  late FakeClock clock;
  // Asset loading is real I/O, which never settles under fake async.
  final library = ExerciseLibrary.parse(File('assets/exercises/library.json').readAsStringSync());

  setUp(() {
    db = memoryDb();
    clock = FakeClock(DateTime(2026, 3, 2, 18));
  });
  // Close outside the fake-async test zone.
  tearDown(() => db.close());

  Future<void> pumpApp(WidgetTester tester, {String at = '/home', bool onboarded = true}) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    if (onboarded) await tester.runAsync(() => SettingsRepository(db).setOnboarded());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(clock.call),
          libraryProvider.overrideWith((ref) async => library),
        ],
        child: ReparcApp(router: buildRouter(initialLocation: at)),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('five labelled tabs in the accepted order, each reachable', (tester) async {
    await pumpApp(tester);
    final labels = ['Home', 'Workout', 'Meal', 'Analytics', 'Me'];
    for (final (i, l) in labels.indexed) {
      expect(find.bySemanticsLabel('$l, tab ${i + 1} of 5'), findsOneWidget);
    }
    await tester.tap(find.bySemanticsLabel('Workout, tab 2 of 5'));
    await tester.pumpAndSettle();
    expect(find.text('FREE WORKOUT'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Meal, tab 3 of 5'));
    await tester.pumpAndSettle();
    expect(find.text('Your plate is empty'), findsOneWidget);
    expect(find.text(missingText), findsNothing, reason: 'An empty day is not rows of dashes');
    await tester.tap(find.bySemanticsLabel('Analytics, tab 4 of 5'));
    await tester.pumpAndSettle();
    expect(find.text('Not enough to say yet'), findsOneWidget, reason: 'No verdict without data');
    expect(find.text('Check in'), findsOneWidget);
    await tester.tap(find.text('Training'));
    await tester.pumpAndSettle();
    expect(find.text('No workouts yet'), findsOneWidget, reason: 'No zeros before the first workout');
    expect(find.text('Hard sets a week'), findsNothing);
    await tester.tap(find.bySemanticsLabel('Me, tab 5 of 5'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('AI connections'),
      300,
      scrollable: _scrollableIn(find.byType(MeScreen)),
    );
    expect(
      find.descendant(of: find.widgetWithText(LineRow, 'AI connections'), matching: find.text('Off')),
      findsOneWidget,
    );
    await unmount(tester);
  });

  testWidgets('a new user lands in setup, answers, and gets a plan, targets, and a first workout', (tester) async {
    await pumpApp(tester, onboarded: false);
    expect(find.text('Build my plan'), findsOneWidget, reason: 'Setup, not an empty dashboard');
    await tester.tap(find.text('Build my plan'));
    await tester.pumpAndSettle();
    Future<void> pick(String text) async {
      await tester.tap(find.text(text));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
    }

    await pick('Strength');
    await pick('Beginner');
    expect(find.text('Suggested for you'), findsOneWidget);
    await pick('3 days');
    expect(find.text('About you'), findsOneWidget);
    await tester.tap(find.text('Male'));
    await tester.enterText(find.widgetWithText(TextField, 'Age'), '30');
    await tester.enterText(find.widgetWithText(TextField, 'Height'), '178');
    await tester.enterText(find.widgetWithText(TextField, 'Weight'), '80');
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    await pick('Build muscle');
    await pick('Eat everything');
    await pick('Moderate');
    expect(find.text('Bring in your steps'), findsOneWidget);
    await tester.tap(find.text('Finish'));
    await tester.pumpAndSettle();
    expect(find.text('Your plan is ready'), findsOneWidget);
    expect(find.text('FIRST WORKOUT'), findsOneWidget);
    expect(find.text('Each day'), findsOneWidget, reason: 'Targets from the answers');
    final programs = await tester.runAsync(() => db.select(db.programs).get());
    expect(programs!.single.goal, 'strength');
    expect(programs.single.level, 'beginner');
    final weights = await tester.runAsync(() => db.select(db.bodyWeights).get());
    expect(weights!.single.value, 80);
    await tester.tap(find.text('Go to Home'));
    await tester.pumpAndSettle();
    expect(find.text('NEXT IN YOUR PLAN'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('the first-run setup can be skipped and does not come back', (tester) async {
    await pumpApp(tester, onboarded: false);
    await tester.tap(find.text('Skip, I will set it up later'));
    await tester.pumpAndSettle();
    expect(find.text('Build my plan'), findsNothing);
    expect(find.text('Good evening'), findsOneWidget);
    expect(await tester.runAsync(() => db.select(db.programs).get()), isEmpty);
    await unmount(tester);
  });

  testWidgets('log a workout set from start to saved history', (tester) async {
    await pumpApp(tester, at: '/workout');

    await tester.tap(find.widgetWithText(FilledButton, 'Start workout'));
    await tester.pumpAndSettle();
    expect(find.text('Add an exercise to start'), findsOneWidget);
    expect(await db.select(db.workoutSessions).get(), hasLength(1));

    // Create an exercise without leaving the workout.
    await tester.tap(find.widgetWithText(OutlinedButton, 'Add exercise'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(OutlinedButton, 'Create your own'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Squat');
    await tester.tap(find.widgetWithText(FilledButton, 'Save exercise'));
    await tester.pumpAndSettle();
    expect(find.text('Squat'), findsWidgets, reason: 'On its card and as the next step');

    // A new exercise starts with three empty sets: weight and reps each.
    final fields = find.byType(TextField);
    expect(fields, findsNWidgets(6));
    await tester.enterText(fields.at(0), '100');
    await tester.enterText(fields.at(1), '5');
    await tester.pumpAndSettle();

    final sets = await (db.select(db.setEntries)..orderBy([(s) => OrderingTerm.asc(s.position)])).get();
    expect(sets, hasLength(3));
    final set = sets.first;
    expect(set.load, 100);
    expect(set.loadUnit, 'kg');
    expect(set.reps, 5);
    expect(set.completed, isFalse);

    await tester.tap(find.bySemanticsLabel('Set 1 complete'));
    await tester.pumpAndSettle();
    expect((await db.select(db.setEntries).get()).where((s) => s.completed), hasLength(1));
    expect(find.bySemanticsLabel(RegExp('^Rest left')), findsOneWidget, reason: 'The ring clock times the rest');

    // Leaving the screen keeps the session live.
    await tester.tap(find.byTooltip('Leave screen. The workout keeps running.'));
    await tester.pumpAndSettle();
    expect(find.text('TRAINING NOW'), findsWidgets);
    await tester.tap(find.widgetWithText(FilledButton, 'Continue workout'));
    await tester.pumpAndSettle();

    // The sets scroll under the pinned clock panel.
    await tester.scrollUntilVisible(
      find.widgetWithText(TextButton, 'Finish workout'),
      300,
      scrollable: find
          .descendant(
            of: find.descendant(of: find.byType(LiveSessionScreen), matching: find.byType(CustomScrollView)),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.tap(find.widgetWithText(TextButton, 'Finish workout'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Finish and save'));
    await tester.pumpAndSettle();

    final session = (await db.select(db.workoutSessions).get()).single;
    expect(session.status, SessionStatus.finished);
    expect(find.byType(SessionDetailScreen), findsOneWidget);
    expect(find.text('Finished'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('a set that becomes done keeps a weight typed on screen', (tester) async {
    await pumpApp(tester, at: '/workout');
    await tester.tap(find.widgetWithText(FilledButton, 'Start workout'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(OutlinedButton, 'Add exercise'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(OutlinedButton, 'Create your own'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Squat');
    await tester.tap(find.widgetWithText(FilledButton, 'Save exercise'));
    await tester.pumpAndSettle();

    // A value on screen that did not reach the database, as when text
    // comes in without a key press (launch review, 2026-10-10).
    final load = tester.widget<TextField>(find.byType(TextField).at(0)).controller!;
    load.text = '30';
    var first = (await (db.select(db.setEntries)..orderBy([(s) => OrderingTerm.asc(s.position)])).get()).first;
    expect(first.load, isNull);

    // Another change to the set rebuilds the row; the text stays.
    await (db.update(db.setEntries)..where((s) => s.id.equals(first.id))).write(
      const SetEntriesCompanion(note: Value('felt easy')),
    );
    await tester.pumpAndSettle();
    expect(load.text, '30');

    // The set ends (as the guide's set time running out does).
    await (db.update(db.setEntries)..where((s) => s.id.equals(first.id))).write(
      const SetEntriesCompanion(completed: Value(true)),
    );
    await tester.pumpAndSettle();
    first = (await (db.select(db.setEntries)..where((s) => s.id.equals(first.id))).getSingle());
    expect(first.load, 30);
    expect(first.loadUnit, 'kg');
    expect(first.reps, isNull, reason: 'Nothing is invented for an empty field');
    await unmount(tester);
  });

  testWidgets('one tap on an empty set saves the weight and reps shown as hints', (tester) async {
    await pumpApp(tester, at: '/workout');
    await tester.tap(find.widgetWithText(FilledButton, 'Start workout'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(OutlinedButton, 'Add exercise'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(OutlinedButton, 'Create your own'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Squat');
    await tester.tap(find.widgetWithText(FilledButton, 'Save exercise'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), '100');
    await tester.enterText(find.byType(TextField).at(1), '5');
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Set 1 complete'));
    await tester.pumpAndSettle();
    // The guide fills set 2 from set 1; empty it, so its fields show
    // only the hints (100 and 5 from set 1).
    var sets = await (db.select(db.setEntries)..orderBy([(s) => OrderingTerm.asc(s.position)])).get();
    await (db.update(db.setEntries)..where((s) => s.id.equals(sets[1].id))).write(
      const SetEntriesCompanion(load: Value(null), loadUnit: Value(null), reps: Value(null)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Set 2 complete'));
    await tester.pumpAndSettle();
    sets = await (db.select(db.setEntries)..orderBy([(s) => OrderingTerm.asc(s.position)])).get();
    expect((sets[1].completed, sets[1].load, sets[1].loadUnit, sets[1].reps), (true, 100.0, 'kg', 5));
    await unmount(tester);
  });

  testWidgets('browse the library, open a library exercise, and log it', (tester) async {
    // Reduced motion keeps the photo loop still so the test can settle.
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await pumpApp(tester, at: '/workout');

    await tester.tap(find.text('Exercises'));
    await tester.pumpAndSettle();
    expect(find.text('Body parts'), findsOneWidget);

    // Arms opens a card for each of its muscles; a card opens its moves,
    // with picks to start.
    final arms = find.bySemanticsLabel(RegExp('^Arms. Biceps, Triceps, Forearms'));
    await tester.ensureVisible(arms);
    await tester.pumpAndSettle();
    await tester.tap(arms);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel(RegExp('^Biceps. ')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('^Triceps. ')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('^Forearms. ')), findsOneWidget);
    await tester.tap(find.bySemanticsLabel(RegExp('^Biceps. ')));
    await tester.pumpAndSettle();
    expect(find.text('Start here'), findsOneWidget);
    expect(find.textContaining('Barbell curl'), findsWidgets);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel(RegExp('^Triceps. ')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Triceps pushdown'), findsWidgets);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();

    final search = find.textContaining('Search ${library.moves.length} exercises');
    await tester.ensureVisible(search);
    await tester.pumpAndSettle();
    await tester.tap(search);
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'air bike');
    await tester.pumpAndSettle();
    expect(find.text('1 exercise'), findsOneWidget);
    await tester.tap(find.text('Air bike'));
    await tester.pumpAndSettle();
    expect(find.text('End'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('How to do it'), 300, scrollable: find.byType(Scrollable).last);
    expect(find.text('How to do it'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Start workout with this'));
    await tester.pumpAndSettle();
    final ex = (await db.select(db.exercises).get()).single;
    expect(ex.catalogId, 'lib:Air_Bike');
    // Library names are shown and saved in sentence case (D-032).
    expect(ex.name, 'Air bike');
    await unmount(tester);
  });

  testWidgets('guide link in a live workout opens the guide above it', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await pumpApp(tester, at: '/workout');

    await tester.tap(find.widgetWithText(FilledButton, 'Start workout'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(OutlinedButton, 'Add exercise'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'back squat');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Back squat'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Set 1 complete'), findsOneWidget);
    // First time on this move: setup help, marked as not yet checked.
    await tester.tap(find.text('First time? Set up'));
    await tester.pumpAndSettle();
    expect(find.text('Not yet checked by a coach.'), findsOneWidget);
    expect(find.text('Machine taken? Swap'), findsOneWidget);

    await tester.tap(find.byTooltip('How to do Back squat'));
    await tester.pumpAndSettle();
    expect(find.textContaining('king of leg strength'), findsOneWidget);
    // The move is already in the workout, so the guide offers no add button.
    expect(find.text('Add to workout'), findsNothing);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(FilledButton, 'Start workout'), findsOneWidget, reason: 'Back on the live workout');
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
