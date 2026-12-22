import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reparc/core/chalk.dart';
import 'package:reparc/core/dial.dart';
import 'package:reparc/data/database.dart';
import 'package:reparc/data/models.dart';
import 'package:reparc/domain/plates.dart';
import 'package:reparc/domain/strength.dart';
import 'package:reparc/features/analytics/parts.dart';
import 'package:reparc/features/workout/loaded_bar.dart';
import 'package:reparc/features/workout/plate_coin.dart';
import 'package:reparc/features/workout/session_detail_screen.dart';

import 'pump_app.dart';

/// The recap of a workout, and the two calculators.
void main() {
  final app = TestApp(weeks: 3)..install();

  test('a line of sets: weight and reps, seconds, minutes, and no warm-ups', () {
    final at = DateTime.utc(2026);
    SetEntry set({double? load, int? reps, int? sec, SetType type = SetType.working, bool done = true}) => SetEntry(
      id: '$load$reps$sec$type',
      createdAt: at,
      updatedAt: at,
      sessionExerciseId: 'x',
      position: 0,
      setType: type,
      reps: reps,
      load: load,
      durationSec: sec,
      completed: done,
    );
    expect(setsText([set(load: 62.5, reps: 10), set(load: 62.5, reps: 9)]), '62.5 × 10,  62.5 × 9');
    expect(setsText([set(reps: 12), set(load: 0, reps: 10)]), '12,  10');
    expect(setsText([set(sec: 45), set(sec: 90)]), '45 s,  1:30');
    final warm = set(load: 20, reps: 10, type: SetType.warmup);
    expect(setsText([warm, set(load: 60, reps: 8)]), '60 × 8');
    expect(setsText([warm]), '20 × 10', reason: 'Nothing else was done');
    expect(setsText([set(load: 60, reps: 8, done: false)]), '');
    expect(setsText([warm, set(load: 60, reps: 8, done: false)]), '20 × 10', reason: 'The working set was not done');
  });

  group('a finished workout', () {
    String at() => '/workout/session/s6';

    testWidgets('the facts, the muscles, every exercise, and the new bests', (tester) async {
      await app.pump(tester, at, still: true);
      final d = (await app.read(tester, () => app.workouts.loadSession('s6')))!;
      final work = [
        for (final r in recordsOf(d))
          if (r.set.setType != SetType.warmup) r,
      ];
      final facts = tester.widget<FactRow>(find.byType(FactRow)).facts;
      final minutes = d.session.endedAt!.difference(d.session.startedAt).inMinutes;
      final kg = work.fold(0.0, (a, r) => a + (r.set.load ?? 0) * (r.set.reps ?? 0));
      expect([for (final f in facts) f.label], ['Minutes', 'Sets', 'kg lifted']);
      expect([for (final f in facts.take(2)) f.value], ['$minutes', '${work.length}']);
      expect(double.parse(facts.last.value.replaceAll(RegExp('[^0-9.]'), '')), closeTo(kg, 1));
      expect(app.titles(tester).take(4), [for (final e in d.exercises) e.exercise.name]);
      for (final e in d.exercises) {
        expect(app.inRow(e.exercise.name, setsText(e.sets)), findsOneWidget);
      }
      expect(app.inRow('Bench press', 'New best'), findsOneWidget);

      await app.tap(tester, app.row('Lateral raise'));
      expect(find.text('Next time'), findsOneWidget);
      await app.unmount(tester);
    });

    testWidgets('the first workout with a lift is not a new best', (tester) async {
      await app.pump(tester, () => '/workout/session/s0');
      expect(find.text('Bench press'), findsOneWidget);
      expect(find.text('New best'), findsNothing);
      await app.unmount(tester);
    });

    testWidgets('body weight only: reps in place of kilograms', (tester) async {
      late String id;
      await app.pump(
        tester,
        () => '/workout/session/$id',
        filled: false,
        before: () async {
          final ex = await app.workouts.ensureCatalogExercise(catalogId: 'push-up', name: 'Push-up');
          id = await app.workouts.startSession();
          final item = await app.workouts.addSessionExercise(id, ex);
          for (final n in [12, 10]) {
            final set = await app.workouts.addSet(item);
            await app.workouts.updateSet(set, SetEntriesCompanion(reps: Value(n)));
            await app.workouts.setCompleted(set, true);
          }
          await app.workouts.end(id, finished: true);
        },
      );
      final facts = tester.widget<FactRow>(find.byType(FactRow)).facts;
      expect((facts.last.label, facts.last.value), ('Reps', '22'));
      expect(app.inRow('Push-up', '12,  10'), findsOneWidget);
      await app.unmount(tester);
    });

    testWidgets('how hard it felt saves, and nothing saves without an answer', (tester) async {
      await app.pump(tester, at, before: () => app.workouts.setSessionEffort('s6', null));
      Future<int?> effort() async => (await app.read(tester, () => app.workouts.loadSession('s6')))!.session.effort;
      expect(app.inRow('Not rated yet', 'Rate it'), findsOneWidget);
      await app.tap(tester, app.row('Not rated yet'));
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Save')).onPressed, isNull);
      await tester.tapAt(const Offset(195, 40));
      await tester.pumpAndSettle();
      expect(await effort(), isNull);
      await app.tap(tester, app.row('Not rated yet'));
      tester.semantics.increase(find.semantics.byLabel('Effort, 0 to 10'));
      await tester.pumpAndSettle();
      await app.tap(tester, find.widgetWithText(FilledButton, 'Save'));
      expect(await effort(), 0, reason: 'Zero is an answer');
      expect(find.text('0 of 10'), findsOneWidget);
      await app.unmount(tester);
    });

    testWidgets('rename, open the editor, and delete after a question', (tester) async {
      await app.pump(tester, at);
      await app.menu(tester, 'Workout options', 'Rename');
      await app.answer(tester, 'Heavy push');
      expect(find.text('Heavy push'), findsWidgets);
      await app.menu(tester, 'Workout options', 'Edit sets and note');
      await tester.enterText(find.widgetWithText(TextField, 'Add a note about this workout'), 'Slept badly');
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Slept badly'), findsOneWidget);
      await app.menu(tester, 'Workout options', 'Delete workout');
      await app.tap(tester, find.text('Cancel'));
      expect(await app.read(tester, () => app.workouts.loadSession('s6')), isNotNull);
      await app.menu(tester, 'Workout options', 'Delete workout');
      await app.tap(tester, find.widgetWithText(TextButton, 'Delete'));
      expect(await app.read(tester, () => app.workouts.loadSession('s6')), isNull);
      await app.unmount(tester);
    });
  });

  group('the plate calculator', () {
    BarLoad load(WidgetTester tester) => tester.widget<LoadedBar>(find.byType(LoadedBar)).load!;
    StepDial dial(WidgetTester tester) => tester.widget<StepDial>(find.byType(StepDial));
    Future<void> total(WidgetTester tester, double v) async {
      dial(tester).onSettled(v);
      await tester.pumpAndSettle();
    }

    testWidgets('the plates for a weight, on the bar and in words', (tester) async {
      await app.pump(tester, () => '/workout/calculator', filled: false);
      expect(dial(tester).value, 60);
      expect(load(tester).perSide, [20]);
      await total(tester, 102.5);
      expect(load(tester).perSide, [25, 15, 1.25]);
      expect(find.text(barText(load(tester), 'kg')), findsOneWidget);
      await total(tester, 20);
      expect(find.text('Empty bar, 20 kg'), findsOneWidget);
      await total(tester, 61);
      expect(find.textContaining('1 kg short'), findsOneWidget, reason: 'A weight the plates cannot make');
      await app.unmount(tester);
    });

    testWidgets('another bar, or a plate that is gone, changes the answer', (tester) async {
      await app.pump(tester, () => '/workout/calculator', filled: false);
      await total(tester, 60);
      await app.tap(tester, find.text('15 kg').first);
      expect((load(tester).bar, dial(tester).min), (15, 15));
      expect(load(tester).total, 60);
      await total(tester, 65);
      expect(load(tester).perSide, [25]);
      await app.tap(tester, find.byWidgetPredicate((w) => w is PlateCoin && w.weight == 25));
      expect(load(tester).perSide, isNot(contains(25)));
      expect(load(tester).total, 65);
      await app.unmount(tester);
    });

    testWidgets('a weight under a heavier bar goes up to the bar', (tester) async {
      await app.pump(tester, () => '/workout/calculator', filled: false);
      await app.tap(tester, find.text('15 kg').first);
      await total(tester, 15);
      await app.tap(tester, find.text('20 kg').first);
      expect((dial(tester).value, load(tester).underBar), (20, false));
      await app.unmount(tester);
    });

    testWidgets('pounds start at 135', (tester) async {
      await app.pump(tester, () => '/workout/calculator', filled: false, before: () => app.settings.setLoadUnit('lb'));
      expect(dial(tester).value, 135);
      expect(load(tester).perSide, [45]);
      expect(dial(tester).label, 'Total, lb');
      await app.unmount(tester);
    });
  });

  group('the weight from a set', () {
    StepDial dial(WidgetTester tester, String label) =>
        tester.widget<StepDial>(find.byWidgetPredicate((w) => w is StepDial && w.label == label));

    testWidgets('one set gives the max and the weight for any reps', (tester) async {
      await app.pump(tester, () => '/workout/calculator', filled: false);
      await app.tap(tester, app.row('From a set you did'));
      expect(tester.widget<BigNumber>(find.byType(BigNumber)).value, '75.2');
      expect(app.inRow('8 times', '60 kg'), findsOneWidget, reason: 'The set itself');
      expect(app.inRow('10 times', '55 kg'), findsOneWidget, reason: 'Never rounded up');
      expect(app.inRow('Once', '75 kg'), findsOneWidget);
      expect(app.inRow('Once', '100% of your max'), findsOneWidget);
      final weights = [
        for (final r in tester.widgetList<LineRow>(find.byType(LineRow))) double.parse(r.value!.split(' ').first),
      ];
      expect(weights, [...weights]..sort((a, b) => b.compareTo(a)), reason: 'More reps, less weight');

      await app.tap(tester, find.text('2').last);
      final max = estimateOneRepMax(60, 8, rir: 2)!;
      expect(double.parse(tester.widget<BigNumber>(find.byType(BigNumber)).value), closeTo(max, 0.05));
      expect(find.text('Estimated max for one rep'), findsOneWidget);
      dial(tester, 'Reps').onSettled(12);
      await tester.pumpAndSettle();
      expect(find.textContaining('Over 10 reps it is a rough guess'), findsOneWidget);
      await app.unmount(tester);
    });

    testWidgets('one rep is the max; twenty and four left still work', (tester) async {
      await app.pump(tester, () => '/workout/calculator/max', filled: false);
      dial(tester, 'Reps').onSettled(1);
      dial(tester, 'Weight, kg').onSettled(100);
      await tester.pumpAndSettle();
      expect(tester.widget<BigNumber>(find.byType(BigNumber)).value, '100');
      dial(tester, 'Reps').onSettled(20);
      await tester.pumpAndSettle();
      await app.tap(tester, find.text('4').last);
      expect(tester.takeException(), isNull);
      expect(double.parse(tester.widget<BigNumber>(find.byType(BigNumber)).value), greaterThan(100));
      await app.unmount(tester);
    });
  });

  testWidgets('the recap and both calculators fit at large text on a small phone', (tester) async {
    for (final (i, at) in ['/workout/session/s6', '/workout/calculator', '/workout/calculator/max'].indexed) {
      await app.pump(tester, () => at, size: const Size(320, 640), text: 2, filled: i == 0);
      final list = tester.state<ScrollableState>(find.byType(Scrollable).first).position;
      for (var y = 0.0; y < list.maxScrollExtent; y += 500) {
        list.jumpTo(y);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$at at $y');
      }
      await app.unmount(tester);
    }
  });
}
