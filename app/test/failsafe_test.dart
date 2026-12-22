import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reparc/core/failsafe.dart';
import 'package:reparc/core/palette.dart';
import 'package:reparc/core/theme.dart';

void main() {
  testWidgets('a part that fails says so, and the rest of the page keeps working', (tester) async {
    final before = ErrorWidget.builder;
    ErrorWidget.builder = (_) => const PartFailed();
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Palette.light),
        home: Scaffold(
          body: Column(
            children: [
              Builder(builder: (_) => throw StateError('broken part')),
              TextButton(onPressed: () => taps++, child: const Text('Still here')),
            ],
          ),
        ),
      ),
    );
    ErrorWidget.builder = before;
    expect(tester.takeException(), isStateError);
    expect(find.text('This part did not load. Go back and open it again.'), findsOneWidget);
    await tester.tap(find.text('Still here'));
    expect(taps, 1);
  });

  testWidgets('it needs nothing from the app above it', (tester) async {
    await tester.pumpWidget(const PartFailed());
    expect(tester.takeException(), isNull);
  });
}
