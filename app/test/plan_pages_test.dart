import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reparc/core/chalk.dart';
import 'package:reparc/core/dial.dart';
import 'package:reparc/data/program_repository.dart';
import 'package:reparc/domain/roadmap.dart';
import 'package:reparc/domain/week_plan.dart';

import 'pump_app.dart';

/// The plan pages: which plan is followed, its days, and every change to a
/// day. Each change is checked in the database, not only on the screen.
void main() {
  final app = TestApp()..install();

  Future<SavedProgram> saved(WidgetTester tester, [String? id]) => app.read(
    tester,
    () async => (await app.plans.all()).firstWhere((p) => p.id == (id ?? app.demo.programId)),
  );
  List<String> names(SavedProgram p, int day) => [for (final i in p.plan.days[day].work) i.name];
  String plan() => '/workout/plan/${app.demo.programId}';
  Finder tile(String day) => find.bySemanticsLabel(day);
  Finder inSheet(Finder f) => find.descendant(of: find.byType(BottomSheet), matching: f);

  group('my plans', () {
    testWidgets('the one you follow is first and says so; make an empty one', (tester) async {
      await app.pump(
        tester,
        () => '/workout/plans',
        before: () async {
          await app.plans.create(ProgramPlan(days: [emptyDay(1)]), name: 'Arms');
        },
      );
      final rows = tester.widgetList<LineRow>(find.byType(LineRow)).toList();
      expect(rows.map((r) => r.value), ['Following', null]);
      expect(rows.map((r) => r.sub), ['4 days a week', '1 day a week']);

      await app.tap(tester, find.text('New plan'));
      await app.tap(tester, app.row('Make my own'));
      await app.answer(tester, '  ', confirm: 'Create');
      expect(find.text('Enter a name.'), findsOneWidget, reason: 'A plan needs a name');
      await app.answer(tester, 'Legs', confirm: 'Create');
      expect(find.text('Your own plan'), findsOneWidget);
      expect(app.inRow('Day 1', 'No exercises yet'), findsOneWidget);
      final all = await app.read(tester, app.plans.all);
      expect(all, hasLength(3));
      expect(all.where((p) => p.followed).single.id, app.demo.programId, reason: 'A new plan does not take over');
      await app.unmount(tester);
    });

    testWidgets('the builder comes from the same sheet, and follows what it shows', (tester) async {
      await app.pump(tester, () => '/workout/plans');
      await app.tap(tester, find.text('New plan'));
      await app.tap(tester, app.row('Build one for my goal'));
      await app.tap(tester, find.text('Get stronger'));
      final week = [
        for (final r in tester.widgetList<LineRow>(find.byType(LineRow)))
          if (r.when != null) (r.when, r.title),
      ];
      expect(week, isNotEmpty);
      await app.tap(tester, find.widgetWithText(FilledButton, 'Follow this plan'));
      final now = (await app.read(tester, app.plans.active))!;
      expect(now.plan.goal, RoadmapGoal.strength);
      expect([for (final (i, d) in now.plan.days.indexed) (weekdayShort(now.plan.weekdays[i]), d.name)], week);
      expect((await app.read(tester, app.plans.all)), hasLength(2), reason: 'The old plan stays saved');
      await app.unmount(tester);
    });
  });

  group('a plan', () {
    testWidgets('shows its days with the next one, and follows or stops', (tester) async {
      await app.pump(tester, plan, before: () => app.plans.setNextDay(app.demo.programId, 1));
      final p = await saved(tester);
      for (final (i, d) in p.plan.days.indexed) {
        final row = tester.widgetList<LineRow>(find.byType(LineRow)).where((r) => r.when != null).elementAt(i);
        expect((row.title, row.when), (d.name, weekdayShort(p.plan.weekdays[i])));
        expect((row.value, row.strong), (i == 1 ? 'Next' : null, i == 1));
      }
      expect(find.widgetWithText(FilledButton, 'Follow this plan'), findsNothing);
      await app.menu(tester, 'Plan options', 'Stop following');
      expect((await saved(tester)).followed, isFalse);
      expect(find.text('Next'), findsNothing);
      await app.tap(tester, find.widgetWithText(FilledButton, 'Follow this plan'));
      expect((await saved(tester)).followed, isTrue);
      await app.unmount(tester);
    });

    testWidgets('training days save only when there are enough of them', (tester) async {
      await app.pump(tester, plan);
      final before = (await saved(tester)).plan.weekdays;
      expect(before, hasLength(4));
      await app.tap(tester, tile(weekdayNames[before.first - 1]));
      expect(find.text('Pick 1 more day. It saves when there are 4.'), findsOneWidget);
      expect((await saved(tester)).plan.weekdays, before, reason: 'Not yet');
      final free = [
        for (var d = 1; d <= 7; d++)
          if (!before.contains(d)) d,
      ];
      await app.tap(tester, tile(weekdayNames[free.last - 1]));
      final after = (await saved(tester)).plan.weekdays;
      expect(after, [...before.skip(1), free.last]..sort());
      expect(find.textContaining('It saves when'), findsNothing);
      await app.tap(tester, tile(weekdayNames[free.first - 1]));
      expect(find.text('Take off 1 day. This plan has 4.'), findsOneWidget);
      expect((await saved(tester)).plan.weekdays, after);
      await app.unmount(tester);
    });

    testWidgets('what shows on a day', (tester) async {
      await app.pump(tester, plan);
      for (final (title, of) in <(String, bool Function(ProgramPlan))>[
        ('Warm-up', (p) => p.showWarmup),
        ('Cool-down stretches', (p) => p.showCooldown),
        ('How to progress', (p) => p.showNotes),
      ]) {
        expect(of((await saved(tester)).plan), isTrue);
        await app.tap(tester, find.widgetWithText(SwitchRow, title));
        expect(of((await saved(tester)).plan), isFalse, reason: title);
      }
      await app.tap(tester, find.byType(LineRow).first);
      expect(find.text('Warm-up'), findsNothing);
      expect(find.text('Cool-down'), findsNothing);
      await app.unmount(tester);
    });

    testWidgets('rename, choose the next day, and copy', (tester) async {
      await app.pump(tester, plan);
      await app.menu(tester, 'Plan options', 'Rename');
      await app.answer(tester, 'Spring block');
      expect((await saved(tester)).name, 'Spring block');
      final third = (await saved(tester)).plan.days[2].name;
      await app.menu(tester, 'Plan options', 'Choose the next day');
      await app.tap(tester, find.widgetWithText(PickRow, third).last);
      expect((await saved(tester)).nextDay, 2);
      await app.menu(tester, 'Plan options', 'Copy plan');
      expect(find.text('Spring block (copy)'), findsWidgets, reason: 'It opens the copy');
      final all = await app.read(tester, app.plans.all);
      expect(all, hasLength(2));
      expect(all.first.id, app.demo.programId, reason: 'You still follow the first one');
      await app.unmount(tester);
    });

    testWidgets('deleting asks first, and keeps the workouts', (tester) async {
      await app.pump(tester, () => '/workout/plans');
      final workouts = await app.read(tester, app.workouts.sessionSummaries);
      await app.tap(tester, find.byType(LineRow).first);
      await app.menu(tester, 'Plan options', 'Delete plan');
      expect(find.textContaining('you follow no plan'), findsOneWidget);
      await app.tap(tester, find.text('Cancel'));
      expect(await app.read(tester, app.plans.all), hasLength(1));
      await app.menu(tester, 'Plan options', 'Delete plan');
      await app.tap(tester, find.widgetWithText(TextButton, 'Delete'));
      expect(await app.read(tester, app.plans.all), isEmpty);
      expect((await app.read(tester, app.workouts.sessionSummaries)).length, workouts.length);
      expect(find.byType(LineRow), findsNothing);
      await app.unmount(tester);
    });

    testWidgets('a new day opens empty; seven is the most', (tester) async {
      await app.pump(tester, plan);
      for (var n = 5; n <= 7; n++) {
        await app.tap(tester, find.text('Add a day'));
        expect(find.text('Add exercises in the order you train them.'), findsOneWidget);
        expect(find.text('Start workout'), findsNothing, reason: 'There is nothing to start');
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect((await saved(tester)).plan.days, hasLength(n));
      }
      expect(find.text('Add a day'), findsNothing);
      await app.unmount(tester);
    });
  });

  group('a plan day', () {
    String day(int i) => '${plan()}/day/$i';
    Finder dial(String label) => find.byWidgetPredicate((w) => w is StepDial && w.label == label);
    Future<void> set(WidgetTester tester, String label, double v) async {
      tester.widget<StepDial>(dial(label)).onSettled(v);
      await tester.pumpAndSettle();
    }

    testWidgets('sets, reps, rest, and effort save together, and only with Save', (tester) async {
      await app.pump(tester, () => day(0));
      final first = (await saved(tester)).plan.days[0].work.first;
      await app.tap(tester, app.row(first.name).first);
      await set(tester, 'Sets', 6);
      await tester.tapAt(const Offset(195, 40));
      await tester.pumpAndSettle();
      expect((await saved(tester)).plan.days[0].work.first.sets, first.sets, reason: 'Closed without Save');

      await app.tap(tester, app.row(first.name).first);
      await set(tester, 'Sets', 6);
      await set(tester, 'Rest', 150);
      await set(tester, 'Most reps', 5);
      expect(
        tester.widget<StepDial>(dial('Fewest reps')).value,
        lessThanOrEqualTo(5),
        reason: 'The range stays a range',
      );
      await set(tester, 'Fewest reps', 9);
      expect(tester.widget<StepDial>(dial('Most reps')).value, 9);
      await app.tap(tester, inSheet(find.text('3')).last);
      await app.tap(tester, find.widgetWithText(FilledButton, 'Save'));
      final now = (await saved(tester)).plan.days[0].work.first;
      expect((now.sets, now.restSec, now.repsLow, now.repsHigh, now.rir), (6, 150, 9, 9, 3));
      expect((now.exerciseId, now.kind, now.rampUp), (first.exerciseId, first.kind, first.rampUp));
      expect(app.inRow(first.name, '6 × 9'), findsOneWidget);
      await app.unmount(tester);
    });

    testWidgets('move, remove, and take the removal back', (tester) async {
      await app.pump(tester, () => day(0));
      final before = names(await saved(tester), 0);
      expect(before.length, greaterThan(2));
      await app.tap(tester, app.row(before[1]).first);
      await app.tap(tester, find.text('Move down'));
      expect(names(await saved(tester), 0).take(3), [before[0], before[2], before[1]]);
      await app.tap(tester, app.row(before[1]).first);
      await app.tap(tester, find.text('Move up'));
      expect(names(await saved(tester), 0), before);

      await app.tap(tester, app.row(before[1]).first);
      await app.tap(tester, find.text('Remove'));
      expect(names(await saved(tester), 0), [...before]..removeAt(1));
      expect(find.text('${before[1]} removed'), findsOneWidget);
      await app.tap(tester, find.text('Undo'));
      expect(names(await saved(tester), 0), before);
      await app.unmount(tester);
    });

    testWidgets('Undo keeps a change made after the removal', (tester) async {
      await app.pump(tester, () => day(0));
      final before = names(await saved(tester), 0);
      await app.tap(tester, app.row(before[1]).first);
      await app.tap(tester, find.text('Remove'));
      await app.tap(tester, app.row(before[0]).first);
      await set(tester, 'Sets', 7);
      await app.tap(tester, find.widgetWithText(FilledButton, 'Save'));
      await app.tap(tester, find.text('Undo'));
      final now = await saved(tester);
      expect(names(now, 0), before);
      expect(now.plan.days[0].work.first.sets, 7);
      await app.unmount(tester);
    });

    testWidgets('swap for a close stand-in, and add an exercise after the others', (tester) async {
      await app.pump(tester, () => day(0));
      final first = (await saved(tester)).plan.days[0].work.first;
      final other = alternativesFor(first).firstWhere((a) => a.$1 != first.exerciseId);
      await app.tap(tester, app.row(first.name).first);
      await app.tap(tester, app.row('Swap exercise'));
      await app.tap(tester, app.row(other.$2).last);
      await app.tap(tester, find.widgetWithText(FilledButton, 'Save'));
      final now = (await saved(tester)).plan.days[0].work.first;
      expect((now.exerciseId, now.name, now.sets), (other.$1, other.$2, first.sets));

      await app.tap(tester, find.text('Add exercise'));
      await tester.enterText(inSheet(find.byType(TextField)), 'barbell curl');
      await tester.pumpAndSettle();
      await app.tap(tester, inSheet(app.row('Barbell curl')).first);
      final day0 = (await saved(tester)).plan.days[0];
      expect(day0.work.last.exerciseId, 'barbell-curl');
      expect(day0.items.last.kind, ItemKind.cooldown, reason: 'The cool-down stays last');
      await app.unmount(tester);
    });

    testWidgets('warm-up and cool-down open and close', (tester) async {
      await app.pump(tester, () => day(0));
      final warm = (await saved(tester)).plan.days[0].warmup.first.name;
      expect(find.text(warm), findsNothing);
      await app.tap(tester, find.text('Warm-up'));
      expect(find.text(warm), findsOneWidget);
      await app.tap(tester, find.text('Warm-up'));
      expect(find.text(warm), findsNothing);
      await app.unmount(tester);
    });

    testWidgets('rename and move the day', (tester) async {
      await app.pump(tester, () => day(1));
      await app.menu(tester, 'Day options', 'Rename day');
      await app.answer(tester, 'Heavy pull');
      expect((await saved(tester)).plan.days[1].name, 'Heavy pull');
      await app.menu(tester, 'Day options', 'Move day earlier');
      expect((await saved(tester)).plan.days[0].name, 'Heavy pull');
      expect(find.text('Heavy pull'), findsWidgets, reason: 'The page goes with the day');
      await tester.tap(find.byTooltip('Day options'));
      await tester.pumpAndSettle();
      expect(find.text('Move day earlier'), findsNothing, reason: 'It is the first one');
      await app.unmount(tester);
    });

    testWidgets('removing a day keeps the same next workout', (tester) async {
      await app.pump(tester, plan, before: () => app.plans.setNextDay(app.demo.programId, 2));
      final days = [for (final d in (await saved(tester)).plan.days) d.name];
      Future<void> remove(int i) async {
        await app.tap(tester, find.byType(LineRow).at(i));
        await app.menu(tester, 'Day options', 'Remove day');
        await app.tap(tester, find.widgetWithText(TextButton, 'Remove'));
      }

      await remove(0);
      var now = await saved(tester);
      expect([for (final d in now.plan.days) d.name], days.skip(1));
      expect(now.nextDay, 1, reason: 'The day that was next is one place earlier');
      await remove(2);
      now = await saved(tester);
      expect((now.plan.days.length, now.nextDay), (2, 1), reason: 'A later day changes nothing');
      await remove(1);
      expect((await saved(tester)).nextDay, 0, reason: 'After the last day comes the first');
      await tester.tap(find.byType(LineRow).first);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Day options'));
      await tester.pumpAndSettle();
      expect(find.text('Remove day'), findsNothing, reason: 'A plan keeps one day');
      await app.unmount(tester);
    });

    testWidgets('Start opens the workout with this day', (tester) async {
      await app.pump(tester, () => day(1), still: true);
      final p = await saved(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Start workout'));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      final live = (await app.read(tester, app.workouts.liveSession))!;
      expect((live.programId, live.programDay, live.name), (p.id, 1, p.plan.days[1].name));
      await app.unmount(tester);
    });
  });

  testWidgets('the day sheet of the Workout tab opens the day to change it', (tester) async {
    await app.pump(tester, () => '/workout');
    final p = await saved(tester);
    final open = weekdayShort(p.plan.weekdays.last);
    final row = find.byWidgetPredicate((w) => w is LineRow && w.when == open && w.onTap != null);
    await tester.ensureVisible(row.first);
    await app.tap(tester, row.first);
    expect(inSheet(find.text('Do this one now')), findsOneWidget);
    await app.tap(tester, inSheet(find.text('Change this day')));
    expect(find.byTooltip('Day options'), findsOneWidget);
    await app.unmount(tester);
  });

  testWidgets('no plan page overflows at large text on a small phone', (tester) async {
    for (final at in ['', '/day/0']) {
      await app.pump(tester, () => '${plan()}$at', size: const Size(320, 640), text: 2, filled: at.isEmpty);
      expect(tester.takeException(), isNull, reason: at);
      await app.unmount(tester);
    }
  });
}
