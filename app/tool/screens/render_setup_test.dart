// Walks through first-run setup and takes a picture of every step.
//
// flutter test --update-goldens tool/screens/render_setup_test.dart \
//   --dart-define=SIZE=phone --dart-define=MODE=light
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reparc/app/app.dart';
import 'package:reparc/app/router.dart';
import 'package:reparc/core/clock.dart';
import 'package:reparc/data/providers.dart';
import 'package:reparc/features/exercises/body3d/clay_model.dart';
import 'package:reparc/features/workout/lock_alerts.dart';
import 'package:reparc/health/health_service.dart';

import '../../test/fake_guide.dart';
import '../../test/fake_health.dart';
import '../../test/helpers.dart';

const _size = String.fromEnvironment('SIZE', defaultValue: 'phone');
const _mode = String.fromEnvironment('MODE', defaultValue: 'light');
const _region = String.fromEnvironment('REGION', defaultValue: 'IN');

const _sizes = <String, (Size, double)>{
  'phone': (Size(390, 844), 1),
  'small': (Size(320, 568), 1),
  'large-text': (Size(360, 740), 2),
  'wide': (Size(1024, 1366), 1),
  'low': (Size(844, 390), 1),
};

Future<void> _font(String family, String path) async {
  final loader = FontLoader(family)..addFont(Future.value(ByteData.sublistView(File(path).readAsBytesSync())));
  await loader.load();
}

void main() {
  setUpAll(() async {
    ClayMesh.use(ByteData.sublistView(File('assets/body/bodies.bin').readAsBytesSync()));
    await _font('Inter', 'assets/fonts/Inter-Variable.ttf');
  });

  testWidgets('setup', (tester) async {
    final (size, text) = _sizes[_size]!;
    final db = memoryDb();
    tester.view
      ..physicalSize = size * 2
      ..devicePixelRatio = 2;
    tester.platformDispatcher
      ..textScaleFactorTestValue = text
      ..platformBrightnessTestValue = _mode == 'dark' ? Brightness.dark : Brightness.light;
    final box = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(() => DateTime(2026, 3, 4, 9)),
        healthSourceProvider.overrideWithValue(FakeHealth()),
        lockAlertsProvider.overrideWithValue(FakeAlerts()),
        phoneRegionProvider.overrideWith((ref) async => _region),
      ],
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: box,
        child: ReparcApp(router: buildRouter(initialLocation: '/home')),
      ),
    );
    Future<void> settle([int ms = 900]) async {
      for (var i = 0; i < 3; i++) {
        await tester.pump(Duration(milliseconds: ms ~/ 3));
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      }
    }

    Future<void> shot(String name) => expectLater(
      find.byType(ReparcApp),
      matchesGoldenFile('out/app/ob-$name-$_mode-$_size${_region == 'IN' ? '' : '-$_region'}.png'),
    );
    Future<void> tap(String text) async {
      final f = find.text(text).last;
      await tester.ensureVisible(f);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(f);
      await settle();
    }

    await settle(400);
    await shot('hello-moving');
    await settle(2700);
    await shot('hello');
    await tap('Load the first plate');
    await shot('q1');
    await tester.tap(find.text('Build muscle'));
    await tester.pump(const Duration(milliseconds: 420));
    await tester.pump(const Duration(milliseconds: 110));
    await shot('q1-leaving');
    await settle();
    await tap('Some experience');
    await shot('q2');
    await tap('A full gym');
    await settle();
    await shot('q3');
    await tap('Continue');
    await tap('Glutes');
    for (var i = 0; i < 90; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    await shot('q4');
    await tap('Continue');
    await tap('Female');
    await settle(1500);
    await shot('q5');
    // Turn each dial by hand, so every answer is there.
    for (final label in [
      'Age',
      _region == 'US' ? 'Height, ft' : 'Height, cm',
      _region == 'US' ? 'Weight, lb' : 'Weight, kg',
    ]) {
      await tester.ensureVisible(find.text(label));
      await tester.drag(find.text(label), const Offset(-140, 24), warnIfMissed: false);
      await settle();
    }
    await shot('q5-set');
    await tap('Continue');
    await tap('Build muscle');
    await tap('Everything');
    await shot('q6');
    await tap('Continue');
    await tap('Active');
    await shot('q7');
    await tap('Build my plan');
    await settle();
    await shot('access');
    await tap('Sleep, heart and steps');
    await shot('access-on');
    await tap('Continue');
    await settle(2400);
    await shot('ready');
    await tester.tap(find.text('Go to Home'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 360));
    await shot('leaving');
    await settle(2400);
    await shot('home');
    await tester.pumpWidget(const SizedBox());
    box.dispose();
    await tester.pump(const Duration(seconds: 1));
    await tester.runAsync(db.close);
    tester.view.reset();
    tester.platformDispatcher.clearAllTestValues();
  });
}
