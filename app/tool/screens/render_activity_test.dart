// Renders the run, walk, and ride screens to PNG in every state, with real
// fonts and made-up records. Run from app/:
//
//   flutter test tool/screens/render_activity_test.dart --update-goldens \
//     --dart-define=SHOTS=run,live --dart-define=SIZE=tall
//
// SIZE: phone, small, tall, large-text, wide. MODE: light, dark, or both.
// Output: tool/screens/out/activity/<shot>-<light|dark>-<size>.png
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reparc/activity/location_source.dart';
import 'package:reparc/activity/recorder.dart';
import 'package:reparc/app/app.dart';
import 'package:reparc/app/router.dart';
import 'package:reparc/core/clock.dart';
import 'package:reparc/data/providers.dart';
import 'package:reparc/domain/track.dart';
import 'package:reparc/features/exercises/library/library.dart';
import 'package:reparc/health/health_service.dart';
import 'package:reparc/health/live_steps.dart';
import 'package:reparc/updates/update_controller.dart';

import '../../test/demo_data.dart';
import '../../test/fake_health.dart';
import '../../test/fake_location.dart';
import '../../test/helpers.dart';

Future<void> _font(String family, String path) async {
  final bytes = File(path).readAsBytesSync();
  await (FontLoader(family)..addFont(Future.value(ByteData.sublistView(bytes)))).load();
}

const _only = String.fromEnvironment('SHOTS');
const _size = String.fromEnvironment('SIZE', defaultValue: 'phone');
const _mode = String.fromEnvironment('MODE', defaultValue: 'both');

const _sizes = {
  'phone': (Size(390, 844), 2.0, 47.0, 34.0, 1.0),
  'small': (Size(340, 640), 2.0, 24.0, 0.0, 1.0),
  'tall': (Size(390, 3600), 2.0, 47.0, 34.0, 1.0),
  'large-text': (Size(390, 4200), 1.2, 47.0, 34.0, 1.6),
  'wide': (Size(900, 1100), 1.2, 24.0, 0.0, 1.0),
};

const _shots = [
  'run',
  'walk',
  'live',
  'live-start',
  'live-paused',
  'live-steps',
  'sheet-finish',
  'sheet-options',
  'sheet-gps',
];

void main() {
  final library = ExerciseLibrary.parse(File('assets/exercises/library.json').readAsStringSync());
  final pub = '${Platform.environment['PUB_CACHE'] ?? '${Platform.environment['HOME']}/.pub-cache'}/hosted/pub.dev';
  final lucide = Directory(pub).listSync().firstWhere((d) => d.path.contains('lucide_icons_flutter-')).path;

  setUpAll(() async {
    await _font('Inter', 'assets/fonts/Inter-Variable.ttf');
    await _font('packages/lucide_icons_flutter/Lucide', '$lucide/assets/lucide.ttf');
    final sdk = File(Platform.resolvedExecutable).parent.parent.parent.parent.path;
    await _font('MaterialIcons', '$sdk/artifacts/material_fonts/MaterialIcons-Regular.otf');
  });

  final (size, ratio, top, bottom, text) = _sizes[_size]!;
  for (final name in _only.isEmpty ? _shots : _only.split(',')) {
    for (final dark in [if (_mode != 'dark') false, if (_mode != 'light') true]) {
      testWidgets('$name ${dark ? 'dark' : 'light'}', (tester) async {
        final clock = FakeClock(DateTime(2026, 3, 4, 18, 20));
        final db = memoryDb(), demo = Demo(db, clock.now), gps = FakeLocation(), steps = FakeStepSensor();
        await tester.runAsync(demo.fill);
        tester.view.physicalSize = size * ratio;
        tester.view.devicePixelRatio = ratio;
        tester.view.padding = FakeViewPadding(top: top * ratio, bottom: bottom * ratio);
        tester.view.viewPadding = tester.view.padding;
        tester.platformDispatcher.textScaleFactorTestValue = text;
        tester.platformDispatcher.platformBrightnessTestValue = dark ? Brightness.dark : Brightness.light;
        final box = ProviderContainer(
          overrides: [
            databaseProvider.overrideWithValue(db),
            clockProvider.overrideWithValue(clock.call),
            libraryProvider.overrideWith((ref) async => library),
            healthSourceProvider.overrideWithValue(demo.health),
            locationSourceProvider.overrideWithValue(gps),
            stepSensorProvider.overrideWithValue(steps),
            motionSourceProvider.overrideWithValue(FakeMotion()),
            installedVersionProvider.overrideWith((ref) async => '0.6.0'),
            fetchJsonProvider.overrideWithValue((url) async => throw StateError('no network')),
          ],
        );
        final live = name.startsWith('live') || name == 'sheet-finish';
        var route = name == 'sheet-gps'
            ? '/workout'
            : '/workout/activity/${name == 'walk' ? demo.activityIds.last : 'a2026-03-01'}';
        if (live) {
          final byStep = name == 'live-steps';
          await tester.runAsync(() async {
            final rec = box.read(recorderProvider.notifier);
            byStep ? await rec.startWithSteps(ActivityKind.walk) : await rec.start(ActivityKind.run);
            final id = (await box.read(activityRepoProvider).live())!.id;
            route = '/track/$id';
            if (name == 'live-start') return clock.advance(const Duration(seconds: 12));
            final t0 = clock.now.toUtc();
            for (var s = 0; s <= 1290 && !byStep; s++) {
              final m = s * 2.75 + 40 * math.sin(s / 160), a = m / 900;
              gps.add(
                TrackPoint(
                  at: t0.add(Duration(seconds: s)),
                  lat: 12.9716 + (m * 0.55 + 160 * math.sin(a * 2.1)) / 111320,
                  lon: 77.5946 + (420 * math.sin(a) + 60 * math.sin(a * 5)) / 108500,
                  accuracy: 5,
                ),
              );
            }
            if (byStep) steps.controller.add(5000);
            await Future<void>.delayed(const Duration(milliseconds: 20));
            if (byStep) steps.controller.add(6480);
            clock.advance(Duration(seconds: byStep ? 840 : 1290));
            await Future<void>.delayed(const Duration(milliseconds: 20));
            await rec.pause();
            if (name == 'live-paused') return;
            await rec.resume((await box.read(activityRepoProvider).live())!);
            if (!byStep) {
              gps.add(TrackPoint(at: clock.now.toUtc(), lat: 12.99, lon: 77.6, accuracy: 5, segment: 1));
            }
          });
        }
        if (name == 'sheet-gps') gps.access = LocationAccess.approximate;
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: box,
            child: ReparcApp(router: buildRouter(initialLocation: route)),
          ),
        );
        Future<void> settle() async {
          for (var i = 0; i < 5; i++) {
            await tester.pump(const Duration(milliseconds: 500));
            await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
          }
          await tester.pump(const Duration(milliseconds: 1500));
        }

        await settle();
        if (name == 'sheet-finish') await tester.tap(find.text('Finish'));
        if (name == 'sheet-options') await tester.tap(find.byTooltip('Activity options'));
        if (name == 'sheet-gps') await tester.tap(find.bySemanticsLabel('Record a run with GPS'));
        if (name.startsWith('sheet')) await settle();
        await expectLater(
          find.byType(ReparcApp),
          matchesGoldenFile('out/activity/$name-${dark ? 'dark' : 'light'}-$_size.png'),
        );
        await tester.pumpWidget(const SizedBox());
        box.dispose();
        await tester.pump(const Duration(seconds: 1));
        await tester.runAsync(db.close);
        tester.view.reset();
        tester.platformDispatcher.clearAllTestValues();
      });
    }
  }
}
