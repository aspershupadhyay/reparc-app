import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reparc/core/chalk.dart';
import 'package:reparc/core/charts.dart';
import 'package:reparc/core/palette.dart';
import 'package:reparc/core/theme.dart';
import 'package:reparc/data/database.dart';
import 'package:reparc/data/models.dart';
import 'package:reparc/features/exercises/catalog/model.dart';
import 'package:reparc/features/analytics/parts.dart';
import 'package:reparc/features/exercises/body3d/clay_body.dart';
import 'package:reparc/features/exercises/body3d/clay_model.dart';
import 'package:reparc/features/exercises/library/photo_motion.dart';
import 'package:reparc/features/exercises/muscle_map.dart';
import 'package:reparc/features/exercises/rig/anatomy.dart';

import 'pump_app.dart';

/// Finding an exercise by body, by area, and by name, and the page of one
/// exercise: what was done, what to do next, how, and every set.
void main() {
  final app = TestApp(weeks: 3)..install();
  final lib = TestApp.library;
  setUpAll(() => ClayMesh.use(ByteData.sublistView(File('assets/body/bodies.bin').readAsBytesSync())));

  final field = find.byType(TextField);

  group('the finder', () {
    testWidgets('an area shows its essentials first, then the rest, and only that area', (tester) async {
      await app.pump(tester, () => '/workout/library', filled: false);
      expect(find.text('Search ${lib.moves.length} exercises'), findsOneWidget);
      final muscles = areaMuscles[BodyArea.chest]!;
      final first = [
        for (final m in muscles)
          for (final x in lib.essentialsFor(m))
            if (muscles.contains(x.target)) x.name,
      ];
      expect(first, isNotEmpty);
      final shown = app.titles(tester);
      expect(shown.take(first.length), first);
      expect(shown.toSet().length, shown.length, reason: 'No move is there twice');
      final byName = {for (final m in lib.moves) m.name: m};
      for (final name in shown) {
        expect(muscles, contains(byName[name]!.target), reason: name);
      }

      await app.tap(
        tester,
        find.descendant(of: find.byType(TextTabs<BodyArea>), matching: find.text(BodyArea.back.short)),
      );
      expect(find.widgetWithText(Semantics, BodyArea.back.short), findsWidgets);
      for (final name in app.titles(tester)) {
        expect(areaMuscles[BodyArea.back], contains(byName[name]!.target), reason: name);
      }
      final turned = tester.widget<ClayBody>(find.byType(ClayBody)).yaw;
      await app.tap(tester, find.text('Turn'));
      expect((tester.widget<ClayBody>(find.byType(ClayBody)).yaw - turned).abs(), closeTo(3.1416, 1e-3));
      await app.unmount(tester);
    });

    testWidgets('a tap on the body narrows the list to that muscle', (tester) async {
      await app.pump(tester, () => '/workout/library', filled: false);
      final body = tester.getRect(find.byType(ClayBody));
      // The thigh of the body that faces the user.
      await tester.tapAt(Offset(body.center.dx - 16, body.top + body.height * 0.62));
      await tester.pumpAndSettle();
      final lit = tester.widget<ClayBody>(find.byType(ClayBody)).lit;
      final muscle = lit.entries.where((e) => e.value == 1).single.key;
      expect(muscle.area, isNot(BodyArea.chest));
      expect(find.widgetWithText(Padding, muscle.label), findsWidgets, reason: 'The list says what it shows');
      final byName = {for (final m in lib.moves) m.name: m};
      expect(app.titles(tester), isNotEmpty);
      for (final name in app.titles(tester)) {
        expect(byName[name]!.target, muscle, reason: name);
      }
      await app.unmount(tester);
    });

    testWidgets('links open one area or one muscle', (tester) async {
      await app.pump(tester, () => '/workout/area/${BodyArea.legs.name}', filled: false);
      expect(find.text(BodyArea.legs.short), findsWidgets);
      expect(app.titles(tester), isNotEmpty);
      await app.unmount(tester);
      await app.pump(tester, () => '/workout/muscle/${Muscle.biceps.name}', filled: false);
      expect(find.text('Biceps'), findsWidgets);
      expect(app.titles(tester).first, lib.essentialsFor(Muscle.biceps).first.name);
      await app.unmount(tester);
    });

    testWidgets('search finds shorthand, says when nothing matches, and clears', (tester) async {
      await app.pump(tester, () => '/workout/browse', filled: false);
      expect(find.byType(ClayBody), findsNothing, reason: 'The list is in reach of the keyboard');
      await tester.enterText(field, 'rdl');
      await tester.pumpAndSettle();
      expect(app.titles(tester).first, 'Romanian deadlift');
      await tester.enterText(field, 'zzzz');
      await tester.pumpAndSettle();
      expect(find.text('Nothing matches “zzzz”.'), findsOneWidget);
      expect(find.byType(LineRow), findsNothing);
      expect(find.text('New: zzzz'), findsOneWidget, reason: 'The way on is to make it');
      await tester.enterText(field, '');
      await tester.pumpAndSettle();
      expect(app.titles(tester), isNotEmpty);
      await app.unmount(tester);
    });

    testWidgets('at home leaves out what needs a gym, and the answer stays', (tester) async {
      await app.pump(tester, () => '/workout/library', filled: false);
      await app.tap(tester, find.byTooltip('Where do you train?'));
      await app.tap(tester, app.row('At home'));
      final byName = {for (final m in lib.moves) m.name: m};
      final home = app.titles(tester);
      expect(home, isNotEmpty);
      for (final name in home) {
        expect(byName[name]!.atHome, isTrue, reason: name);
      }
      await tester.enterText(field, 'bench press');
      await tester.pumpAndSettle();
      for (final name in app.titles(tester)) {
        expect(byName[name]!.atHome, isTrue, reason: 'Search follows it too: $name');
      }
      await app.tap(tester, find.byTooltip('Clear'));
      await app.tap(tester, find.byTooltip('Where do you train?'));
      await app.tap(tester, app.row('Anywhere'));
      expect(app.titles(tester).length, greaterThan(home.length));
      await app.unmount(tester);
    });

    testWidgets('a row shows the best set and opens the page', (tester) async {
      await app.pump(tester, () => '/workout/library', still: true);
      expect(app.inRow('Bench press', '73 kg best'), findsOneWidget);
      await app.tap(tester, app.row('Bench press').first);
      expect(find.text('Next time'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(ClayBody), findsOneWidget);
      await app.unmount(tester);
    });

    testWidgets('an exercise of your own is made here, and found by name', (tester) async {
      await app.pump(tester, () => '/workout/browse', filled: false);
      await tester.enterText(field, 'Farm gate lift');
      await tester.pumpAndSettle();
      await app.tap(tester, find.text('New: Farm gate lift'));
      final sheet = find.byType(BottomSheet);
      expect(
        find.descendant(of: sheet, matching: find.text('Farm gate lift')),
        findsOneWidget,
        reason: 'It is filled in',
      );
      await app.tap(tester, find.text('Save exercise'));
      expect(app.titles(tester), ['Farm gate lift']);
      await app.tap(tester, app.row('Farm gate lift'));
      expect(find.text('Next time'), findsOneWidget);
      expect(find.text('How to do it'), findsNothing, reason: 'The app has no guide for it');
      await app.unmount(tester);
    });
  });

  group('an exercise', () {
    testWidgets('never done: no record, the empty bar, the steps, and the muscles', (tester) async {
      await app.pump(tester, () => '/workout/guide/bench-press', filled: false, still: true);
      expect(find.text('Every set'), findsNothing);
      expect(find.byType(ReadChart), findsNothing);
      expect(find.byType(FactRow), findsNothing, reason: 'No zeros for something not done');
      expect(find.textContaining('Your first time. Start with the empty bar'), findsOneWidget);
      expect(find.textContaining('20 kg. The empty bar.', findRichText: true), findsOneWidget);
      expect(find.text('Start a workout with this'), findsOneWidget);
      final def = lib.byCatalogId['bench-press']!.coached!;
      expect(find.text(def.steps.first), findsOneWidget);
      expect(tester.widget<ClayBody>(find.byType(ClayBody)).lit[Muscle.chest], 1);

      await app.tap(tester, find.text('More coaching'));
      for (final part in ['Set up', 'Breathing', 'Think about', 'Avoid', 'Easier', 'Harder', 'A good amount']) {
        expect(find.text(part), findsOneWidget);
      }
      expect(find.text(def.mistakes.first), findsOneWidget);
      await app.unmount(tester);
    });

    testWidgets('done before: the line, the facts, the next weight, and every set', (tester) async {
      await app.pump(tester, () => '/workout/guide/bench-press', still: true);
      expect(find.byType(ReadChart), findsOneWidget);
      expect(tester.widget<ReadChart>(find.byType(ReadChart)).points, hasLength(3));
      final facts = tester.widget<FactRow>(find.byType(FactRow)).facts;
      expect([for (final f in facts) f.value], ['73', '3', '5']);
      expect([for (final f in facts.skip(1)) f.label], ['Workouts', 'Days since']);
      expect(find.textContaining('Your first time'), findsNothing);
      final dates = [for (final r in tester.widgetList<LineRow>(find.byType(LineRow))) r.when].nonNulls;
      expect(dates, ['27 Feb', '20 Feb', '13 Feb'], reason: 'Newest first');
      final newest = tester.widgetList<LineRow>(find.byType(LineRow)).firstWhere((r) => r.when == '27 Feb');
      expect(newest.title, '73 kg');
      expect(newest.value!.split(', '), hasLength(3), reason: 'The warm-up set is not a working set');

      await app.tap(tester, find.byWidget(newest));
      expect(find.text('How hard it felt'), findsOneWidget, reason: 'It opens that workout');
      await app.unmount(tester);
    });

    testWidgets('done once: a number, not a chart with one point', (tester) async {
      await app.pump(tester, () => '/workout/guide/back-squat', still: true);
      // The legs day came twice in these weeks; keep the last one.
      await tester.runAsync(() => app.workouts.deleteSession('s2'));
      await tester.pumpAndSettle();
      expect(find.byType(ReadChart), findsNothing);
      expect(tester.widget<BigNumber>(find.byType(BigNumber)).caption, 'Estimated max for one rep');
      expect(tester.widget<FactRow>(find.byType(FactRow)).facts[1].label, 'Workout');
      await app.unmount(tester);
    });

    testWidgets('body weight counts reps and shows no weight', (tester) async {
      await app.pump(tester, () => '/workout/guide/push-up', still: true);
      final facts = tester.widget<FactRow>(find.byType(FactRow)).facts;
      expect(facts.first.label, 'Most reps');
      expect(find.text('No weight'), findsNWidgets(2));
      expect(find.textContaining('Try one more.'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await app.unmount(tester);
    });

    testWidgets('eight workouts first, and the older ones on request', (tester) async {
      await app.pump(
        tester,
        () => '/workout/guide/bench-press',
        filled: false,
        still: true,
        before: () async {
          final id = await app.workouts.ensureCatalogExercise(catalogId: 'bench-press', name: 'Bench press');
          await app.db.batch((b) {
            for (var i = 0; i < 11; i++) {
              final at = app.now.toUtc().subtract(Duration(days: 2 * i + 1));
              b
                ..insert(
                  app.db.workoutSessions,
                  WorkoutSessionsCompanion.insert(
                    id: 'w$i',
                    name: 'Push',
                    status: SessionStatus.finished,
                    startedAt: at,
                    endedAt: Value(at.add(const Duration(minutes: 40))),
                    utcOffsetMinutes: 0,
                    timeZoneName: 'UTC',
                    createdAt: at,
                    updatedAt: at,
                  ),
                )
                ..insert(
                  app.db.sessionExercises,
                  SessionExercisesCompanion.insert(
                    id: 'e$i',
                    sessionId: 'w$i',
                    exerciseId: id,
                    position: 0,
                    createdAt: at,
                    updatedAt: at,
                  ),
                )
                ..insert(
                  app.db.setEntries,
                  SetEntriesCompanion.insert(
                    id: 't$i',
                    sessionExerciseId: 'e$i',
                    position: 0,
                    setType: SetType.working,
                    createdAt: at,
                    updatedAt: at,
                    reps: const Value(8),
                    load: const Value(60),
                    loadUnit: const Value('kg'),
                    completed: const Value(true),
                  ),
                );
            }
          });
        },
      );
      int shown() => tester.widgetList<LineRow>(find.byType(LineRow)).where((r) => r.when != null).length;
      expect(shown(), 8);
      await app.tap(tester, find.text('Show older'));
      expect(shown(), 11);
      expect(find.text('Show older'), findsNothing);
      await app.unmount(tester);
    });

    testWidgets('one of your own: edit it, then remove it without its sets', (tester) async {
      late String id;
      await app.pump(
        tester,
        () => '/workout/library',
        filled: false,
        before: () async {
          id = await app.workouts.createExercise(name: 'Farm gate lift', equipment: 'Gate', note: 'Low handles');
        },
      );
      await tester.enterText(field, 'farm gate');
      await tester.pumpAndSettle();
      await app.tap(tester, app.row('Farm gate lift'));
      expect(find.text('Gate.'), findsOneWidget);
      expect(find.text('Low handles'), findsOneWidget);

      await app.menu(tester, 'Exercise options', 'Edit');
      await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Farm gate press');
      await app.tap(tester, find.text('Save exercise'));
      expect(find.text('Farm gate press'), findsWidgets);

      await app.menu(tester, 'Exercise options', 'Remove');
      expect(find.text('Remove this exercise?'), findsOneWidget);
      await app.tap(tester, find.text('Cancel'));
      expect((await app.read(tester, () => app.workouts.exercise(id)))!.archived, isFalse);
      await app.menu(tester, 'Exercise options', 'Remove');
      await app.tap(tester, find.widgetWithText(TextButton, 'Remove'));
      expect(app.row('Farm gate press'), findsNothing, reason: 'It goes back to the list, where it is no longer');
      expect((await app.read(tester, () => app.workouts.exercise(id)))!.archived, isTrue);
      await app.unmount(tester);
    });

    testWidgets('a link to nothing says so', (tester) async {
      await app.pump(tester, () => '/workout/guide/no-such-move', filled: false);
      expect(find.text('Exercise not found'), findsOneWidget);
      await app.unmount(tester);
      await app.pump(tester, () => '/workout/exercise/none', filled: false);
      expect(find.text('Exercise not found'), findsOneWidget);
      await app.unmount(tester);
    });

    testWidgets('it starts a workout with this exercise in it', (tester) async {
      await app.pump(tester, () => '/workout/guide/bench-press', filled: false, still: true);
      await tester.tap(find.text('Start a workout with this'));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      final live = await app.read(tester, () async {
        final s = await app.workouts.liveSession();
        return app.workouts.loadSession(s!.id);
      });
      expect(live!.exercises.single.exercise.catalogId, 'bench-press');
      expect(live.exercises.single.sets, isNotEmpty);
      await app.unmount(tester);
    });
  });

  group('the photos of a rep', () {
    final theme = buildTheme(Palette.light);
    Future<void> show(WidgetTester tester) => tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: const Scaffold(
          body: PhotoMotion(photos: ('a.webp', 'b.webp'), name: 'Curl'),
        ),
      ),
    );
    double blend(WidgetTester tester) => tester
        .widget<FadeTransition>(find.descendant(of: find.byType(PhotoMotion), matching: find.byType(FadeTransition)))
        .opacity
        .value;

    testWidgets('go down and back, stop on a tap, and go on from there', (tester) async {
      await show(tester);
      expect((find.text('Pause').evaluate().length, blend(tester)), (1, 0));
      await tester.pump(const Duration(milliseconds: 2600));
      expect(blend(tester), 1, reason: 'It holds the end position');
      await tester.pump(const Duration(milliseconds: 1500));
      final at = blend(tester);
      expect(at, inExclusiveRange(0, 1));
      await tester.tap(find.byType(PhotoMotion));
      await tester.pump();
      expect(find.text('Play'), findsOneWidget);
      final held = blend(tester);
      await tester.pump(const Duration(seconds: 3));
      expect(blend(tester), held);
      await tester.tap(find.text('Play'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(blend(tester), lessThan(held), reason: 'On its way back to the start');
      expect(find.text('Pause'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('stand still with reduced motion, and a tap shows the other position', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
        disableAnimations: true,
      );
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      await show(tester);
      await tester.pumpAndSettle();
      expect(blend(tester), 0);
      await tester.tap(find.text('Other position'));
      await tester.pumpAndSettle();
      expect(blend(tester), 1);
      await tester.tap(find.byType(PhotoMotion));
      await tester.pumpAndSettle();
      expect(blend(tester), 0);
      expect(find.text('Pause'), findsNothing);
    });
  });
}
