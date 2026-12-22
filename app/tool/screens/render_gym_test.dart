// Renders every gym screen to PNG with eight weeks of sample training, real
// fonts, and real icons. An empty screen hides layout problems; this one
// shows the screens as a regular user sees them. Run from app/:
//
//   flutter test tool/screens/render_gym_test.dart --update-goldens
//
// Pick shots or a size with defines:
//   --dart-define=SHOTS=live,live-rest  --dart-define=SIZE=small
//
// Output: tool/screens/out/gym/<shot>-<light|dark>[-<size>].png. The sample
// numbers are made up for the picture; they never ship in the app.
import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reparc/app/app.dart';
import 'package:reparc/app/router.dart';
import 'package:reparc/core/clock.dart';
import 'package:reparc/data/database.dart';
import 'package:reparc/data/models.dart';
import 'package:reparc/data/program_repository.dart';
import 'package:reparc/data/providers.dart';
import 'package:reparc/data/workout_repository.dart';
import 'package:reparc/domain/roadmap.dart';
import 'package:reparc/features/exercises/catalog/catalog.dart';
import 'package:reparc/features/exercises/library/library.dart';
import 'package:reparc/features/workout/guide_controller.dart';
import 'package:reparc/features/workout/loaded_bar.dart';
import 'package:reparc/features/workout/voice.dart';
import 'package:reparc/updates/update_controller.dart';

import '../../test/helpers.dart';

Future<void> _font(String family, String path) async {
  final bytes = File(path).readAsBytesSync();
  await (FontLoader(family)..addFont(Future.value(ByteData.sublistView(bytes)))).load();
}

const _only = String.fromEnvironment('SHOTS');
const _size = String.fromEnvironment('SIZE', defaultValue: 'phone');

/// Logical size, pixel ratio, status bar, home indicator, and text scale.
const _sizes = {
  'phone': (Size(390, 844), 3.0, 47.0, 34.0, 1.0),
  'small': (Size(360, 640), 3.0, 24.0, 0.0, 1.0),
  'large-text': (Size(390, 844), 3.0, 47.0, 34.0, 1.6),
};

/// What a shot needs before it is drawn.
typedef _Shot = ({String Function(_Seed) at, bool live, Future<void> Function(WidgetTester)? act});

_Shot _page(String at) => (at: (_) => at, live: false, act: null);

final Map<String, _Shot> _shots = {
  'workout': _page('/workout'),
  'exercises': (
    at: (_) => '/workout',
    live: false,
    act: (t) async {
      await t.tap(find.text('Exercises').last);
      await t.pumpAndSettle();
    },
  ),
  'history': (
    at: (_) => '/workout',
    live: false,
    act: (t) async {
      await t.tap(find.text('History').last);
      await t.pumpAndSettle();
    },
  ),
  'workout-live': (at: (_) => '/workout', live: true, act: null),
  'day': (at: (s) => '/workout/plan/${s.plan}/day/0', live: false, act: null),
  'plan': (at: (s) => '/workout/plan/${s.plan}', live: false, act: null),
  'builder': _page('/workout/plan/new?goal=bodybuilding'),
  'area': _page('/workout/area/arms'),
  'muscle': _page('/workout/muscle/quads'),
  'guide': _page('/workout/guide/back-squat'),
  'exercise': (at: (s) => '/workout/exercise/${s.squat}', live: false, act: null),
  'session': (at: (s) => '/workout/session/${s.last}', live: false, act: null),
  'calculator': (
    at: (_) => '/workout/calculator',
    live: false,
    act: (t) async {
      await t.enterText(find.byType(TextField).at(0), '80');
      await t.enterText(find.byType(TextField).at(1), '8');
      await t.pumpAndSettle();
    },
  ),
  'live': (at: (s) => '/live/${s.live}', live: true, act: null),
  'live-set': (at: (s) => '/live/${s.live}', live: true, act: (t) => _tap(t, 'Start set', 9)),
  'live-rest': (
    at: (s) => '/live/${s.live}',
    live: true,
    act: (t) async {
      await _tap(t, 'Start set', 12);
      await _tap(t, 'Set done', 38);
    },
  ),
  'live-plates': (
    at: (s) => '/live/${s.live}',
    live: true,
    act: (t) async {
      await t.tap(find.byType(LoadedBar));
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
    },
  ),
  // The first ramp-up set, before any weight is typed today.
  'live-ramp': (at: (s) => '/live/${s.live}', live: true, act: null),
  'live-dumbbell': (at: (s) => '/live/${s.live}', live: true, act: (t) => _tap(t, 'Start set', 6)),
  // The set ran out on its timer, so its reps are not known yet.
  'live-unsaved': (
    at: (s) => '/live/${s.live}',
    live: true,
    act: (t) async {
      await _tap(t, 'Start set', 50);
      final guide = ProviderScope.containerOf(t.element(find.byType(LoadedBar))).read(guideProvider.notifier);
      unawaited(guide.tick());
      await _settle(t);
      await _settle(t);
    },
  ),
  'live-done': (at: (s) => '/live/${s.live}', live: true, act: null),
  'live-list': (
    at: (s) => '/live/${s.live}',
    live: true,
    act: (t) async {
      await _tap(t, 'Start set', 9);
      await t.drag(find.byType(CustomScrollView).first, const Offset(0, -620));
      await t.pump(const Duration(milliseconds: 400));
    },
  ),
  'live-finish': (
    at: (s) => '/live/${s.live}',
    live: true,
    act: (t) async {
      await t.scrollUntilVisible(find.text('Finish workout'), 500, scrollable: find.byType(Scrollable).first);
      await t.tap(find.text('Finish workout'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
    },
  ),
};

/// How far the live workout has come, when a shot needs another moment.
const _until = {'live-ramp': 'ramp', 'live-dumbbell': 'dumbbell', 'live-done': 'done'};

final _clock = FakeClock(DateTime(2026, 3, 4, 18));

Future<void> _tap(WidgetTester t, String label, int seconds) async {
  await t.tap(find.text(label).first);
  // Database writes need real time; the clock is ours.
  for (var i = 0; i < 4; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
    await t.pump(const Duration(milliseconds: 50));
  }
  for (var i = 0; i < seconds; i++) {
    _clock.advance(const Duration(seconds: 1));
    await t.pump(const Duration(seconds: 1));
  }
  await _settle(t);
}

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 3; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
    await t.pump(const Duration(milliseconds: 100));
  }
}

class _SilentVoice implements VoicePlayer {
  @override
  void say(String voice, String clip, {bool now = false}) {}
  @override
  void silence() {}
  @override
  void preload(String voice) {}
  @override
  void dispose() {}
}

void main() {
  final library = ExerciseLibrary.parse(File('assets/exercises/library.json').readAsStringSync());
  final pub = '${Platform.environment['PUB_CACHE'] ?? '${Platform.environment['HOME']}/.pub-cache'}/hosted/pub.dev';
  final lucide = Directory(pub).listSync().firstWhere((d) => d.path.contains('lucide_icons_flutter-')).path;

  setUpAll(() async {
    await _font('Inter', 'assets/fonts/Inter-Variable.ttf');
    await _font('packages/lucide_icons_flutter/Lucide', '$lucide/assets/lucide.ttf');
    // So any stray Material icon shows up as itself.
    final sdk = File(Platform.resolvedExecutable).parent.parent.parent.parent.path;
    await _font('MaterialIcons', '$sdk/artifacts/material_fonts/MaterialIcons-Regular.otf');
  });

  final wanted = _only.isEmpty ? _shots.keys : _only.split(',');
  final (size, ratio, top, bottom, text) = _sizes[_size]!;
  for (final dark in [false, true]) {
    for (final name in wanted) {
      final shot = _shots[name]!;
      testWidgets('$name ${dark ? 'dark' : 'light'}', (tester) async {
        final db = memoryDb();
        _clock.now = DateTime(2026, 3, 4, 18);
        final seed = (await tester.runAsync(() => _seedGym(db, live: shot.live, until: _until[name] ?? 'set 2')))!;
        _clock.now = DateTime(2026, 3, 4, 18);
        tester.view.physicalSize = size * ratio;
        tester.view.devicePixelRatio = ratio;
        tester.view.padding = FakeViewPadding(top: top * ratio, bottom: bottom * ratio);
        tester.view.viewPadding = FakeViewPadding(top: top * ratio, bottom: bottom * ratio);
        tester.platformDispatcher.textScaleFactorTestValue = text;
        tester.platformDispatcher.platformBrightnessTestValue = dark ? Brightness.dark : Brightness.light;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              databaseProvider.overrideWithValue(db),
              clockProvider.overrideWithValue(_clock.call),
              libraryProvider.overrideWith((ref) async => library),
              voicePlayerProvider.overrideWithValue(_SilentVoice()),
              installedVersionProvider.overrideWith((ref) async => '9.9.9'),
              fetchJsonProvider.overrideWithValue((url) async => throw const SocketException('offline')),
            ],
            child: ReparcApp(router: buildRouter(initialLocation: shot.at(seed))),
          ),
        );
        // A live screen ticks every second, so it never settles.
        Future<void> settle() async {
          if (!shot.live && name != 'guide') {
            await tester.pumpAndSettle();
            return;
          }
          for (var i = 0; i < 4; i++) {
            await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
            await tester.pump(const Duration(milliseconds: 200));
          }
        }

        await settle();
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 150)));
        await settle();
        await shot.act?.call(tester);
        await tester.runAsync(() async {
          for (final e in find.byType(Image).evaluate().toList()) {
            await precacheImage((e.widget as Image).image, e);
          }
        });
        await tester.pump(const Duration(milliseconds: 300));
        final tail = _size == 'phone' ? '' : '-$_size';
        await expectLater(
          find.byType(ReparcApp),
          matchesGoldenFile('out/gym/$name-${dark ? 'dark' : 'light'}$tail.png'),
        );
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 1));
        await tester.runAsync(db.close);
      });
    }
  }
}

class _Seed {
  const _Seed(this.plan, this.squat, this.last, this.live);
  final String plan;
  final String squat;
  final String last;
  final String? live;
}

/// First working weight and weekly step for a sample lifter, by catalog ID.
/// Any other exercise gets a middling weight.
const _weights = <String, (double, double)>{
  'back-squat': (70, 2.5),
  'bench-press': (55, 1.25),
  'incline-dumbbell-press': (20, 0.5),
  'romanian-deadlift': (70, 2.5),
  'deadlift': (90, 2.5),
  'overhead-press': (35, 1),
  'barbell-row': (50, 1.25),
  'lat-pulldown': (45, 1.25),
  'leg-press': (120, 5),
};

/// Eight weeks on a four-day plan, then today's workout half done.
Future<_Seed> _seedGym(AppDatabase db, {required bool live, String until = 'set 2'}) async {
  final clock = FakeClock(DateTime(2026, 1, 1, 9));
  final plan = buildProgram(goal: RoadmapGoal.bodybuilding, level: RoadmapLevel.intermediate, setup: GymSetup.fullGym);
  final programs = ProgramRepository(db, clock.call);
  final id = await programs.adopt(plan);
  final w = WorkoutRepository(db, clock.call);
  var last = '';
  var n = 0;
  final n0 = plan.days.length;
  for (var day = DateTime(2026, 1, 5); day.isBefore(DateTime(2026, 3, 4)); day = day.add(const Duration(days: 1))) {
    if (!plan.weekdays.contains(day.weekday)) continue;
    // Two missed days, as in real life.
    if (n == 6 || n == 19) {
      n++;
      continue;
    }
    clock.now = day.add(Duration(hours: 17, minutes: 20 + n % 5 * 7));
    final sid = await w.startProgramDay(programId: id, dayIndex: n % n0);
    final d = (await w.loadSession(sid))!;
    final week = n ~/ n0;
    for (final e in d.exercises) {
      final (base, step) = _weights[e.exercise.catalogId] ?? (24.0, 0.5);
      final load = ((base + step * week) / 2.5).round() * 2.5;
      for (final (i, s) in e.sets.indexed) {
        final work = s.setType == SetType.working;
        if (work) {
          await w.updateSet(
            s.id,
            SetEntriesCompanion(
              load: Value(load),
              loadUnit: const Value('kg'),
              reps: Value(8 + (week + i) % 3),
            ),
          );
        }
        await w.setCompleted(s.id, true);
      }
    }
    clock.advance(Duration(minutes: 52 + n % 4 * 5));
    await w.end(sid, finished: true);
    last = sid;
    n++;
  }
  String? liveId;
  if (live) {
    clock.now = DateTime(2026, 3, 4, 17, 38);
    await programs.setNextDay(id, 0);
    liveId = await w.startProgramDay(programId: id, dayIndex: 0);
    final d = (await w.loadSession(liveId))!;
    var working = 0;
    outer:
    for (final e in d.exercises) {
      final kit = catalogById[e.exercise.catalogId]?.equipment ?? '';
      if (until == 'dumbbell' && kit.startsWith('Dumbbell')) break;
      for (final s in e.sets) {
        if (until == 'ramp' && working == 0 && !isWarmupMove(e)) break outer;
        if (s.setType == SetType.working) {
          if (until == 'set 2' && working == 1) break outer;
          await w.updateSet(
            s.id,
            const SetEntriesCompanion(load: Value(67.5), loadUnit: Value('kg'), reps: Value(9), durationSec: Value(26)),
          );
          working++;
        }
        await w.setCompleted(s.id, true);
      }
    }
  }
  final squat = await (db.select(db.exercises)..where((e) => e.catalogId.equals('back-squat'))).getSingleOrNull();
  final any = squat ?? await (db.select(db.exercises)..limit(1)).getSingle();
  return _Seed(id, any.id, last, liveId);
}
