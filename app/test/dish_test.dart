import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reparc/core/palette.dart';
import 'package:reparc/core/theme.dart';
import 'package:reparc/features/meal/dish.dart';

DishFood food(int i, {double? kcal = 150, bool planned = false}) =>
    DishFood(id: 'f$i', name: 'Food $i', art: 'roti', kcal: kcal, planned: planned);

void main() {
  group('the plate settles', () {
    List<DishNode> settled(List<DishFood> foods) {
      final nodes = dishNodes(foods);
      restDish(nodes);
      return nodes;
    }

    for (final n in [1, 2, 3, 4, 6, 9, 14, 24]) {
      test('$n foods lie on the plate and next to each other', () {
        final random = math.Random(n);
        var pressed = 0;
        for (var round = 0; round < 100; round++) {
          final nodes = settled([for (var i = 0; i < n; i++) food(i, kcal: 5.0 + random.nextInt(900))]);
          var worst = 0.0;
          for (final (i, a) in nodes.indexed) {
            expect(math.sqrt(a.x * a.x + a.y * a.y) + a.r, lessThanOrEqualTo(dishWell + 0.01), reason: 'off the plate');
            for (final b in nodes.skip(i + 1)) {
              final over = a.r + b.r - math.sqrt(math.pow(a.x - b.x, 2) + math.pow(a.y - b.y, 2));
              worst = math.max(worst, over);
              // A crammed plate can jam. Each food must still show and take a tap.
              expect(over, lessThan(math.min(a.r, b.r) / 2), reason: '$n foods, round $round');
            }
          }
          if (worst > 1) pressed++;
        }
        expect(pressed, lessThan(n <= 4 ? 1 : 15), reason: 'plates out of 100 where foods overlap by more than a hair');
      });
    }

    test('a bigger meal is drawn bigger, and unknown energy is not drawn as nothing', () {
      final [small, big, unknown] = dishNodes([food(0, kcal: 40), food(1, kcal: 500), food(2, kcal: null)]);
      expect(big.r, greaterThan(small.r));
      expect(unknown.r, greaterThan(small.r));
    });

    test('a food in the hand stays there and pushes the others', () {
      final nodes = settled([food(0), food(1)]);
      final held = nodes[0]..x = nodes[1].x;
      held.y = nodes[1].y + 4;
      final (x, y) = (held.x, held.y);
      settleDish(nodes, held);
      expect((held.x, held.y), (x, y));
      expect((Offset(nodes[1].x, nodes[1].y) - Offset(x, y)).distance, greaterThan(20));
    });
  });

  group('the plate in the hand', () {
    final tapped = <String>[], off = <String>[];
    setUp(() {
      tapped.clear();
      off.clear();
    });

    Future<void> pump(WidgetTester tester, List<DishFood> foods, {bool still = false}) => tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(disableAnimations: still),
        child: MaterialApp(
          theme: buildTheme(Palette.light),
          home: Scaffold(
            body: ListView(
              children: [
                Dish(
                  foods: foods,
                  fill: 0.4,
                  onTap: (f) => tapped.add(f.id),
                  onOff: (f) => off.add(f.id),
                  empty: 'Your plate is empty',
                ),
                const SizedBox(height: 900),
              ],
            ),
          ),
        ),
      ),
    );

    Offset middle(WidgetTester tester) => tester.getCenter(find.byType(Dish));

    testWidgets('a tap opens the food, and a tap on the empty plate does nothing', (tester) async {
      await pump(tester, [food(0)]);
      await tester.tapAt(middle(tester));
      expect(tapped, ['f0']);
      await tester.tapAt(middle(tester) + const Offset(120, 0));
      expect(tapped, ['f0']);
    });

    testWidgets('a food pulled off the plate is removed; a small push is not', (tester) async {
      await pump(tester, [food(0)]);
      await tester.dragFrom(middle(tester), const Offset(60, 0));
      await tester.pumpAndSettle();
      expect(off, isEmpty);
      // It rolled back to the middle.
      await tester.tapAt(middle(tester));
      expect(tapped, ['f0']);
      await tester.dragFrom(middle(tester), const Offset(0, 172));
      await tester.pumpAndSettle();
      expect(off, ['f0']);
      expect(tester.widget<ListView>(find.byType(ListView)).controller?.offset ?? 0, 0);
    });

    testWidgets('a drag beside the food scrolls the page', (tester) async {
      await pump(tester, [food(0)]);
      final before = middle(tester);
      await tester.dragFrom(before + const Offset(120, 0), const Offset(0, -150));
      await tester.pumpAndSettle();
      expect(middle(tester).dy, lessThan(before.dy - 80));
      expect(off, isEmpty);
    });

    for (final still in [false, true]) {
      testWidgets('a new food comes to rest${still ? ' at once with reduced motion' : ''}', (tester) async {
        await pump(tester, [food(0)], still: still);
        await pump(tester, [food(0), food(1)], still: still);
        await tester.pumpAndSettle(
          const Duration(milliseconds: 16),
          EnginePhase.sendSemanticsUpdate,
          const Duration(seconds: 8),
        );
        expect(tester.takeException(), isNull);
        expect(tester.binding.hasScheduledFrame, isFalse, reason: 'The plate stops drawing when it lies still');
      });
    }

    for (final n in [6, 9, 14, 24]) {
      testWidgets('a plate with $n foods stops moving, so the phone can rest', (tester) async {
        final random = math.Random(n);
        for (var round = 0; round < 4; round++) {
          final foods = [for (var i = 0; i < n; i++) food(i, kcal: 5.0 + random.nextInt(900))];
          await pump(tester, foods.sublist(1));
          await pump(tester, foods);
          var frames = 0;
          while (tester.binding.hasScheduledFrame && frames < 600) {
            await tester.pump(const Duration(milliseconds: 16));
            frames++;
          }
          expect(frames, lessThan(300), reason: 'round $round: still moving after five seconds');
          await tester.pumpWidget(const SizedBox());
        }
      });
    }

    testWidgets('a fast flick from the edge of a small food still pulls it off', (tester) async {
      await pump(tester, [food(0, kcal: 5)]);
      final g = await tester.startGesture(middle(tester) + const Offset(20, 0));
      await g.moveBy(const Offset(170, 0));
      await g.up();
      await tester.pumpAndSettle();
      expect(off, ['f0']);
    });

    testWidgets('a screen reader hears each food and can open it', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, [food(0), food(1, kcal: null, planned: true)]);
      final a = find.semantics.byLabel('Food 0, 150 kcal'), b = find.semantics.byLabel('Food 1, planned');
      expect(a, findsOne);
      expect(b, findsOne);
      tester.semantics.tap(b);
      expect(tapped, ['f1']);
      await pump(tester, const []);
      expect(find.text('Your plate is empty'), findsOneWidget);
      handle.dispose();
    });
  });
}
