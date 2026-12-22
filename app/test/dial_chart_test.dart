import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reparc/core/charts.dart';
import 'package:reparc/core/dial.dart';
import 'package:reparc/core/palette.dart';
import 'package:reparc/core/theme.dart';

final _theme = buildTheme(Palette.light);

/// The two parts a finger moves along: the dial that sets a number, and the
/// chart that reads one.
void main() {
  Future<void> pump(
    WidgetTester tester,
    Widget child, {
    double text = 1,
    bool still = false,
    double width = 390,
  }) async {
    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    if (still) {
      tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
        disableAnimations: true,
      );
      addTearDown(tester.platformDispatcher.clearAllTestValues);
    }
    await tester.pumpWidget(
      MaterialApp(
        theme: _theme,
        home: MediaQuery.withClampedTextScaling(
          minScaleFactor: text,
          maxScaleFactor: text,
          child: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(width: width, child: child),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('StepDial', () {
    late List<double> passed, rested;
    double? value;

    /// A dial whose parent keeps what it is told.
    Widget dial({
      double? from,
      double start = 60,
      List<double>? stops,
      double? min,
      double? max,
      double round = 0.01,
      double? Function(String)? parse,
      VoidCallback? onType,
    }) {
      passed = [];
      rested = [];
      value = from;
      final all = stops ?? stopsBetween(20, 100, 2.5);
      return StatefulBuilder(
        builder: (context, set) => StepDial(
          label: 'Weight, kg',
          value: value,
          stops: all,
          start: start,
          format: (v) => v == v.roundToDouble() ? '${v.round()}' : '$v',
          speak: (v) => '$v kilograms',
          min: min,
          max: max,
          round: round,
          parse: parse,
          onType: onType,
          onChanged: (v) => set(() {
            value = v;
            passed.add(v);
          }),
          onSettled: (v) => rested.add(v),
        ),
      );
    }

    final f = find.byType(StepDial);
    SemanticsNode node(WidgetTester tester) => tester.getSemantics(f);

    /// Turns the dial [stops] stops, and rests before the finger lifts.
    Future<void> turn(WidgetTester tester, double stops) async {
      final g = await tester.startGesture(tester.getCenter(f));
      await g.moveBy(Offset(-20 * stops.sign, 0));
      await g.moveBy(Offset(-78 * stops, 0), timeStamp: const Duration(seconds: 1));
      await tester.pump();
      await g.up(timeStamp: const Duration(seconds: 3));
      await tester.pumpAndSettle();
    }

    Future<void> type(WidgetTester tester, String text) async {
      await tester.tapAt(tester.getCenter(f));
      await tester.pump();
      await tester.enterText(find.byType(TextField), text);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
    }

    testWidgets('a turn passes every stop between, and rests on one', (tester) async {
      await pump(tester, dial(from: 60));
      await turn(tester, 2);
      expect(value, 65);
      expect(rested, [65]);
      await turn(tester, -3.3);
      expect(value, 57.5, reason: 'It rests on the nearest stop');
      expect(rested, [65, 57.5]);
    });

    testWidgets('a flick runs on, and never past the last stop', (tester) async {
      await pump(tester, dial(from: 60));
      await tester.flingFrom(tester.getCenter(f), const Offset(-120, 0), 1500);
      await tester.pumpAndSettle();
      expect(value, greaterThan(62.5));
      for (var i = 0; i < 6; i++) {
        await tester.flingFrom(tester.getCenter(f), const Offset(-180, 0), 6000);
        await tester.pumpAndSettle();
      }
      expect(value, 100);
      expect(rested.last, 100);
      for (var i = 0; i < 8; i++) {
        await tester.flingFrom(tester.getCenter(f), const Offset(180, 0), 6000);
        await tester.pumpAndSettle();
      }
      expect(value, 20);
    });

    testWidgets('a tap beside the middle steps by one', (tester) async {
      await pump(tester, dial(from: 60));
      await tester.tapAt(tester.getCenter(f) + const Offset(80, 0));
      await tester.pumpAndSettle();
      expect(rested, [62.5]);
      await tester.tapAt(tester.getCenter(f) - const Offset(80, 0));
      await tester.pumpAndSettle();
      expect(rested, [62.5, 60]);
    });

    testWidgets('a dial without a value shows a dash, and the first touch takes the start', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, dial(start: 60));
      expect(find.text('–'), findsOneWidget);
      expect(node(tester), isSemantics(label: 'Weight, kg', value: 'not set', increasedValue: '60.0 kilograms'));
      await tester.tapAt(tester.getCenter(f) + const Offset(80, 0));
      await tester.pumpAndSettle();
      expect(value, 60);
      expect(rested, [60]);
      expect(find.text('–'), findsNothing);
      handle.dispose();
    });

    testWidgets('a drag from empty starts at the start value', (tester) async {
      await pump(tester, dial(start: 60));
      await turn(tester, 1);
      expect(passed.first, 60);
      expect(value, 62.5);
    });

    testWidgets('typing sets a value between two stops', (tester) async {
      await pump(tester, dial(from: 60));
      await type(tester, '61,3');
      expect(find.byType(TextField), findsNothing);
      expect(value, 61.3);
      expect(rested, [61.3]);
      expect(find.text('61.3'), findsOneWidget);
      // It got a stop of its own between the others.
      await turn(tester, 1);
      expect(value, 62.5);
    });

    testWidgets('typing out of range, or not a number, changes nothing', (tester) async {
      await pump(tester, dial(from: 60, min: 0, max: 500));
      for (final bad in ['501', '-5', 'abc', '', '.']) {
        await type(tester, bad);
        expect(value, 60, reason: '"$bad"');
      }
      expect(rested, isEmpty);
      await type(tester, '500');
      expect(value, 500, reason: 'The limits can be wider than the stops');
      await type(tester, '0');
      expect(value, 0);
    });

    testWidgets('without limits, the first and the last stop are the limits', (tester) async {
      await pump(tester, dial(from: 60));
      await type(tester, '100.5');
      expect(value, 60);
      await type(tester, '100');
      expect(value, 100);
    });

    testWidgets('a typed number is rounded, and its own reader can read it', (tester) async {
      await pump(tester, dial(from: 60, round: 0.5));
      await type(tester, '61.7');
      expect(value, 61.5);
      await pump(tester, const SizedBox());
      // Feet and inches, for example: 5'10 is 70.
      await pump(
        tester,
        dial(
          from: 66,
          stops: stopsBetween(48, 96, 1),
          round: 1,
          parse: (s) {
            final m = RegExp(r"^(\d)'(\d+)$").firstMatch(s);
            return m == null ? null : int.parse(m[1]!) * 12.0 + int.parse(m[2]!);
          },
        ),
      );
      await type(tester, "5'10");
      expect(value, 70);
      await type(tester, '70');
      expect(value, 70);
    });

    testWidgets('a tap outside takes what was typed', (tester) async {
      await pump(
        tester,
        Column(
          children: [
            dial(from: 60),
            const SizedBox(height: 300, child: Text('Outside')),
          ],
        ),
      );
      await tester.tapAt(tester.getCenter(f));
      await tester.pump();
      await tester.enterText(find.byType(TextField), '70');
      await tester.tap(find.text('Outside'));
      await tester.pumpAndSettle();
      expect(value, 70);
    });

    testWidgets('a parent can take the typing over', (tester) async {
      var asked = 0;
      await pump(tester, dial(from: 60, onType: () => asked++));
      await tester.tapAt(tester.getCenter(f));
      await tester.pumpAndSettle();
      expect(asked, 1);
      expect(find.byType(TextField), findsNothing);
    });

    testWidgets('a screen reader hears the value and steps it, and stops at the ends', (tester) async {
      final handle = tester.ensureSemantics();
      for (final still in [false, true]) {
        await pump(tester, dial(from: 97.5), still: still);
        expect(
          node(tester),
          isSemantics(
            label: 'Weight, kg',
            value: '97.5 kilograms',
            increasedValue: '100.0 kilograms',
            decreasedValue: '95.0 kilograms',
            hasIncreaseAction: true,
            hasDecreaseAction: true,
            hasTapAction: true,
          ),
        );
        for (var i = 0; i < 3; i++) {
          tester.semantics.increase(find.semantics.byLabel('Weight, kg'));
          await tester.pumpAndSettle();
        }
        expect(value, 100);
        expect(node(tester).increasedValue, '100.0 kilograms');
        tester.semantics.decrease(find.semantics.byLabel('Weight, kg'));
        await tester.pumpAndSettle();
        expect(value, 97.5);
        await tester.pumpWidget(const SizedBox());
      }
      handle.dispose();
    });

    testWidgets('a value from somewhere else moves it', (tester) async {
      Widget at(double v) => StepDial(
        label: 'Reps',
        value: v,
        stops: stopsBetween(1, 30, 1),
        start: 8,
        format: (v) => '${v.round()}',
        speak: (v) => '${v.round()} reps',
        onChanged: (_) => fail('Nobody touched it'),
        onSettled: (_) => fail('Nobody touched it'),
      );
      final handle = tester.ensureSemantics();
      await pump(tester, at(8));
      await pump(tester, at(12));
      expect(node(tester).value, '12 reps');
      handle.dispose();
    });

    testWidgets('large text fits, also while typing', (tester) async {
      await pump(tester, dial(from: 60), text: 2, width: 170);
      expect(tester.takeException(), isNull);
      await tester.tapAt(tester.getCenter(f));
      await tester.pump();
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isNull, reason: 'Closing the page while typing is safe');
    });

    test('stops are exact decimals', () {
      expect(stopsBetween(0, 1, 0.1), [0, 0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 0.8, 0.9, 1]);
      expect(stopsBetween(20, 30, 2.5), [20, 22.5, 25, 27.5, 30]);
      expect(stopsBetween(5, 5, 1), [5]);
    });
  });

  testWidgets('a dial in a sheet gives the number back, or nothing', (tester) async {
    double? got = -1;
    await pump(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () async => got = await showDialSheet(
            context,
            title: 'Weight',
            label: 'kg today',
            value: 80,
            start: 80,
            stops: stopsBetween(30, 200, 0.5),
            unit: 'kg',
          ),
          child: const Text('Open'),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tapAt(tester.getCenter(find.byType(StepDial)) + const Offset(84, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(got, 80.5);
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(195, 20));
    await tester.pumpAndSettle();
    expect(got, isNull);
  });

  group('ReadChart', () {
    DateTime d(int n) => DateTime(2026, 3, n);
    Widget chart(List<ChartPoint> pts, {ChartKind kind = ChartKind.line, String? value = '80', bool trend = false}) =>
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: ReadChart(
            points: pts,
            kind: kind,
            trend: trend,
            format: (v) => v.toStringAsFixed(1),
            day: (d) => 'Day ${d.day}',
            value: value,
            unit: 'kg',
            caption: 'Latest',
          ),
        );
    final drawn = find.descendant(of: find.byType(ReadChart), matching: find.byType(Bleed));
    Finder reads(String s) => find.bySemanticsLabel(s);

    testWidgets('without readings it is a dash and no chart', (tester) async {
      final handle = tester.ensureSemantics();
      for (final kind in ChartKind.values) {
        await pump(tester, chart(const [], kind: kind, value: null));
        expect(reads('– Latest'), findsOneWidget);
        expect(drawn, findsNothing);
        await pump(tester, chart([ChartPoint(d(1), null), ChartPoint(d(2), null)], kind: kind, value: null));
        expect(drawn, findsNothing, reason: 'Days without a value are not zeros');
        expect(tester.takeException(), isNull);
      }
      handle.dispose();
    });

    testWidgets('one reading is a number for a level, and one bar for an amount', (tester) async {
      final one = [ChartPoint(d(1), null), ChartPoint(d(2), 80), ChartPoint(d(3), null)];
      await pump(tester, chart(one));
      expect(drawn, findsNothing);
      await pump(tester, chart(one, kind: ChartKind.bars));
      expect(drawn, findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a finger reads the day under it, and skips days without a value', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(
        tester,
        chart(
          [
            ChartPoint(d(1), 81),
            ChartPoint(d(2), null),
            ChartPoint(d(3), null),
            ChartPoint(d(4), null),
            ChartPoint(d(5), 79, note: 'after a run'),
            ChartPoint(d(6), 78),
          ],
          kind: ChartKind.bars,
        ),
      );
      expect(reads('80 kg Latest'), findsOneWidget);
      final box = tester.getRect(find.descendant(of: drawn, matching: find.byType(CustomPaint)));
      expect(box.width, 390, reason: 'From one screen edge to the other');
      // Six bars between margins of 20.
      double x(int day) => 20 + 350 / 6 * (day - 0.5);
      final g = await tester.startGesture(Offset(x(1), box.center.dy));
      await tester.pump(const Duration(milliseconds: 200));
      expect(reads('81.0 kg Day 1'), findsOneWidget);
      await g.moveTo(Offset(x(2), box.center.dy));
      await tester.pump();
      expect(reads('81.0 kg Day 1'), findsOneWidget, reason: 'Day 2 is empty: the nearest reading stays');
      await g.moveTo(Offset(x(4), box.center.dy));
      await tester.pump();
      expect(reads('79.0 kg Day 5, after a run'), findsOneWidget);
      await g.moveTo(Offset(x(6) + 60, box.center.dy));
      await tester.pump();
      expect(reads('78.0 kg Day 6'), findsOneWidget);
      await g.up();
      await tester.pumpAndSettle();
      expect(reads('80 kg Latest'), findsOneWidget, reason: 'It comes back when the finger leaves');
      handle.dispose();
    });

    testWidgets('a tap reads a day while the finger is down', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, chart([for (var i = 1; i < 9; i++) ChartPoint(d(i), 80.0 + i)]));
      final box = tester.getRect(find.descendant(of: drawn, matching: find.byType(CustomPaint)));
      final g = await tester.startGesture(box.centerLeft + const Offset(24, 0));
      await tester.pump(const Duration(milliseconds: 150));
      expect(reads('81.0 kg Day 1'), findsOneWidget);
      await g.up();
      await tester.pumpAndSettle();
      expect(reads('80 kg Latest'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('new readings under a finger start again without a wrong day', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, chart([for (var i = 1; i < 9; i++) ChartPoint(d(i), 80.0 + i)]));
      final box = tester.getRect(find.descendant(of: drawn, matching: find.byType(CustomPaint)));
      final g = await tester.startGesture(box.centerRight - const Offset(24, 0));
      await tester.pump(const Duration(milliseconds: 150));
      expect(reads('88.0 kg Day 8'), findsOneWidget);
      await pump(tester, chart([ChartPoint(d(1), 70), ChartPoint(d(2), 71)]));
      expect(reads('80 kg Latest'), findsOneWidget);
      await g.up();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      handle.dispose();
    });

    testWidgets('each kind draws equal, tiny, and gappy values', (tester) async {
      final sets = [
        [for (var i = 1; i < 9; i++) ChartPoint(d(i), 80, from: 70)],
        [ChartPoint(d(1), 0, from: 0), ChartPoint(d(2), 0, from: 0)],
        [ChartPoint(d(1), 1e-9, from: 0), ChartPoint(d(2), null), ChartPoint(d(3), 1e6, from: 5)],
        [ChartPoint(d(1), 5, from: 1), ChartPoint(d(1), 6, from: 2)],
      ];
      for (final kind in ChartKind.values) {
        for (final pts in sets) {
          for (final trend in [false, true]) {
            await pump(tester, chart(pts, kind: kind, trend: trend), text: 1.6);
            expect(tester.takeException(), isNull, reason: '$kind $pts');
          }
        }
      }
    });

    test('the curve goes through every reading and never past its neighbours', () {
      final r = math.Random(3);
      for (var n = 1; n < 12; n++) {
        final at = [for (var i = 0; i < n; i++) Offset(i * 20, (r.nextInt(5) * 30).toDouble())];
        final path = curveThrough(at);
        if (n == 1) continue;
        final b = path.getBounds();
        final lo = at.map((o) => o.dy).reduce(math.min), hi = at.map((o) => o.dy).reduce(math.max);
        expect(b.top, greaterThanOrEqualTo(lo - 0.01));
        expect(b.bottom, lessThanOrEqualTo(hi + 0.01));
        final m = path.computeMetrics().single;
        expect(m.getTangentForOffset(0)!.position, at.first);
        expect((m.getTangentForOffset(m.length)!.position - at.last).distance, lessThan(0.01));
      }
    });
  });

  group('MeterRow', () {
    testWidgets('says its label and number, and draws the share', (tester) async {
      final handle = tester.ensureSemantics();
      final bar = find.descendant(of: find.byType(MeterRow), matching: find.byType(CustomPaint));
      for (final (v, w) in [(0.5, 0.5), (3.0, 1.0), (0.001, null), (double.infinity, 1.0)]) {
        await pump(tester, MeterRow(label: 'Chest', value: v, text: '12'));
        expect(reads(tester, 'Chest, 12'), isTrue);
        final box = tester.getSize(bar);
        expect(
          bar,
          paints
            ..rrect(color: Palette.light.track)
            ..rrect(
              color: Palette.light.ink,
              rrect: RRect.fromLTRBR(0, 2, w == null ? 6 : box.width * w, 8, const Radius.circular(3)),
            ),
        );
      }
      for (final v in [0.0, -1.0, double.nan]) {
        await pump(tester, MeterRow(label: 'Chest', value: v, text: '–'));
        expect(bar, paints..rrect(color: Palette.light.track));
        expect(bar, isNot(paints..rrect(color: Palette.light.ink)));
      }
      handle.dispose();
    });

    testWidgets('is a button only when it opens something, and is 44 px high', (tester) async {
      final handle = tester.ensureSemantics();
      var taps = 0;
      await pump(
        tester,
        MeterRow(label: 'Back', value: 0.4, text: '9', semanticLabel: 'Back, 9 sets', onTap: () => taps++),
      );
      expect(tester.getSize(find.byType(MeterRow)).height, greaterThanOrEqualTo(44));
      expect(
        tester.getSemantics(find.bySemanticsLabel('Back, 9 sets')),
        isSemantics(isButton: true, hasTapAction: true),
      );
      await tester.tap(find.byType(MeterRow));
      expect(taps, 1);
      await pump(tester, const MeterRow(label: 'Back', value: 0.4, text: '9'));
      expect(tester.getSemantics(find.bySemanticsLabel('Back, 9')), isSemantics(isButton: false));
      handle.dispose();
    });

    testWidgets('large text puts the bar under the words', (tester) async {
      await pump(
        tester,
        const MeterRow(label: 'Front shoulders', sub: 'A little low', value: 0.4, text: '1,250'),
        text: 1.8,
        width: 260,
      );
      expect(tester.takeException(), isNull);
      final bar = find.descendant(of: find.byType(MeterRow), matching: find.byType(CustomPaint));
      expect(tester.getTopLeft(bar).dy, greaterThan(tester.getBottomLeft(find.text('Front shoulders')).dy));
    });
  });
}

bool reads(WidgetTester tester, String label) => find.bySemanticsLabel(label).evaluate().length == 1;
