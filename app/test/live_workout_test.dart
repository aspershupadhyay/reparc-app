import 'dart:io';

import 'package:drift/drift.dart' show OrderingTerm, Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reparc/app/app.dart';
import 'package:reparc/app/router.dart';
import 'package:reparc/core/clock.dart';
import 'package:reparc/core/dial.dart';
import 'package:reparc/core/flood.dart';
import 'package:reparc/data/database.dart';
import 'package:reparc/data/models.dart';
import 'package:reparc/data/providers.dart';
import 'package:reparc/data/settings_repository.dart';
import 'package:reparc/data/workout_repository.dart';
import 'package:reparc/features/exercises/library/library.dart';
import 'package:reparc/features/workout/guide_controller.dart';
import 'package:reparc/features/workout/live_clock.dart';
import 'package:reparc/features/workout/live_session_screen.dart';
import 'package:reparc/features/workout/live_set.dart';
import 'package:reparc/features/workout/live_stage.dart';
import 'package:reparc/features/workout/loaded_bar.dart';
import 'package:reparc/features/workout/lock_alerts.dart';
import 'package:reparc/features/workout/voice.dart';

import 'fake_guide.dart';
import 'helpers.dart';

void main() {
  late AppDatabase db;
  late FakeClock clock;
  late WorkoutRepository repo;
  final library = ExerciseLibrary.parse(File('assets/exercises/library.json').readAsStringSync());

  setUp(() {
    db = memoryDb();
    clock = FakeClock(DateTime(2026, 3, 2, 18));
    repo = WorkoutRepository(db, clock.call);
  });
  tearDown(() => closeDb(db));

  Future<String> exercise(String name, {String? equipment, String? catalogId}) => catalogId == null
      ? repo.createExercise(name: name, equipment: equipment)
      : repo.ensureCatalogExercise(catalogId: catalogId, name: name, equipment: equipment);

  Future<List<SetEntry>> sets() => (db.select(db.setEntries)..orderBy([(s) => OrderingTerm.asc(s.position)])).get();

  group('the record', () {
    test('doNext puts an exercise before the first one with open sets', () async {
      final id = await repo.startSession();
      final a = await exercise('A'), b = await exercise('B'), c = await exercise('C');
      for (final e in [a, b, c]) {
        await repo.addExerciseWithSets(id, e);
      }
      var d = (await repo.loadSession(id))!;
      for (final s in d.exercises.first.sets) {
        await repo.setCompleted(s.id, true);
      }
      await repo.setSkipped(d.exercises[2].item.id, true);
      await repo.doNext(id, d.exercises[2].item.id);
      d = (await repo.loadSession(id))!;
      expect([for (final e in d.exercises) e.exercise.name], ['A', 'C', 'B']);
      expect(d.exercises[1].item.skipped, isFalse, reason: 'Asking for it means doing it');
    });

    test('a swap keeps the sets already done with the old exercise', () async {
      final id = await repo.startSession();
      final squat = await exercise('Squat'), press = await exercise('Leg press');
      await repo.addExerciseWithSets(id, squat);
      var d = (await repo.loadSession(id))!;
      final first = d.exercises.single.sets.first;
      await repo.updateSet(
        first.id,
        const SetEntriesCompanion(load: Value(100), loadUnit: Value('kg'), reps: Value(5)),
      );
      await repo.setCompleted(first.id, true);
      await repo.swapSessionExercise(d.exercises.single.item.id, press);
      d = (await repo.loadSession(id))!;
      expect([for (final e in d.exercises) (e.exercise.name, e.sets.length)], [('Squat', 1), ('Leg press', 2)]);
      expect(d.exercises.first.sets.single.load, 100);
      expect(d.exercises.last.sets.every((s) => s.load == null && !s.completed), isTrue);
    });

    test('a swap before any set is done replaces the exercise', () async {
      final id = await repo.startSession();
      final squat = await exercise('Squat'), press = await exercise('Leg press');
      await repo.addExerciseWithSets(id, squat);
      final d = (await repo.loadSession(id))!;
      await repo.swapSessionExercise(d.exercises.single.item.id, press);
      final after = (await repo.loadSession(id))!;
      expect([for (final e in after.exercises) (e.exercise.name, e.sets.length)], [('Leg press', 3)]);
    });

    test('a hold gets a time to aim for, then the time held last', () async {
      final id = await repo.startSession(), plank = await exercise('Front plank', catalogId: 'plank');
      await repo.addExerciseWithSets(id, plank);
      final first = (await sets()).first;
      expect((first.targetSec, isTimedSet(first)), (30, true));
      await repo.updateSet(first.id, const SetEntriesCompanion(durationSec: Value(52)));
      await repo.setCompleted(first.id, true);
      await repo.addExerciseWithSets(id, plank);
      expect((await sets()).where((s) => !s.completed).map((s) => s.targetSec), contains(52));
    });

    test('a set of reps with a measured time is not a hold', () async {
      final id = await repo.startSession();
      await repo.addExerciseWithSets(id, await exercise('Squat'));
      final first = (await sets()).first;
      await repo.updateSet(first.id, const SetEntriesCompanion(durationSec: Value(35)));
      await repo.setCompleted(first.id, true);
      final d = (await repo.loadSession(id))!, e = d.exercises.single;
      expect(isTimedSet(e.sets.first), isFalse);
      expect(needsReps(e, e.sets.first), isTrue, reason: 'The app asks for the reps, it does not guess');
    });

    test('a new set is a working set, not one more warm-up', () async {
      final id = await repo.startSession();
      await repo.addExerciseWithSets(id, await exercise('Squat'));
      final item = (await repo.loadSession(id))!.exercises.single;
      await repo.addSetLike(item.item.id);
      final after = (await repo.loadSession(id))!.exercises.single;
      expect(after.sets, hasLength(item.sets.length + 1));
      expect(after.sets.last.setType, isNot(SetType.warmup));
      expect(after.sets.last.completed, isFalse);
    });
  });

  group('what the dials show', () {
    late SessionDetail d;
    const settings = AppSettings();

    setUp(() async {
      final id = await repo.startSession();
      await repo.addExerciseWithSets(id, await exercise('Squat', equipment: 'Barbell'));
      d = (await repo.loadSession(id))!;
    });

    test('a weight is set once and carries to the sets after it', () async {
      final e = d.exercises.single;
      await repo.updateSet(
        e.sets.first.id,
        const SetEntriesCompanion(load: Value(60), loadUnit: Value('kg'), reps: Value(8)),
      );
      await repo.setCompleted(e.sets.first.id, true);
      final view = (await repo.loadSession(d.session.id))!.exercises.single;
      final shown = shownSets(view, memory: null, draft: const LiveDraft(), settings: settings);
      expect([for (final s in shown) (s.load, s.reps)], [(60.0, 8), (60.0, 8), (60.0, 8)]);
      // The dials and the list never disagree.
      for (final (i, s) in view.sets.indexed) {
        final live = liveSetOf(
          view: view,
          set: s,
          draft: const LiveDraft(),
          memory: null,
          settings: settings,
          library: library,
        );
        expect((live.load, live.reps), (shown[i].load, shown[i].reps));
      }
    });

    test('nothing is invented for a lift with no record', () {
      final e = d.exercises.single;
      for (final s in shownSets(e, memory: null, draft: const LiveDraft(), settings: settings)) {
        expect(s.load, isNull);
        expect(s.reps, isNull);
      }
    });

    test('the clock: ready, a set that fills, a rest that empties', () async {
      final e = d.exercises.single, now = clock().toUtc();
      LiveClock at(SessionDetail d, GuideState g, DateTime t) =>
          liveClock(d, g, next: (e, e.sets.first), guided: true, now: t);
      expect(at(d, const GuideState(), now).label, 'Ready');

      final set = GuideState(phase: GuidePhase.set, setId: e.sets.first.id, startedAt: now);
      final mid = at(d, set, now.add(const Duration(seconds: 20)));
      expect((mid.label, mid.time, mid.part), ('Set 1 of 3', '0:20', 0.5));
      final timed = GuideState(phase: GuidePhase.set, setId: e.sets.first.id, startedAt: now, targetSec: 60);
      final left = at(d, timed, now.add(const Duration(seconds: 15)));
      expect((left.time, left.part), ('0:45', 0.25), reason: 'A timed set counts down');

      await repo.startRest(d.session.id, 90, from: now);
      final r = (await repo.loadSession(d.session.id))!;
      const rest = GuideState(phase: GuidePhase.rest);
      expect(isResting(r, rest, guided: true, now: now), isTrue);
      final a = at(r, rest, now.add(const Duration(seconds: 45)));
      expect((a.label, a.time, a.part), ('Rest', '0:45', 0.5));
      final over = at(r, rest, now.add(const Duration(seconds: 95)));
      expect((over.label, over.time, over.part), ('Ready', '0:00', 0.0));
      expect(
        isResting(r, const GuideState(), guided: false, now: now.add(const Duration(seconds: 95))),
        isFalse,
        reason: 'With the guide off the rest ends by itself',
      );
    });
  });

  group('the screen', () {
    late String id;

    Future<void> open(
      WidgetTester tester, {
      Size size = const Size(390, 844),
      double text = 1,
      bool guide = true,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = text;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      await tester.runAsync(() async {
        final s = SettingsRepository(db);
        await s.setOnboarded();
        await s.setIntroSeen();
        if (!guide) await s.setGuideOn(false);
        id = await repo.startSession();
        await repo.addExerciseWithSets(id, await exercise('Back squat', equipment: 'Barbell', catalogId: 'back-squat'));
        await repo.addExerciseWithSets(id, await exercise('Push-up', equipment: 'Bodyweight', catalogId: 'push-up'));
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            clockProvider.overrideWithValue(clock.call),
            libraryProvider.overrideWith((ref) async => library),
            voicePlayerProvider.overrideWithValue(FakeVoice()),
            lockAlertsProvider.overrideWithValue(FakeAlerts()),
          ],
          child: ReparcApp(router: buildRouter(initialLocation: '/live/$id')),
        ),
      );
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
    }

    /// The clock and the screen move together.
    Future<void> wait(WidgetTester tester, [int ms = 1600]) async {
      for (var t = 0; t < ms; t += 200) {
        clock.advance(const Duration(milliseconds: 200));
        await tester.pump(const Duration(milliseconds: 200));
      }
    }

    Future<void> tap(WidgetTester tester, String text) async {
      await tester.tap(find.text(text).last);
      await wait(tester);
    }

    Future<void> dial(WidgetTester tester, Finder dial, String value) async {
      await tester.tap(dial);
      await wait(tester, 400);
      await tester.enterText(find.byType(TextField), value);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await wait(tester, 800);
    }

    Future<void> close(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 6));
    }

    Color ground(WidgetTester tester) => Theme.of(tester.element(find.byType(LiveStage).last)).scaffoldBackgroundColor;

    testWidgets('a set from the button to the record, and the colour changes with it', (tester) async {
      await open(tester);
      expect(find.text('Back squat'), findsWidgets);
      expect(find.text('Ready'), findsOneWidget);
      final black = ground(tester);
      await tap(tester, 'Start set 1');
      expect(find.text('Set 1 of 3'), findsOneWidget);
      expect(ground(tester), black, reason: 'Black while lifting');

      // Typing on a dial.
      await dial(tester, find.byType(StepDial).first, '62,5');
      await dial(tester, find.byType(StepDial).last, '6');
      expect(find.text('62.5 kg × 6'), findsWidgets);
      expect(find.textContaining('Each side 20 + 1.25'), findsOneWidget);

      await tap(tester, 'Set done');
      final first = (await sets()).firstWhere((s) => s.completed);
      expect((first.load, first.loadUnit, first.reps), (62.5, 'kg', 6));
      expect(first.durationSec, greaterThan(0), reason: 'The measured time of the set');
      expect(find.text('Rest'), findsOneWidget);
      expect(find.text('Start set 2'), findsOneWidget);
      expect(ground(tester), isNot(black), reason: 'Light while resting');
      await close(tester);
    });

    testWidgets('more rest, skip a rest, and correct a finished set', (tester) async {
      await open(tester);
      await dial(tester, find.byType(StepDial).last, '8');
      await tap(tester, 'Start set 1');
      await tap(tester, 'Set done');
      final before = (await repo.loadSession(id))!.session.restTargetSec!;
      await tap(tester, '+15 s');
      expect((await repo.loadSession(id))!.session.restTargetSec, before + 15);
      await tap(tester, 'Start set 2');
      expect(find.text('Set 2 of 3'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel(RegExp('^Set 1, .*Change')));
      await wait(tester, 400);
      expect(find.text('Changing'), findsOneWidget);
      await dial(tester, find.byType(StepDial).last, '9');
      await tap(tester, 'Save set 1');
      expect((await sets()).firstWhere((s) => s.completed).reps, 9);
      expect(find.text('Set done'), findsOneWidget, reason: 'Back to the set that is running');
      await close(tester);
    });

    testWidgets('a set with no reps asks for them while you rest', (tester) async {
      await open(tester);
      await tap(tester, 'Start set 1');
      await tap(tester, 'Set done');
      expect(find.text('Rest'), findsOneWidget);
      expect((await sets()).firstWhere((s) => s.completed).reps, isNull, reason: 'Never a guess, never zero');
      await dial(tester, find.byType(StepDial).last, '7');
      await tap(tester, 'Save set 1');
      expect((await sets()).firstWhere((s) => s.completed).reps, 7);
      expect(find.text('Start set 2'), findsOneWidget);
      await close(tester);
    });

    testWidgets('skip an exercise and take it back; go to another one', (tester) async {
      await open(tester);
      await tap(tester, 'Skip');
      expect(find.text('Back squat skipped'), findsOneWidget);
      expect((await repo.loadSession(id))!.exercises.first.item.skipped, isTrue);
      await tap(tester, 'Undo');
      expect((await repo.loadSession(id))!.exercises.first.item.skipped, isFalse);
      await tap(tester, 'Push-up');
      expect([for (final e in (await repo.loadSession(id))!.exercises) e.exercise.name], ['Push-up', 'Back squat']);
      expect(find.text('Reps'), findsOneWidget);
      expect(find.text('Weight, kg'), findsNothing, reason: 'Push-ups have no weight');
      await close(tester);
    });

    testWidgets('pause and continue', (tester) async {
      await open(tester);
      await tester.tap(find.byTooltip('Pause workout'));
      await wait(tester);
      expect(find.text('Paused'), findsOneWidget);
      await tap(tester, 'Start set 1');
      expect((await repo.loadSession(id))!.session.status, SessionStatus.active, reason: 'The main button goes on');
      expect(find.text('Set 1 of 3'), findsOneWidget);
      await close(tester);
    });

    testWidgets('the last set ends the workout and shows what was done', (tester) async {
      await open(tester);
      for (var i = 0; i < 6; i++) {
        if (i % 3 == 0) await dial(tester, find.byType(StepDial).last, '10');
        await tester.tap(find.textContaining(RegExp('^Start set')).last);
        await wait(tester, 2000);
        await tap(tester, 'Set done');
        await wait(tester);
      }
      await wait(tester, 3000);
      expect((await db.select(db.workoutSessions).get()).single.status, SessionStatus.finished);
      expect(find.text('Done and saved'), findsOneWidget);
      expect(find.text('Sets'), findsOneWidget);
      expect(find.text('Back to Home'), findsOneWidget);
      await tap(tester, 'Back to Home');
      expect(find.byType(LiveSessionScreen), findsNothing);
      await close(tester);
    });

    testWidgets('finish early keeps the sets that were done', (tester) async {
      await open(tester);
      await tap(tester, 'Start set 1');
      await tap(tester, 'Set done');
      await tester.ensureVisible(find.text('Finish early'));
      await tap(tester, 'Finish early');
      expect(find.text('Finish with 1 of 6 sets?'), findsOneWidget);
      await tap(tester, 'Finish and save');
      await wait(tester, 3000);
      final s = (await db.select(db.workoutSessions).get()).single;
      expect(s.status, SessionStatus.finished);
      expect((await sets()).where((s) => s.completed), hasLength(1));
      await close(tester);
    });

    testWidgets('throwing sets away asks twice; an empty workout just closes', (tester) async {
      await open(tester);
      await tap(tester, 'Start set 1');
      await tap(tester, 'Set done');
      await tester.ensureVisible(find.text('Finish early'));
      await tap(tester, 'Finish early');
      await tap(tester, 'Throw it away');
      expect(find.text('Throw this workout away?'), findsOneWidget);
      await tap(tester, 'Cancel');
      expect(await db.select(db.workoutSessions).get(), hasLength(1));
      await tap(tester, 'Finish early');
      await tap(tester, 'Throw it away');
      await tap(tester, 'Delete');
      expect(await db.select(db.workoutSessions).get(), isEmpty);
      await close(tester);

      id = '';
      await open(tester);
      await tester.ensureVisible(find.text('Finish early'));
      await tap(tester, 'Finish early');
      expect(find.text('Leave this workout?'), findsOneWidget);
      await tap(tester, 'Leave');
      expect(await db.select(db.workoutSessions).get(), isEmpty);
      expect(find.text('This workout was deleted'), findsNothing);
      await close(tester);
    });

    testWidgets('the plates of this gym change the bar', (tester) async {
      await open(tester);
      await dial(tester, find.byType(StepDial).first, '70');
      await tap(tester, 'Each side 25');
      expect(find.text('Plates in your gym'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel(RegExp('^25 kg')).last);
      await wait(tester);
      expect(find.text('Each side 20 + 5'), findsWidgets);
      expect(find.byType(LoadedBar), findsNWidgets(2));
      await close(tester);
    });

    testWidgets('without the guide there is one button, and the rest is optional', (tester) async {
      await open(tester, guide: false);
      expect(find.text('Set done'), findsOneWidget);
      await tap(tester, 'Set done');
      expect((await sets()).where((s) => s.completed), hasLength(1));
      expect(find.text('Set done'), findsOneWidget, reason: 'No rest is set');
      await close(tester);
    });

    for (final (size, text) in [
      (const Size(320, 568), 1.0),
      (const Size(360, 740), 2.0),
      (const Size(844, 390), 1.0),
      (const Size(1024, 1366), 1.3),
    ]) {
      testWidgets('nothing overflows at ${size.width.round()} × ${size.height.round()}, text × $text', (tester) async {
        await open(tester, size: size, text: text);
        await tester.tap(find.textContaining('Start set 1'));
        await wait(tester);
        // The dial being typed in stays above the keyboard.
        tester.view.viewInsets = const FakeViewPadding(bottom: 200);
        await wait(tester, 400);
        tester.view.viewInsets = FakeViewPadding.zero;
        await wait(tester, 400);
        await tester.tap(find.text('Set done'));
        await wait(tester);
        expect(tester.takeException(), isNull);
        await close(tester);
      });
    }

    testWidgets('no motion when the phone asks for none', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
        disableAnimations: true,
      );
      await open(tester);
      await tap(tester, 'Start set 1');
      await tester.tap(find.text('Set done'));
      await tester.pump(const Duration(milliseconds: 20));
      await tester.pump(const Duration(milliseconds: 20));
      expect(tester.takeException(), isNull);
      expect(find.text('Rest'), findsOneWidget);
      await close(tester);
    });
  });

  group('the flood', () {
    test('reaches every corner from any point', () {
      const size = Size(300, 600);
      for (final p in [Offset.zero, const Offset(300, 600), const Offset(150, 580), const Offset(-20, 40)]) {
        final r = floodReach(p, size);
        for (final c in [Offset.zero, const Offset(300, 0), const Offset(0, 600), const Offset(300, 600)]) {
          expect((c - p).distance, lessThanOrEqualTo(r + 0.001));
        }
      }
    });

    testWidgets('shows the new screen at once and lets the old picture go', (tester) async {
      Widget at(int id) => MaterialApp(
        home: Flood(
          id: id,
          from: (s) => s.center(Offset.zero),
          child: Center(child: Text('Screen $id')),
        ),
      );
      await tester.pumpWidget(at(1));
      await tester.pumpWidget(at(2));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Screen 2'), findsOneWidget);
      expect(find.text('Screen 1'), findsNothing);
      // Again before the first one is done.
      await tester.pumpWidget(at(3));
      await tester.pumpAndSettle();
      expect(find.text('Screen 3'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
