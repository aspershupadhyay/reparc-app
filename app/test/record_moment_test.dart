import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reparc/core/palette.dart';
import 'package:reparc/core/theme.dart';
import 'package:reparc/data/database.dart';
import 'package:reparc/data/models.dart';
import 'package:reparc/features/workout/live_end.dart';
import 'package:reparc/features/workout/record_moment.dart';

void main() {
  SetEntry set({double? load, int? reps, SetType type = SetType.working, bool done = true}) => SetEntry(
    id: '$load $reps $type',
    sessionExerciseId: 'e',
    position: 0,
    setType: type,
    load: load,
    loadUnit: load == null ? null : 'kg',
    reps: reps,
    completed: done,
    createdAt: DateTime(2026),
    updatedAt: DateTime(2026),
  );

  test('the best set of a lift, in words', () {
    expect(
      bestSetText([
        set(load: 60, reps: 8, type: SetType.warmup),
        set(load: 80, reps: 6),
        set(load: 82.5, reps: 5),
        set(load: 82.5, reps: 6),
        set(load: 90, reps: 1, done: false),
      ]),
      '82.5 kg × 6',
    );
    expect(bestSetText([set(reps: 12), set(reps: 15)]), '15 reps');
    expect(bestSetText([]), '—');
    expect(bestLine((name: 'Bench press', text: '82.5 kg × 6')), 'New best: Bench press 82.5 kg × 6');
  });

  testWidgets('the card shows only the lifts, nothing else about the person', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Palette.light),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showBestCard(context, [
              (name: 'Bench press', text: '82.5 kg × 6'),
              (name: 'Back squat', text: '110 kg × 5'),
            ]),
            child: const Text('go'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    expect(find.text('2 new bests'), findsOneWidget);
    expect(find.text('82.5 kg × 6'), findsOneWidget);
    expect(find.text('Back squat'), findsOneWidget);
    expect(find.text('Share picture'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
