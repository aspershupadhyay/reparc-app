import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reparc/core/chalk.dart';
import 'package:reparc/core/icons.dart';
import 'package:reparc/core/palette.dart';
import 'package:reparc/core/spark.dart';
import 'package:reparc/core/svg.dart';
import 'package:reparc/core/theme.dart';
import 'package:reparc/core/widgets.dart';
import 'package:reparc/domain/plates.dart';
import 'package:reparc/features/home/week_bar.dart';
import 'package:reparc/features/workout/plate_coin.dart';

final _themes = {
  for (final p in [Palette.light, Palette.dark]) p: buildTheme(p),
};

/// The parts every page is built from.
void main() {
  setUpAll(() async {
    final font = File('assets/fonts/Inter-Variable.ttf').readAsBytesSync();
    await (FontLoader('Inter')..addFont(Future.value(ByteData.sublistView(font)))).load();
  });

  /// Puts [child] at the top left of a phone screen, [width] wide.
  Future<void> pump(
    WidgetTester tester,
    Widget child, {
    double width = 350,
    double text = 1,
    bool still = false,
    Palette look = Palette.light,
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
        theme: _themes[look],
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
  }

  group('Balanced', () {
    const texts = [
      'Workout',
      'How do you want to look and feel',
      'Your bar is ready for the first day',
      'Minutes that count for your heart, from runs, rides, and workouts',
      'Dumbbell Romanian deadlift',
      'Unterarmmuskulaturtraining mit Langhantel',
    ];

    testWidgets('keeps the lines, breaks no word, and never gets wider', (tester) async {
      const plain = Key('plain'), even = Key('even');
      for (final width in [180.0, 240.0, 310.0, 350.0]) {
        for (final scale in [1.0, 1.6]) {
          for (final least in [0.5, 0.85]) {
            await pump(
              tester,
              width: width,
              text: scale,
              Builder(
                builder: (context) {
                  final style = Theme.of(context).textTheme.displaySmall;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final (i, t) in texts.indexed) ...[
                        SizedBox(
                          key: ValueKey((plain, i)),
                          child: Text(t, style: style),
                        ),
                        Balanced(
                          key: ValueKey((even, i)),
                          least: least,
                          child: Text(t, style: style),
                        ),
                      ],
                    ],
                  );
                },
              ),
            );
            // Large text runs past the screen. That is this page's fault.
            tester.takeException();
            for (final i in Iterable<int>.generate(texts.length)) {
              final a = tester.getSize(find.byKey(ValueKey((plain, i))));
              final b = tester.getSize(find.byKey(ValueKey((even, i))));
              final why = '"${texts[i]}" at $width, text $scale, least $least';
              expect(b.height, a.height, reason: 'The same number of lines: $why');
              expect(b.width, lessThanOrEqualTo(a.width), reason: why);
              final text = tester.renderObject<RenderParagraph>(
                find.descendant(of: find.byKey(ValueKey((even, i))), matching: find.byType(RichText)),
              );
              final word = text.getMinIntrinsicWidth(double.infinity);
              expect(b.width, greaterThanOrEqualTo(math.min(word, width) - 0.01), reason: 'No broken word: $why');
            }
          }
        }
      }
    });

    testWidgets('leaves no word alone on the last line', (tester) async {
      double last(Key k) {
        final p = tester.renderObject<RenderParagraph>(
          find.descendant(of: find.byKey(k), matching: find.byType(RichText)),
        );
        final boxes = p.getBoxesForSelection(TextSelection(baseOffset: 0, extentOffset: p.text.toPlainText().length));
        final low = boxes.map((b) => b.top).reduce(math.max);
        final line = boxes.where((b) => b.top == low);
        return line.map((b) => b.right).reduce(math.max) - line.map((b) => b.left).reduce(math.min);
      }

      const a = Key('a'), b = Key('b');
      Widget title() => Builder(
        builder: (context) => Text('What do you want to train for', style: Theme.of(context).textTheme.displaySmall),
      );
      await pump(
        tester,
        width: 400,
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(key: a, child: title()),
            Balanced(key: b, child: title()),
          ],
        ),
      );
      expect(last(b), greaterThan(last(a) * 1.3));
    });

    testWidgets('changes with a new width share, and works without a child size', (tester) async {
      final text = 'Minutes that count for your heart. ' * 2;
      Future<double> at(double least) async {
        await pump(
          tester,
          Align(
            alignment: Alignment.topLeft,
            child: Balanced(least: least, child: Text(text)),
          ),
        );
        return tester.getSize(find.byType(Balanced)).width;
      }

      expect(await at(0.99), greaterThanOrEqualTo(0.99 * 350));
      expect(await at(0.5), lessThan(0.99 * 350));
      await pump(tester, const Row(children: [Balanced(child: Text('Free width'))]));
      expect(tester.takeException(), isNull);
    });
  });

  group('SectionTitle', () {
    testWidgets('is a heading, and keeps its place with an action', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(
        tester,
        const Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [SectionTitle('Steps', sub: 'On your phone and watch')],
        ),
      );
      expect(tester.getSemantics(find.text('Steps')), isSemantics(label: 'Steps', isHeader: true));
      final at = tester.getTopLeft(find.text('Steps')), h = tester.getSize(find.byType(SectionTitle)).height;
      await pump(
        tester,
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionTitle(
              'Steps',
              sub: 'On your phone and watch',
              action: IconButton(onPressed: () {}, tooltip: 'How', icon: const Icon(Icons.info)),
            ),
          ],
        ),
      );
      expect(tester.getTopLeft(find.text('Steps')), at);
      expect(tester.getSize(find.byType(SectionTitle)).height, h);
      handle.dispose();
    });

    testWidgets('its action answers a finger above and below the icon', (tester) async {
      var taps = 0;
      await pump(
        tester,
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionTitle(
              'Steps',
              action: IconButton(onPressed: () => taps++, tooltip: 'How', icon: const Icon(Icons.info, size: 18)),
            ),
          ],
        ),
      );
      final icon = tester.getCenter(find.byIcon(Icons.info));
      for (final by in [0.0, -20.0, 16.0]) {
        await tester.tapAt(icon + Offset(0, by));
        await tester.pump();
      }
      expect(taps, 3);
    });

    testWidgets('a long title does not run under the action', (tester) async {
      await pump(
        tester,
        width: 240,
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionTitle(
              'Metres for each heartbeat over the last months',
              action: IconButton(onPressed: () {}, icon: const Icon(Icons.info)),
            ),
          ],
        ),
      );
      final title = tester.getRect(find.textContaining('Metres')), action = tester.getRect(find.byType(IconButton));
      expect(title.right, lessThanOrEqualTo(action.left + 12));
      expect(tester.takeException(), isNull);
    });
  });

  group('TextTabs', () {
    const days = ['Today', 'Training', 'Heart', 'Sleep', 'Food', 'Body', 'Records'];

    Widget tabs(String on, ValueChanged<String> set, {double bleed = 0}) =>
        TextTabs<String>(values: days, selected: on, label: (s) => s, onChanged: set, bleed: bleed);

    testWidgets('a tap chooses, and a screen reader hears which one is on', (tester) async {
      final handle = tester.ensureSemantics(), got = <String>[];
      await pump(tester, tabs('Today', got.add));
      await tester.pumpAndSettle();
      expect(tester.getSemantics(find.text('Today')), isSemantics(label: 'Today', isButton: true, isSelected: true));
      expect(tester.getSemantics(find.text('Heart')), isSemantics(label: 'Heart', isButton: true, isSelected: false));
      await tester.tap(find.text('Heart'));
      tester.semantics.tap(find.semantics.byLabel('Sleep'));
      expect(got, ['Heart', 'Sleep']);
      handle.dispose();
    });

    testWidgets('the line slides under the chosen word, and the word comes into view', (tester) async {
      var on = 'Today';
      late StateSetter set;
      await pump(
        tester,
        width: 260,
        StatefulBuilder(
          builder: (context, s) {
            set = s;
            return tabs(on, (_) {});
          },
        ),
      );
      await tester.pumpAndSettle();
      Rect line() => tester.getRect(
        find.descendant(of: find.byType(TextTabs<String>), matching: find.byType(AnimatedPositioned)).first,
      );
      Rect mark() => tester.getRect(
        find.descendant(of: find.byType(AnimatedPositioned), matching: find.byType(DecoratedBox)).first,
      );
      final from = mark();
      expect(from.left, closeTo(tester.getRect(find.text('Today')).left, 1));
      expect(find.text('Records').hitTestable(), findsNothing);
      set(() => on = 'Records');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(tester.hasRunningAnimations, isTrue);
      await tester.pumpAndSettle();
      expect(find.text('Records').hitTestable(), findsOneWidget);
      expect(mark().left, closeTo(tester.getRect(find.text('Records')).left, 1));
      expect(line().width, closeTo(tester.getRect(find.text('Records')).width, 2));
    });

    testWidgets('a selection past the edge shows from the start, without motion', (tester) async {
      await pump(tester, tabs('Records', (_) {}), width: 260, still: true);
      await tester.pump();
      expect(find.text('Records').hitTestable(), findsOneWidget);
      expect(tester.binding.transientCallbackCount, 0);
    });

    testWidgets('a page opened straight on top does not fail', (tester) async {
      final nav = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Palette.light),
          navigatorKey: nav,
          onGenerateRoute: (_) => null,
          onGenerateInitialRoutes: (_) => [
            MaterialPageRoute<void>(
              builder: (_) => Scaffold(body: SizedBox(width: 200, child: tabs('Records', (_) {}))),
            ),
            MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('Over it'))),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      nav.currentState!.pop();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Today'), findsOneWidget);
    });

    testWidgets('each word is 48 px high to touch', (tester) async {
      await pump(tester, tabs('Today', (_) {}));
      for (final e
          in find.descendant(of: find.byType(TextTabs<String>), matching: find.byType(GestureDetector)).evaluate()) {
        expect(e.size!.height, greaterThanOrEqualTo(48));
      }
    });
  });

  group('PillTabs', () {
    testWidgets('a tap chooses, the thumb slides, and the state is spoken', (tester) async {
      final handle = tester.ensureSemantics();
      var on = 'Week';
      late StateSetter set;
      await pump(
        tester,
        StatefulBuilder(
          builder: (context, s) {
            set = s;
            return PillTabs<String>(
              values: const ['Week', 'Month', 'Year'],
              selected: on,
              label: (v) => v,
              onChanged: (v) => set(() => on = v),
            );
          },
        ),
      );
      Rect thumb() => tester.getRect(find.byType(FractionallySizedBox));
      double x() => tester
          .getRect(find.descendant(of: find.byType(FractionallySizedBox), matching: find.byType(DecoratedBox)))
          .center
          .dx;
      expect(thumb(), isNotNull);
      expect(x(), closeTo(tester.getCenter(find.text('Week')).dx, 2));
      await tester.tap(find.text('Year'));
      await tester.pumpAndSettle();
      expect(on, 'Year');
      expect(x(), closeTo(tester.getCenter(find.text('Year')).dx, 2));
      expect(tester.getSemantics(find.text('Year')), isSemantics(label: 'Year', isButton: true, isSelected: true));
      expect(tester.getSemantics(find.text('Week')), isSemantics(label: 'Week', isButton: true, isSelected: false));
      handle.dispose();
    });

    testWidgets('nothing chosen shows no thumb, and long words shrink instead of being cut', (tester) async {
      await pump(
        tester,
        width: 240,
        text: 1.6,
        PillTabs<String>(
          values: const ['Everything', 'Upper body', 'Lower body'],
          selected: null,
          label: (v) => v,
          onChanged: (_) {},
        ),
      );
      expect(find.byType(FractionallySizedBox), findsNothing);
      expect(tester.takeException(), isNull);
      for (final w in ['Everything', 'Upper body', 'Lower body']) {
        expect(tester.getRect(find.text(w)).width, lessThanOrEqualTo(240 / 3));
      }
    });

    testWidgets('one part alone is fine', (tester) async {
      await pump(tester, PillTabs<int>(values: const [1], selected: 1, label: (v) => '$v', onChanged: (_) {}));
      expect(tester.takeException(), isNull);
      expect(find.byType(FractionallySizedBox), findsOneWidget);
    });
  });

  group('SwapView', () {
    double opacity(WidgetTester tester) => tester
        .widget<FadeTransition>(find.descendant(of: find.byType(SwapView), matching: find.byType(FadeTransition)))
        .opacity
        .value;
    Widget view(String s) => SwapView(child: Text(s, key: ValueKey(s)));

    testWidgets('a new view fades up from 14 px below', (tester) async {
      await pump(tester, view('One'));
      expect(opacity(tester), 1, reason: 'The first one is just there');
      final y = tester.getTopLeft(find.text('One')).dy;
      await pump(tester, view('Two'));
      expect(opacity(tester), 0);
      expect(tester.getTopLeft(find.text('Two')).dy, closeTo(y + 14, 0.01));
      await tester.pumpAndSettle();
      expect(opacity(tester), 1);
      expect(tester.getTopLeft(find.text('Two')).dy, y);
    });

    testWidgets('the same view stays still, and reduced motion swaps at once', (tester) async {
      await pump(tester, view('One'));
      await pump(tester, view('One'));
      expect(opacity(tester), 1);
      await pump(tester, view('Two'), still: true);
      expect(opacity(tester), 1);
      expect(find.text('Two'), findsOneWidget);
    });
  });

  group('SwapSliver', () {
    Widget list(String name, {bool still = false}) => CustomScrollView(
      slivers: [
        SwapSliver(
          key: ValueKey(name),
          still: still,
          sliver: SliverList.list(
            children: [for (var i = 0; i < 40; i++) SizedBox(height: 60, child: Text('$name $i'))],
          ),
        ),
      ],
    );
    double opacity(WidgetTester tester) =>
        tester.widget<SliverFadeTransition>(find.byType(SliverFadeTransition)).opacity.value;

    testWidgets('fades in, can be still, and scrolls as a list does', (tester) async {
      await pump(tester, list('A'));
      expect(opacity(tester), 0);
      await tester.pumpAndSettle();
      expect(opacity(tester), 1);
      expect(find.text('A 39'), findsNothing, reason: 'Rows off the screen are not built');
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -3000));
      await tester.pumpAndSettle();
      expect(find.text('A 39'), findsOneWidget);
      await pump(tester, list('B', still: true));
      expect(opacity(tester), 1);
      await pump(tester, list('C'), still: true);
      expect(opacity(tester), 1);
      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isNull);
    });
  });

  group('drawn icons', () {
    test('each icon parses and stays in its 24 px box', () {
      for (final g in AppGlyph.values) {
        expect(g.paths, isNotEmpty, reason: g.name);
        for (final d in g.paths) {
          final b = svgPath(d).getBounds();
          expect(b.isFinite, isTrue, reason: g.name);
          expect(b.isEmpty && b.width == 0 && b.height == 0, isFalse, reason: g.name);
          expect(b.left >= 0 && b.top >= 0 && b.right <= 24 && b.bottom <= 24, isTrue, reason: '${g.name} $b');
        }
      }
    });

    test('path data: relative and absolute say the same', () {
      for (final (a, b) in [
        ('M2 3L8 9', 'm2 3l6 6'),
        ('M2 3H8V9Z', 'm2 3h6v6z'),
        ('M0 0C1 2 3 4 5 6S9 10 11 12', 'm0 0c1 2 3 4 5 6s4 4 6 6'),
        ('M0 0Q4 8 8 0T16 0', 'm0 0q4 8 8 0t8 0'),
        ('M4 4A2 2 0 0 1 8 4', 'm4 4a2 2 0 0 1 4 0'),
        ('M1 1 5 1 5 5', 'm1 1 4 0 0 4'),
      ]) {
        final x = svgPath(a).getBounds(), y = svgPath(b).getBounds();
        for (final (p, q) in [(x.left, y.left), (x.top, y.top), (x.right, y.right), (x.bottom, y.bottom)]) {
          expect(p, closeTo(q, 1e-3), reason: '$a and $b');
        }
      }
    });

    test('path data: joined numbers, joined arc flags, and exponents', () {
      expect(svgPath('M1.5.5l-.5-.25').getBounds(), const Rect.fromLTRB(1, 0.25, 1.5, 0.5));
      final a = svgPath('M4 4a2 2 0 014 0').getBounds(), b = svgPath('M4 4a2 2 0 0 1 4 0').getBounds();
      expect(a, b);
      expect(svgPath('M1e1 0L2e1 5').getBounds(), const Rect.fromLTRB(10, 0, 20, 5));
      expect(identical(svgPath('M0 0L1 1'), svgPath('M0 0L1 1')), isTrue, reason: 'It is parsed once');
    });

    test('a close goes back to the start of its part', () {
      // After Z the next relative move starts at the first point.
      expect(svgPath('M10 10h4v4z m1 1h2').getBounds(), const Rect.fromLTRB(10, 10, 14, 14));
    });

    test('text that is not a path is refused', () {
      expect(() => svgPath('5 5'), throwsFormatException);
    });

    testWidgets('an icon draws in its colour, part by part, and is silent without a label', (tester) async {
      final handle = tester.ensureSemantics();
      const red = Color(0xFFFF0000);
      await pump(
        tester,
        const Row(
          children: [
            AppIcon(AppGlyph.check, color: red),
            AppIcon(AppGlyph.check, color: red, part: 0.5),
            AppIcon(AppGlyph.check, part: 0),
            AppIcon(AppGlyph.home, size: 40, label: 'Home'),
          ],
        ),
      );
      final icons = find.descendant(of: find.byType(AppIcon), matching: find.byType(CustomPaint));
      expect(icons.at(0), paints..path(color: red, style: PaintingStyle.stroke));
      expect(icons.at(1), paints..path(color: red));
      expect(icons.at(2), paintsNothing);
      expect(tester.getSize(icons.at(3)), const Size.square(40));
      expect(find.bySemanticsLabel('Home'), findsOneWidget);
      handle.dispose();
    });
  });

  group('small pictures', () {
    Finder picture() => find.descendant(of: find.byType(Spark), matching: find.byType(CustomPaint));

    testWidgets('bars: one for each day, the last in ink, a zero still shows', (tester) async {
      await pump(
        tester,
        const Row(
          children: [
            Spark.bars([0, 4, 2]),
          ],
        ),
      );
      final pal = Palette.light;
      expect(
        picture(),
        paints
          ..rrect(
            color: pal.bar,
            rrect: RRect.fromRectAndRadius(const Rect.fromLTWH(0.5, 41, 6, 2), const Radius.circular(2)),
          )
          ..rrect(color: pal.bar)
          ..rrect(color: pal.ink),
      );
    });

    testWidgets('a line ends in a dot, and equal or single values are fine', (tester) async {
      for (final v in [
        [80.0, 79.0, 81.0],
        [80.0, 80.0],
        [80.0],
      ]) {
        await pump(tester, Row(children: [Spark.line(v)]));
        expect(picture(), paints..circle(color: Palette.light.ink));
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('nothing to draw is a dashed line, and none of them speak', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, const Row(children: [Spark.none()]));
      expect(picture(), paints..path(color: Palette.light.inkSoft, style: PaintingStyle.stroke));
      expect(find.descendant(of: find.byType(Spark), matching: find.byType(ExcludeSemantics)), findsOneWidget);
      handle.dispose();
    });

    testWidgets('tally marks say their number and wrap in a narrow place', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, const Column(children: [Tally(47)]), still: true, width: 120);
      expect(find.bySemanticsLabel('47'), findsOneWidget);
      final s = tester.getSize(find.descendant(of: find.byType(Tally), matching: find.byType(CustomPaint)));
      expect(s.width, lessThanOrEqualTo(120));
      expect(s.height, greaterThan(22 * 2), reason: 'Ten groups need more than one row');
      await pump(tester, const Column(children: [Tally(0)]), still: true);
      expect(tester.takeException(), isNull);
      handle.dispose();
    });
  });

  group('the week on a bar', () {
    const week = [
      WeekPlate('Mon', done: true),
      WeekPlate('Today', done: false, now: true),
      WeekPlate('Fri', done: false),
    ];

    testWidgets('says how many are done and keeps its shape', (tester) async {
      final handle = tester.ensureSemantics();
      for (final look in [Palette.light, Palette.dark]) {
        for (final n in [1, 2, 3, 5, 7]) {
          final days = [for (var i = 0; i < n; i++) WeekPlate('Day $i', done: i < 2)];
          await pump(tester, WeekBar(days), width: 390, look: look, text: 1.6);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.bySemanticsLabel('${math.min(n, 2)} of $n workouts done this week'), findsOneWidget);
          expect(tester.getSize(find.byType(WeekBar)).height, closeTo(214, 0.01));
        }
      }
      handle.dispose();
    });

    testWidgets('a plate that is new slides on once, and not with reduced motion', (tester) async {
      await pump(tester, const WeekBar(week), width: 390);
      expect(tester.hasRunningAnimations, isFalse);
      const fresh = [
        WeekPlate('Mon', done: true),
        WeekPlate('Today', done: true, now: true, fresh: true),
        WeekPlate('Fri', done: false),
      ];
      await pump(tester, const WeekBar(fresh), width: 390);
      expect(tester.hasRunningAnimations, isTrue);
      await tester.pumpAndSettle();
      await pump(tester, WeekBar([...fresh]), width: 390);
      expect(tester.hasRunningAnimations, isFalse, reason: 'It played once');
      await tester.pumpWidget(const SizedBox());
      await pump(tester, const WeekBar(fresh), width: 390, still: true);
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('no planned days draws nothing and does not fail', (tester) async {
      await pump(tester, const WeekBar([]), width: 390);
      expect(tester.takeException(), isNull);
    });
  });

  group('the plates of a gym', () {
    testWidgets('each plate is a switch with its weight', (tester) async {
      final handle = tester.ensureSemantics();
      for (final unit in ['kg', 'lb']) {
        final all = plateSets[unit]!, got = <double>[];
        await pump(tester, PlateRack(unit: unit, have: {all.first}, onToggle: got.add));
        await tester.pumpAndSettle();
        for (final (i, w) in all.indexed) {
          final f = find.bySemanticsLabel('${plateText(w)} $unit plates');
          expect(tester.getSemantics(f), isSemantics(isButton: true, hasToggledState: true, isToggled: i == 0));
          await tester.tap(find.byType(PlateCoin).at(i));
          await tester.pumpAndSettle();
        }
        expect(got, all);
      }
      handle.dispose();
    });

    testWidgets('a plate you have is solid, and one you do not have is an outline', (tester) async {
      await pump(
        tester,
        const Row(
          children: [
            SizedBox(width: 88, child: PlateCoin(20, unit: 'kg')),
            SizedBox(width: 88, child: PlateCoin(20, unit: 'kg', on: false)),
          ],
        ),
      );
      Finder coin(int i) => find.descendant(of: find.byType(PlateCoin).at(i), matching: find.byType(CustomPaint));
      expect(coin(0), paints..circle(color: PlateColors.of(20, 'kg'), style: PaintingStyle.fill));
      expect(coin(1), paints..path(style: PaintingStyle.stroke));
      expect(coin(1), isNot(paints..circle()));
    });
  });
}
