import 'dart:io';

import 'package:drift/drift.dart' show OrderingTerm, Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reparc/app/app.dart';
import 'package:reparc/app/router.dart';
import 'package:reparc/core/chalk.dart';
import 'package:reparc/core/clock.dart';
import 'package:reparc/data/database.dart';
import 'package:reparc/data/providers.dart';
import 'package:reparc/data/settings_repository.dart';
import 'package:reparc/data/workout_repository.dart';
import 'package:reparc/features/exercises/library/library.dart';
import 'package:reparc/features/workout/session_editor.dart';

import 'helpers.dart';

/// Correcting a saved workout (handbook 4.2, step 8).
void main() {
  late AppDatabase db;
  late FakeClock clock;
  late WorkoutRepository repo;
  late String id;
  final library = ExerciseLibrary.parse(File('assets/exercises/library.json').readAsStringSync());

  setUp(() {
    db = memoryDb();
    clock = FakeClock(DateTime(2026, 3, 2, 18));
    repo = WorkoutRepository(db, clock.call);
  });
  tearDown(() => closeDb(db));

  Future<List<SetEntry>> sets() => (db.select(db.setEntries)..orderBy([(s) => OrderingTerm.asc(s.position)])).get();

  /// Two exercises, two sets each. The first set is 60 kg × 8, done.
  Future<void> open(WidgetTester tester, {Size size = const Size(390, 1200), double text = 1}) async {
    tester.view.physicalSize = size * 3;
    tester.view.devicePixelRatio = 3;
    tester.platformDispatcher.textScaleFactorTestValue = text;
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(() {
      tester.view.reset();
      tester.platformDispatcher.clearAllTestValues();
    });
    await tester.runAsync(() async {
      await SettingsRepository(db).setOnboarded();
      await SettingsRepository(db).setIntroSeen();
      id = await repo.startSession();
      for (final n in ['Bench press', 'Cable row']) {
        final e = await repo.createExercise(name: n);
        await repo.addExerciseWithSets(id, e);
      }
      final d = (await repo.loadSession(id))!;
      for (final e in d.exercises) {
        for (final s in e.sets.skip(2)) {
          await repo.deleteSet(s.id);
        }
      }
      final first = d.exercises.first.sets.first;
      await repo.updateSet(
        first.id,
        const SetEntriesCompanion(load: Value(60), loadUnit: Value('kg'), reps: Value(8), completed: Value(true)),
      );
      clock.advance(const Duration(minutes: 40));
      await repo.end(id, finished: true);
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(clock.call),
          libraryProvider.overrideWith((ref) async => library),
        ],
        child: ReparcApp(router: buildRouter(initialLocation: '/workout/session/$id/edit')),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }

  Finder field(String label) => find.widgetWithText(TextField, label);

  group('a time is read as people type it', () {
    for (final (text, sec) in [
      ('', null),
      ('45', 45),
      ('1:30', 90),
      ('1:02:03', 3723),
      ('1:2:3:4', -1),
      ('abc', -1),
      ('1:-5', -1),
    ]) {
      test('"$text"', () => expect(parseDuration(text), sec));
    }
  });

  testWidgets('each set is one line; tap it to correct the weight and reps', (tester) async {
    await open(tester);
    expect(find.text('60 kg × 8'), findsOneWidget);
    expect(find.text('Not done'), findsNWidgets(3), reason: 'A set that was not done says so');
    await tester.tap(find.text('60 kg × 8'));
    await tester.pumpAndSettle();
    await tester.enterText(field('Weight'), '62.5');
    await tester.enterText(field('Reps'), '9');
    await tester.tap(find.text('Save set'));
    await tester.pumpAndSettle();
    expect(find.text('62.5 kg × 9'), findsOneWidget);
    final s = (await sets()).firstWhere((s) => s.load != null);
    expect((s.load, s.loadUnit, s.reps, s.completed), (62.5, 'kg', 9, true));
    await close(tester);
  });

  testWidgets('a wrong value is named on its own field and nothing is saved', (tester) async {
    await open(tester);
    await tester.tap(find.text('60 kg × 8'));
    await tester.pumpAndSettle();
    await tester.enterText(field('Weight'), 'heavy');
    await tester.enterText(field('Time (m:ss)'), '1:xx');
    await tester.tap(find.text('Save set'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a number'), findsOneWidget);
    expect(find.text('Use m:ss'), findsOneWidget);
    expect((await sets()).firstWhere((s) => s.reps != null).load, 60);
    await close(tester);
  });

  testWidgets('an empty field stays missing, never zero', (tester) async {
    await open(tester);
    await tester.tap(find.text('60 kg × 8'));
    await tester.pumpAndSettle();
    await tester.enterText(field('Weight'), '');
    await tester.tap(find.text('Save set'));
    await tester.pumpAndSettle();
    final s = (await sets()).firstWhere((s) => s.reps != null);
    expect((s.load, s.loadUnit), (null, null));
    expect(find.text('8 reps'), findsOneWidget);
    await close(tester);
  });

  testWidgets('mark a forgotten set as done, and give it a rest and a note', (tester) async {
    await open(tester);
    await tester.tap(find.text('Not done').first);
    await tester.pumpAndSettle();
    expect(field('Note'), findsNothing, reason: 'Rare values stay folded');
    await tester.enterText(field('Reps'), '10');
    await tester.tap(find.text('Done'));
    await tester.tap(find.text('Distance, rest and note'));
    await tester.pumpAndSettle();
    await tester.enterText(field('Rest after (m:ss)'), '1:30');
    await tester.enterText(field('Note'), 'Felt easy');
    await tester.ensureVisible(find.text('Save set'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save set'));
    await tester.pumpAndSettle();
    final s = (await sets()).firstWhere((s) => s.reps == 10);
    expect((s.completed, s.restSec, s.note, s.load), (true, 90, 'Felt easy', null));
    expect(find.text('Not done'), findsNWidgets(2));
    await close(tester);
  });

  testWidgets('delete a set, then undo', (tester) async {
    await open(tester);
    await tester.tap(find.text('60 kg × 8'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Delete set'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete set'));
    await tester.pumpAndSettle();
    expect(await sets(), hasLength(3));
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(await sets(), hasLength(4));
    expect(find.text('60 kg × 8'), findsOneWidget);
    await close(tester);
  });

  testWidgets('add a set, move an exercise up, and remove one with undo', (tester) async {
    await open(tester);
    await tester.tap(find.text('Add a set').first);
    await tester.pumpAndSettle();
    expect(await sets(), hasLength(5));
    await tester.tap(find.byTooltip('Options for Cable row'));
    await tester.pumpAndSettle();
    expect(find.text('Move down'), findsNothing, reason: 'It is the last one');
    await tester.tap(find.text('Move up'));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('Cable row')).dy, lessThan(tester.getTopLeft(find.text('Bench press')).dy));
    await tester.tap(find.byTooltip('Options for Bench press'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove from workout'));
    await tester.pumpAndSettle();
    expect(find.text('Bench press'), findsNothing);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Bench press'), findsOneWidget);
    expect(find.text('60 kg × 8'), findsOneWidget);
    await close(tester);
  });

  testWidgets('the exercise form asks for a name, and saves the rest', (tester) async {
    await open(tester);
    await tester.tap(find.byTooltip('Options for Bench press'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit exercise details'));
    await tester.pumpAndSettle();
    await tester.enterText(field('Name'), ' ');
    await tester.tap(find.text('Save exercise'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a name.'), findsOneWidget);
    await tester.enterText(field('Name'), 'Bench press');
    await tester.enterText(field('Variation (optional)'), 'paused');
    await tester.tap(find.text('Save exercise'));
    await tester.pumpAndSettle();
    expect(find.text('Bench press, paused'), findsOneWidget);
    await close(tester);
  });

  for (final (name, size, text) in [
    ('a narrow phone', const Size(320, 640), 1.0),
    ('large text', const Size(390, 844), 2.0),
  ]) {
    testWidgets('the page and the set sheet fit $name', (tester) async {
      await open(tester, size: size, text: text);
      expect(tester.takeException(), isNull);
      await tester.tap(
        find.byWidgetPredicate((w) => w is LineRow && (w.when ?? '').startsWith('Set')).hitTestable().first,
      );
      await tester.pumpAndSettle();
      expect(find.text('Save set'), findsOneWidget);
      await tester.ensureVisible(find.text('Distance, rest and note'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Distance, rest and note'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await close(tester);
    });
  }
}
