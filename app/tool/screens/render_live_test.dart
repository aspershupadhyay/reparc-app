// Renders the live workout in each state, from black to light and to the
// end. Run from app/:
//
//   flutter test tool/screens/render_live_test.dart --update-goldens \
//     --dart-define=SHOTS=set,rest --dart-define=MODE=light
//
// SHOTS: ready, set, rest, edit, plates, early, end, body (an exercise with
// no weight), next (the second exercise). SIZE and MODE as in
// render_app_test.dart. Output: tool/screens/out/app/live-<shot>-<mode>-<size>.png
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
import 'package:reparc/features/exercises/library/library.dart';
import 'package:reparc/features/workout/guide_controller.dart' show isWarmupMove;
import 'package:reparc/features/workout/lock_alerts.dart';
import 'package:reparc/features/workout/voice.dart';
import 'package:reparc/health/health_service.dart';
import 'package:reparc/health/live_steps.dart';
import 'package:reparc/updates/update_controller.dart';

import '../../test/demo_data.dart';
import '../../test/fake_guide.dart';
import '../../test/fake_health.dart';
import '../../test/helpers.dart';

Future<void> _font(String family, String path) async {
  final bytes = File(path).readAsBytesSync();
  await (FontLoader(family)..addFont(Future.value(ByteData.sublistView(bytes)))).load();
}

const _only = String.fromEnvironment('SHOTS', defaultValue: 'ready,set,rest,edit,plates,early,end,body,next');
const _size = String.fromEnvironment('SIZE', defaultValue: 'phone');
const _mode = String.fromEnvironment('MODE', defaultValue: 'both');

const _sizes = {
  'phone': (Size(390, 844), 2.0, 47.0, 34.0, 1.0),
  'small': (Size(340, 640), 2.0, 24.0, 0.0, 1.0),
  'large-text': (Size(390, 844), 2.0, 47.0, 34.0, 1.6),
  'wide': (Size(900, 1100), 1.2, 24.0, 0.0, 1.0),
};

void main() {
  final library = ExerciseLibrary.parse(File('assets/exercises/library.json').readAsStringSync());
  final pub = '${Platform.environment['PUB_CACHE'] ?? '${Platform.environment['HOME']}/.pub-cache'}/hosted/pub.dev';
  final lucide = Directory(pub).listSync().firstWhere((d) => d.path.contains('lucide_icons_flutter-')).path;

  setUpAll(() async {
    ClayMesh.use(ByteData.sublistView(File('assets/body/bodies.bin').readAsBytesSync()));
    await _font('Inter', 'assets/fonts/Inter-Variable.ttf');
    await _font('packages/lucide_icons_flutter/Lucide', '$lucide/assets/lucide.ttf');
  });

  final (size, ratio, top, bottom, text) = _sizes[_size]!;
  for (final name in _only.split(',')) {
    for (final dark in [if (_mode != 'dark') false, if (_mode != 'light') true]) {
      testWidgets('$name ${dark ? 'dark' : 'light'}', (tester) async {
        var now = DateTime(2026, 3, 4, 18, 20);
        final db = memoryDb(), demo = Demo(db, now);
        late String id;
        tester.view.physicalSize = size * ratio;
        tester.view.devicePixelRatio = ratio;
        tester.view.padding = FakeViewPadding(top: top * ratio, bottom: bottom * ratio);
        tester.view.viewPadding = tester.view.padding;
        tester.platformDispatcher.textScaleFactorTestValue = text;
        tester.platformDispatcher.platformBrightnessTestValue = dark ? Brightness.dark : Brightness.light;
        final box = ProviderContainer(
          overrides: [
            databaseProvider.overrideWithValue(db),
            clockProvider.overrideWithValue(() => now),
            libraryProvider.overrideWith((ref) async => library),
            healthSourceProvider.overrideWithValue(demo.health),
            stepSensorProvider.overrideWithValue(FakeStepSensor()),
            motionSourceProvider.overrideWithValue(FakeMotion()),
            installedVersionProvider.overrideWith((ref) async => '0.6.0'),
            voicePlayerProvider.overrideWithValue(FakeVoice()),
            lockAlertsProvider.overrideWithValue(FakeAlerts()),
            fetchJsonProvider.overrideWithValue((url) async => throw StateError('no network')),
          ],
        );
        await tester.runAsync(() async {
          await demo.fill();
          final repo = box.read(workoutRepoProvider);
          if (name == 'body') {
            id = await repo.startSession();
            await repo.addExerciseWithSets(id, 'ex-push-up');
          } else {
            id = await repo.startProgramDay(programId: demo.programId, dayIndex: 1);
            // Only the first picture shows the warm-up moves.
            if (name != 'ready') {
              for (final e in (await repo.loadSession(id))!.exercises) {
                if (isWarmupMove(e)) await repo.removeSessionExercise(e.item.id);
              }
            }
          }
        });
        // The screen's clock and the test's clock move together.
        Future<void> wait(int ms) async {
          for (var t = 0; t < ms; t += 250) {
            now = now.add(const Duration(milliseconds: 250));
            await tester.pump(const Duration(milliseconds: 250));
            await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 4)));
          }
        }

        Future<void> tap(String label) async {
          if (find.text(label).evaluate().isEmpty) return;
          await tester.tap(find.text(label).last, warnIfMissed: false);
          await wait(1500);
        }

        Future<void> set() async {
          await tap(_start(tester));
          await wait(23000);
          // A timed set ends by itself, and then asks for its reps.
          final save = find.textContaining(RegExp('^Save ')).evaluate();
          await tap(save.isEmpty ? 'Set done' : (save.last.widget as Text).data!);
        }

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: box,
            child: ReparcApp(router: buildRouter(initialLocation: '/live/$id')),
          ),
        );
        await wait(2500);
        switch (name) {
          case 'set' || 'body':
            await set();
            await tap(_start(tester));
            await wait(14000);
          case 'rest':
            await set();
            await wait(9000);
          case 'edit':
            await set();
            await tap(_start(tester));
            await tester.tap(find.bySemanticsLabel(RegExp('done. Change')).first);
            await wait(1000);
          case 'plates':
            await tester.tap(find.textContaining('Each side').last);
            await wait(1000);
          case 'early':
            await set();
            await tester.ensureVisible(find.text('Finish early'));
            await tap('Finish early');
          case 'end':
            for (var i = 0; i < 60 && find.text('Back to Home').evaluate().isEmpty; i++) {
              await set();
            }
            await wait(3000);
          case 'next':
            for (var i = 0; i < 6; i++) {
              await set();
            }
            await wait(1000);
        }
        await expectLater(
          find.byType(ReparcApp),
          matchesGoldenFile('out/app/live-$name-${dark ? 'dark' : 'light'}-$_size.png'),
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

/// The main button's words now: "Start set 2".
String _start(WidgetTester tester) {
  final at = find.textContaining(RegExp('^Start ')).evaluate();
  return at.isEmpty ? 'Start' : (at.last.widget as Text).data!;
}
