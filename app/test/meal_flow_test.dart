import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reparc/app/app.dart';
import 'package:reparc/app/router.dart';
import 'package:reparc/core/chalk.dart';
import 'package:reparc/core/clock.dart';
import 'package:reparc/core/format.dart';
import 'package:reparc/data/database.dart';
import 'package:reparc/data/meal_repository.dart';
import 'package:reparc/data/models.dart';
import 'package:reparc/data/providers.dart';
import 'package:reparc/domain/meal_plan.dart';
import 'package:reparc/domain/targets.dart';
import 'package:reparc/features/meal/dish.dart';
import 'package:reparc/features/meal/nutrients_screen.dart';

import 'app_flow_test.dart' show unmount;
import 'helpers.dart';

const _adult = Profile(
  sex: Sex.male,
  ageYears: 30,
  heightCm: 178,
  weightKg: 72,
  activity: Activity.moderate,
  goal: BodyGoal.maintain,
);

void main() {
  late AppDatabase db;
  final foods = FoodLibrary.parse(File('assets/foods/foods.json').readAsStringSync());
  final now = DateTime(2026, 3, 2, 9);

  setUp(() => db = memoryDb());
  tearDown(() => closeDb(db));

  Future<void> set(String key, String value) =>
      db.into(db.settings).insertOnConflictUpdate(SettingsCompanion.insert(key: key, value: value));

  Future<void> profile(Profile p) async {
    await set('targetsOn', 'true');
    for (final MapEntry(:key, :value) in p.toMap().entries) {
      if (value != null) await set('profile.$key', value);
    }
  }

  var made = 0;
  Future<void> log(
    String name, {
    String day = '2026-03-02',
    String slot = 'slot-lunch',
    double? kcal = 200,
    double? protein = 10,
    double amount = 1,
    MealStatus status = MealStatus.eaten,
  }) => db
      .into(db.mealEntries)
      .insert(
        MealEntriesCompanion.insert(
          id: 'm${made++}',
          day: day,
          slotId: slot,
          name: name,
          source: 'Entered by you',
          status: status,
          timeZoneName: 'local',
          createdAt: now.add(Duration(minutes: made)),
          updatedAt: now,
          energyKcal: Value(kcal),
          proteinG: Value(protein),
          amount: Value(amount),
          amountUnit: const Value('serving'),
        ),
      );

  Future<List<MealEntry>> entries([String day = '2026-03-02']) =>
      (db.select(db.mealEntries)..where((e) => e.day.equals(day))).get();

  Future<void> pumpApp(
    WidgetTester tester, {
    String at = '/meal',
    Size size = const Size(390, 844),
    double text = 1,
  }) async {
    tester.view.physicalSize = size * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    tester.platformDispatcher
      ..accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true)
      ..textScaleFactorTestValue = text;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(() => now),
          foodLibraryProvider.overrideWith((ref) async => foods),
        ],
        child: ReparcApp(router: buildRouter(initialLocation: at)),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Finder button(String label) => find.widgetWithText(FilledButton, label);
  Finder number(String text) => find.byWidgetPredicate((w) => w is Roll && w.text == text);
  int onPlate(WidgetTester tester) => tester.widget<Dish>(find.byType(Dish)).foods.length;

  testWidgets('find a food, choose the portion and the meal, and it is on the plate', (tester) async {
    await profile(_adult);
    await pumpApp(tester);
    expect(find.text('Your plate is empty'), findsOneWidget);
    await tap(tester, button('Add food'));
    // It is nine in the morning, so the sheet is for breakfast.
    expect(find.text('Add to breakfast'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'roti');
    await tester.pumpAndSettle();
    await tap(tester, find.text('Roti / chapati').first);
    expect(find.text('1 portion is 1 roti (7 in), 40 g'), findsOneWidget);
    expect(find.text('Values from USDA. Details'), findsOneWidget);
    await tap(tester, find.text('Dinner'));
    await tap(tester, button('Add to dinner'));

    final e = (await entries()).single;
    expect((e.slotId, e.amount, e.amountUnit, e.status), ('slot-dinner', 40.0, 'g', MealStatus.eaten));
    expect(e.source, startsWith('USDA'));
    expect(onPlate(tester), 1);
    await bring(tester, find.text('Dinner'));
    expect(find.text('Roti'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('no food by that name: say so, and offer to enter it with the name filled in', (tester) async {
    await pumpApp(tester);
    await tap(tester, button('Add food'));
    await tester.enterText(find.byType(TextField), 'qqzz');
    await tester.pumpAndSettle();
    expect(find.textContaining('qqzz'), findsWidgets);
    await tap(tester, find.text('Can\'t find it? Enter it yourself'));
    expect(find.widgetWithText(TextField, 'qqzz'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('change a portion from the plate, and move it to another meal', (tester) async {
    await log('Dal', kcal: 230, protein: 14);
    await pumpApp(tester);
    await tap(tester, find.byType(Dish));
    expect(find.text('Dal'), findsWidgets);
    final dial = find.semantics.byLabel('Portions');
    final handle = tester.ensureSemantics();
    tester.semantics.increase(dial);
    await tester.pumpAndSettle();
    handle.dispose();
    await tap(tester, find.text('Dinner'));
    await tap(tester, button('Save'));
    final e = (await entries()).single;
    expect((e.amount, e.slotId, e.energyKcal), (1.5, 'slot-dinner', 230.0), reason: 'The values of one serving stay');
    expect(number('345'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('pull a food off the plate, then undo', (tester) async {
    await log('Dal');
    await pumpApp(tester);
    final was = (await entries()).single;
    await tester.dragFrom(tester.getCenter(find.byType(Dish)), const Offset(0, 190));
    await tester.pumpAndSettle();
    expect(await entries(), isEmpty);
    expect(find.text('Your plate is empty'), findsOneWidget);
    expect(find.text('Dal removed'), findsOneWidget);
    await tap(tester, find.text('Undo'));
    expect((await entries()).single, was, reason: 'Exactly the same record');
    expect(onPlate(tester), 1);
    await unmount(tester);
  });

  testWidgets('remove a food without any gesture on the plate', (tester) async {
    await log('Dal');
    await log('Rice');
    await pumpApp(tester);
    await bring(tester, find.text('Lunch'));
    expect(find.text('Dal and rice'), findsOneWidget);
    await tap(tester, find.text('Lunch'));
    await tap(tester, find.text('Dal'));
    await tap(tester, find.text('Remove'));
    expect((await entries()).map((e) => e.name), ['Rice']);
    await tap(tester, find.text('Undo'));
    expect((await entries()).map((e) => e.name), unorderedEquals(['Dal', 'Rice']));
    await unmount(tester);
  });

  testWidgets('a plan is not eaten until the person says so', (tester) async {
    await profile(_adult);
    await log('Dal', status: MealStatus.planned, protein: 14);
    await log('Rice', status: MealStatus.planned, protein: 5);
    await pumpApp(tester);
    expect(find.textContaining('0 of '), findsWidgets, reason: 'Planned protein does not count');
    await bring(tester, find.text('I ate all of it'));
    await tap(tester, find.text('I ate all of it'));
    expect((await entries()).map((e) => e.status), everyElement(MealStatus.eaten));
    expect(find.text('2 foods marked as eaten'), findsOneWidget);
    await tap(tester, find.text('Undo'));
    expect((await entries()).map((e) => e.status), everyElement(MealStatus.planned));

    await bring(tester, find.text('Clear the plan'));
    await tap(tester, find.text('Clear the plan'));
    expect(await entries(), isEmpty);
    await tester.pump(const Duration(milliseconds: 300));
    await tap(tester, find.text('Undo'));
    expect(await entries(), hasLength(2));
    await unmount(tester);
  });

  testWidgets('one planned food is marked as eaten from its own sheet', (tester) async {
    await log('Dal', status: MealStatus.planned);
    await pumpApp(tester);
    await tap(tester, find.byType(Dish));
    await tap(tester, button('I ate this'));
    expect((await entries()).single.status, MealStatus.eaten);
    await unmount(tester);
  });

  testWidgets('the same as yesterday comes in as a plan, and can be undone', (tester) async {
    await log('Dal', day: '2026-03-01');
    await log('Tea', day: '2026-03-01', status: MealStatus.planned);
    await pumpApp(tester);
    await bring(tester, find.text('Same as yesterday'));
    await tap(tester, find.text('Same as yesterday'));
    final copied = await entries();
    expect(copied.map((e) => e.status), everyElement(MealStatus.planned));
    expect(copied.map((e) => e.name), contains('Dal'));
    await tap(tester, find.text('Undo'));
    expect(await entries(), isEmpty);
    expect(await entries('2026-03-01'), hasLength(2), reason: 'Yesterday is not touched');
    await unmount(tester);
  });

  testWidgets('another day is one tap away in the week', (tester) async {
    await log('Dal', day: '2026-03-01');
    await pumpApp(tester);
    expect(find.text('Your plate is empty'), findsOneWidget);
    await tap(tester, find.text('Sun'));
    expect(onPlate(tester), 1);
    await tap(tester, find.text('Sat'));
    expect(find.text('Nothing was logged this day'), findsOneWidget);
    expect(find.text('Plan the day'), findsNothing, reason: 'A day that is over cannot be planned');
    await unmount(tester);
  });

  testWidgets('without a target the page asks for what is missing, and says no more', (tester) async {
    await log('Dal', kcal: 230);
    await pumpApp(tester);
    expect(number('230'), findsOneWidget);
    expect(find.text('kcal today. Add your weight for a target'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('under 18 there is a protein target and no energy target', (tester) async {
    await profile(
      const Profile(
        sex: Sex.female,
        ageYears: 15,
        heightCm: 162,
        weightKg: 52,
        activity: Activity.moderate,
        goal: BodyGoal.lose,
      ),
    );
    await log('Dal', kcal: 230);
    await pumpApp(tester);
    expect(find.text('kcal today'), findsOneWidget);
    expect(find.textContaining('left of'), findsNothing);
    expect(find.textContaining('10 of '), findsOneWidget);
    await unmount(tester);
    await pumpApp(tester, at: '/meal/nutrients');
    expect(find.text('230 kcal'), findsOneWidget);
    expect(find.textContaining('Mifflin'), findsNothing);
    await unmount(tester);
  });

  testWidgets('with energy hidden no number on the page is energy', (tester) async {
    await set('showEnergy', 'false');
    await profile(_adult);
    await log('Dal', kcal: 230, protein: 14);
    await pumpApp(tester);
    expect(find.textContaining('kcal'), findsNothing);
    expect(find.textContaining('230'), findsNothing);
    expect(find.textContaining('g protein of'), findsOneWidget);
    await bring(tester, find.text('Lunch'));
    await tap(tester, find.text('Lunch'));
    expect(find.textContaining('kcal'), findsNothing);
    await tap(tester, find.text('Dal').last);
    expect(find.textContaining('kcal'), findsNothing);
    await unmount(tester);
    await pumpApp(tester, at: '/meal/nutrients');
    expect(find.text('Energy'), findsNothing);
    await unmount(tester);
  });

  testWidgets('a food without values is missing, never zero', (tester) async {
    await log('Soup', kcal: null, protein: null);
    await pumpApp(tester);
    expect(number('0'), findsNothing);
    expect(number(missingText), findsOneWidget);
    expect(find.text('0'), findsNothing);
    expect(find.text('0 g'), findsNothing);
    await tap(tester, find.text('Protein'));
    expect(find.byType(NutrientsScreen), findsOneWidget, reason: 'The numbers open the page behind them');
    expect(find.text('Not recorded'), findsNWidgets(7));
    expect(find.textContaining('0 g'), findsNothing);
    await unmount(tester);
  });

  testWidgets('the nutrients page counts what it knows and what it does not', (tester) async {
    await profile(_adult);
    await log('Dal', protein: 14);
    await log('Soup', kcal: null, protein: null);
    await log('Paneer', protein: 30, status: MealStatus.planned);
    await pumpApp(tester, at: '/meal/nutrients');
    expect(find.text('Today so far'), findsOneWidget);
    expect(find.text('1 of 2 foods have no value'), findsNWidgets(2), reason: 'Energy and protein');
    expect(find.textContaining('14 of '), findsOneWidget);
    await bring(tester, find.text('Where the protein came from'));
    expect(find.text('Paneer'), findsNothing, reason: 'Planned, not eaten');
    expect(find.text('Soup'), findsNothing);
    await bring(tester, find.textContaining('Mifflin-St Jeor'));
    await unmount(tester);
  });

  testWidgets('a removed meal keeps its food in the day', (tester) async {
    await log('Dal');
    await MealRepository(db, () => now).archiveSlot('slot-lunch');
    await pumpApp(tester);
    await bring(tester, find.text('Lunch'));
    expect(find.text('Dal'), findsOneWidget);
    await unmount(tester);
  });

  for (final (label, size, text) in [
    ('340 px wide', const Size(340, 640), 1.0),
    ('a small phone with large text', const Size(320, 568), 2.0),
    ('the largest text', const Size(390, 844), 3.1),
  ]) {
    testWidgets('every sheet fits $label', (tester) async {
      await profile(_adult);
      await log('Dal with a long name that a person typed in full', slot: 'slot-lunch', kcal: 1230, amount: 1.25);
      await log('Rice', slot: 'slot-lunch');
      await pumpApp(tester, size: size, text: text);
      expect(tester.takeException(), isNull, reason: 'the page');
      Future<void> scrollSheet(String what) async {
        for (var i = 0; i < 12; i++) {
          await tester.drag(find.byType(Scrollable).last, const Offset(0, -260), warnIfMissed: false);
          await tester.pumpAndSettle();
        }
        expect(tester.takeException(), isNull, reason: what);
      }

      Future<void> close() async {
        rootNavigatorKey.currentState!.pop();
        await tester.pumpAndSettle();
      }

      await bring(tester, find.text('Lunch'));
      expect(tester.takeException(), isNull, reason: 'the page, scrolled');
      await tap(tester, find.text('Lunch'));
      expect(tester.takeException(), isNull, reason: 'one meal');
      await tap(tester, find.text('Rice').last);
      expect(tester.takeException(), isNull, reason: 'the portion');
      await scrollSheet('the portion, scrolled');
      await close();
      await bring(tester, button('Add food'), by: 140);
      await tap(tester, button('Add food'));
      expect(tester.takeException(), isNull, reason: 'the food list');
      await tap(tester, find.byTooltip('Enter a food yourself'));
      await scrollSheet('the form');
      await close();
      await bring(tester, find.text('Plan the rest'));
      await tap(tester, find.text('Plan the rest'));
      await scrollSheet('the plan');
      await close();
      await unmount(tester);
      await pumpApp(tester, at: '/meal/nutrients', size: size, text: text);
      await scrollSheet('nutrients');
      await unmount(tester);
    });
  }

  testWidgets('a screen reader gets words for the week, the numbers, and the meals', (tester) async {
    final handle = tester.ensureSemantics();
    await profile(_adult);
    await log('Dal', kcal: 230, protein: 14);
    await pumpApp(tester);
    expect(find.bySemanticsLabel(RegExp(r'^Today, \d+ percent of the target$')), findsOneWidget);
    expect(find.semantics.byLabel('Dal, 230 kcal'), findsOne);
    expect(find.bySemanticsLabel(RegExp(r'kcal left of')), findsOneWidget);
    expect(find.byTooltip('More'), findsOneWidget);
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    await tap(tester, button('Add food'));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    handle.dispose();
    await unmount(tester);
  });
}
