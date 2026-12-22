import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reparc/app/app.dart';
import 'package:reparc/app/router.dart';
import 'package:reparc/core/clock.dart';
import 'package:reparc/data/database.dart';
import 'package:reparc/data/models.dart';
import 'package:reparc/data/providers.dart';
import 'package:reparc/domain/answers.dart';
import 'package:reparc/domain/meal_plan.dart';
import 'package:reparc/domain/targets.dart';
import 'package:reparc/features/exercises/library/library.dart';
import 'package:reparc/features/me/ai_file_screen.dart';
import 'package:reparc/mcp/reparc_tools.dart';

import 'app_flow_test.dart' show unmount;
import 'helpers.dart';

void main() {
  late AppDatabase db;
  late FakeClock clock;
  final library = ExerciseLibrary.parse(File('assets/exercises/library.json').readAsStringSync());
  final foods = FoodLibrary.parse(File('assets/foods/foods.json').readAsStringSync());

  setUp(() {
    db = memoryDb();
    clock = FakeClock(DateTime(2026, 3, 2, 9));
  });
  tearDown(() => closeDb(db));

  Future<void> pumpApp(WidgetTester tester, {String at = '/home'}) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(clock.call),
          libraryProvider.overrideWith((ref) async => library),
          foodLibraryProvider.overrideWith((ref) async => foods),
        ],
        child: ReparcApp(router: buildRouter(initialLocation: at)),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('choose a roadmap, open today, and start it with warm-up sets', (tester) async {
    await pumpApp(tester, at: '/workout');
    expect(find.text('No plan yet'), findsOneWidget);
    for (final g in goalOrder) {
      expect(find.text(goalAnswer(g).title, skipOffstage: false), findsOneWidget);
    }
    await unmount(tester);
    await pumpApp(tester, at: '/workout/plan/new?goal=calisthenics&level=beginner&days=3');
    await bring(tester, find.text('No weights'));
    await tester.tap(find.text('No weights'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Follow this plan'));
    await tester.pumpAndSettle();

    // Back on the Workout tab, with the first day ready to start.
    expect(find.text('Skills A'), findsWidgets);
    // Let the message close.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Start workout'));
    await tester.pumpAndSettle();

    final session = (await db.select(db.workoutSessions).get()).single;
    expect(session.name, 'Skills A');
    expect(session.programId, isNotNull);
    final sets = await db.select(db.setEntries).get();
    final warm = sets.where((s) => s.setType == SetType.warmup).toList();
    // Five warm-up moves, one set each to tick off. Body-weight moves get no ramp-up sets.
    expect(warm, hasLength(5), reason: 'Warm-up moves only');
    expect(warm.every((s) => !s.completed && s.reps == null && s.load == null), isTrue);
    final notes = (await db.select(db.sessionExercises).get()).map((e) => e.note ?? '').toList();
    expect(notes.where((n) => n.startsWith('Warm-up')), hasLength(5));
    expect(notes.where((n) => n.contains('Ramp-up')), isEmpty);
    await unmount(tester);
  });

  testWidgets('plan a vegan day, add it as planned, and see targets in Meal', (tester) async {
    await db.into(db.settings).insert(SettingsCompanion.insert(key: 'targetsOn', value: 'true'));
    for (final e in const Profile(
      sex: Sex.female,
      ageYears: 30,
      heightCm: 165,
      weightKg: 60,
      activity: Activity.moderate,
      goal: BodyGoal.gain,
      diet: Diet.vegan,
    ).toMap().entries) {
      if (e.value != null) {
        await db.into(db.settings).insert(SettingsCompanion.insert(key: 'profile.${e.key}', value: e.value!));
      }
    }
    await pumpApp(tester, at: '/meal');
    expect(find.text('Protein'), findsWidgets);
    expect(find.text('Fibre'), findsWidgets);
    // 60 kg × (1.8 + 0.2 for vegan) = 120 g.
    expect(find.text('0 of 120 g'), findsOneWidget);

    await bring(tester, find.text('Plan the day'));
    await tester.tap(find.text('Plan the day'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Sized for your targets'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Add to this day as planned'),
      300,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.text('Add to this day as planned'));
    await tester.pumpAndSettle();

    final entries = await db.select(db.mealEntries).get();
    expect(entries, isNotEmpty);
    expect(entries.every((e) => e.status == MealStatus.planned), isTrue, reason: 'Plans are never logged as eaten');
    expect(entries.every((e) => e.source.startsWith('USDA FoodData Central')), isTrue);
    final animal = {
      for (final f in foods.foods)
        if (f.diet != 'plant') f.name,
    };
    expect(entries.where((e) => animal.contains(e.name)), isEmpty, reason: 'Vegan plan has no animal foods');
    await unmount(tester);
  });

  testWidgets('Analytics has a view for each part, and each is one tap away', (tester) async {
    await pumpApp(tester, at: '/analytics');
    for (final (label, opens) in [
      ('Training', 'Nothing to show yet'),
      ('Heart', 'No active minutes in the last 7 days'),
      ('Sleep', 'See your nights'),
      ('Food', 'Add what you eat on Meal, and it adds up here.'),
      ('Body', 'No weigh-ins yet'),
      ('Today', 'Not enough to say yet'),
    ]) {
      // The row of views scrolls sideways on a narrow phone.
      if (label == 'Today') {
        await tester.drag(find.text('Food').first, const Offset(300, 0));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text(label).first);
      await tester.pumpAndSettle();
      expect(find.text(opens), findsOneWidget, reason: label);
    }
    await unmount(tester);
  });

  testWidgets('import an AI roadmap only after preview and approval', (tester) async {
    await pumpApp(tester, at: '/me/ai/file');
    final list = find.descendant(of: find.byType(AiFileScreen), matching: find.byType(Scrollable)).first;
    // Jump to the end: a drag from the centre can land on the selectable
    // config text, which keeps the drag for itself.
    final pos = tester.state<ScrollableState>(list).position;
    pos.jumpTo(pos.maxScrollExtent);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Import a plan'), -300, scrollable: list);
    await tester.pumpAndSettle();
    // Away from the top edge, where the page's bar lies over the list.
    await Scrollable.ensureVisible(tester.element(find.text('Import a plan')), alignment: 0.5);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Import a plan', skipOffstage: false));
    await tester.pumpAndSettle();
    final example = jsonEncode((importFormats['roadmap']! as Map)['example']);
    await tester.enterText(find.widgetWithText(TextField, 'Plan JSON'), '```json\n$example\n```');
    await tester.tap(find.widgetWithText(OutlinedButton, 'Check'));
    await tester.pumpAndSettle();
    expect(find.text('Preview'), findsOneWidget);
    expect(await db.select(db.programs).get(), isEmpty, reason: 'Nothing is saved before approval');
    await tester.ensureVisible(find.text('Approve and save this plan'));
    await tester.tap(find.text('Approve and save this plan'));
    await tester.pumpAndSettle();
    final rows = await db.select(db.programs).get();
    expect(rows.single.active, isFalse, reason: 'Saved, not followed, until the user taps Follow');
    await unmount(tester);
  });

  testWidgets('make my own plan, add a day, follow it, and start a day', (tester) async {
    await pumpApp(tester, at: '/workout');
    await tester.ensureVisible(find.text('Make my own'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Make my own'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Arms');
    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();
    expect(find.text('Arms'), findsWidgets);
    expect(find.text('Day 1'), findsWidgets);
    await tester.ensureVisible(find.text('Add a day'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add a day'));
    await tester.pumpAndSettle();
    expect(find.text('Add exercises in the order you train them.'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Day 2'), findsWidgets);
    await bring(tester, find.text('Follow this plan'), by: 140);
    await tester.tap(find.text('Follow this plan'));
    await tester.pumpAndSettle();
    final row = (await db.select(db.programs).get()).single;
    expect(row.active, isTrue);
    expect(row.daysPerWeek, 2);
    await unmount(tester);
  });
}
