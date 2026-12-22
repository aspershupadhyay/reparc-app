// Renders any screen to PNG as a person with 12 weeks of records sees it,
// with real fonts and icons (test/demo_data.dart; made-up values). Run from
// app/:
//
//   flutter test tool/screens/render_app_test.dart --update-goldens \
//     --dart-define=SHOTS=home,sleep --dart-define=SIZE=tall
//
// SIZE: phone, small, tall (a whole page in one picture), large-text, wide.
// MODE: light, dark, or both. USER: demo, or new for an empty app.
// Output: tool/screens/out/app/<shot>-<light|dark>-<size>[-new].png
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reparc/app/app.dart';
import 'package:reparc/app/router.dart';
import 'package:reparc/core/clock.dart';
import 'package:reparc/core/chalk.dart';
import 'package:reparc/data/providers.dart';
import 'package:reparc/data/settings_repository.dart';
import 'package:reparc/domain/findings.dart';
import 'package:reparc/domain/meal_plan.dart';
import 'package:reparc/features/analytics/analytics_screen.dart';
import 'package:reparc/features/exercises/body3d/clay_model.dart';
import 'package:reparc/features/exercises/library/library.dart';
import 'package:reparc/features/meal/food_art.dart';
import 'package:reparc/features/workout/workout_screen.dart';
import 'package:reparc/health/health_service.dart';
import 'package:reparc/health/live_steps.dart';
import 'package:reparc/updates/update_controller.dart';

import '../../test/demo_data.dart';
import '../../test/fake_health.dart';
import '../../test/helpers.dart';

Future<void> _font(String family, String path) async {
  final bytes = File(path).readAsBytesSync();
  await (FontLoader(family)..addFont(Future.value(ByteData.sublistView(bytes)))).load();
}

const _only = String.fromEnvironment('SHOTS');
const _size = String.fromEnvironment('SIZE', defaultValue: 'phone');
const _mode = String.fromEnvironment('MODE', defaultValue: 'both');
const _user = String.fromEnvironment('USER', defaultValue: 'demo');

const _sizes = {
  'phone': (Size(390, 844), 2.0, 47.0, 34.0, 1.0),
  'small': (Size(340, 640), 2.0, 24.0, 0.0, 1.0),
  'tall': (Size(390, 2600), 2.0, 47.0, 34.0, 1.0),
  'large-text': (Size(390, 2400), 1.4, 47.0, 34.0, 1.6),
  'wide': (Size(900, 1100), 1.2, 24.0, 0.0, 1.0),
};

/// Shots of a sheet: what to tap on Meal, one after the other.
final _taps = <String, List<Finder>>{
  'foods': [find.text('Add food')],
  'portion': [find.text('Add food'), find.byType(FoodPicture).first],
  'one-meal': [find.text('Lunch')],
  'food-form': [find.text('Add food'), find.byTooltip('Enter a food yourself')],
  'plan-food': [
    find.text('Clear the plan'),
    find.byWidgetPredicate((w) => w is QuietButton && w.label.startsWith('Plan the')),
  ],
  'meal-times': [find.byTooltip('More'), find.text('Meal times')],
  'set-sheet': [find.text('Set 1').first],
  'effort': [find.text('How hard it felt'), find.textContaining(' of 10')],
};

final _routes = <String, String Function(Demo)>{
  'home': (_) => '/home',
  'workout': (_) => '/workout',
  'meal': (_) => '/meal',
  for (final s in _taps.keys) s: (_) => '/meal',
  'set-sheet': (d) => '/workout/session/${d.sessionIds.last}/edit',
  'effort': (d) => '/workout/session/${d.sessionIds.last}',
  'nutrients': (_) => '/meal/nutrients',
  for (final v in InsightView.values) v.name: (_) => '/analytics',
  'me': (_) => '/me',
  'how': (_) => '/how/readiness',
  'methods': (_) => '/how',
  'trend-steps': (_) => '/trend/steps',
  'trend-weight': (_) => '/trend/weight',
  'health': (_) => '/me/health',
  'profile': (_) => '/me/body',
  'training-settings': (_) => '/me/training',
  'data': (_) => '/me/data',
  'privacy': (_) => '/me/privacy',
  'updates': (_) => '/me/updates',
  'library': (_) => '/workout/library',
  'calculator': (_) => '/workout/calculator',
  'max': (_) => '/workout/calculator/max',
  'exercises': (_) => '/workout',
  'history': (_) => '/workout',
  'plans': (_) => '/workout/plans',
  'session-edit': (d) => '/workout/session/${d.sessionIds.last}/edit',
  'plan': (d) => '/workout/plan/${d.programId}',
  'plan-day': (d) => '/workout/plan/${d.programId}/day/0',
  'new-plan': (_) => '/workout/plan/new?goal=aesthetic',
  'session': (d) => '/workout/session/${d.sessionIds.last}',
  'run': (d) => '/workout/activity/${d.activityIds.last}',
  'exercise': (_) => '/workout/exercise/ex-deadlift',
  'guide': (_) => '/workout/guide/bench-press',
  'area': (_) => '/workout/area/back',
  'muscle': (_) => '/workout/muscle/lats',
  'body-map': (_) => '/workout/body',
  'sources': (_) => '/analytics/sources/workouts?from=2026-02-20&to=2026-03-04',
  'welcome': (_) => '/welcome',
};

void main() {
  final library = ExerciseLibrary.parse(File('assets/exercises/library.json').readAsStringSync());
  final foods = FoodLibrary.parse(File('assets/foods/foods.json').readAsStringSync());
  final pub = '${Platform.environment['PUB_CACHE'] ?? '${Platform.environment['HOME']}/.pub-cache'}/hosted/pub.dev';
  final lucide = Directory(pub).listSync().firstWhere((d) => d.path.contains('lucide_icons_flutter-')).path;

  setUpAll(() async {
    ClayMesh.use(ByteData.sublistView(File('assets/body/bodies.bin').readAsBytesSync()));
    await _font('Inter', 'assets/fonts/Inter-Variable.ttf');
    await _font('packages/lucide_icons_flutter/Lucide', '$lucide/assets/lucide.ttf');
    final sdk = File(Platform.resolvedExecutable).parent.parent.parent.parent.path;
    await _font('MaterialIcons', '$sdk/artifacts/material_fonts/MaterialIcons-Regular.otf');
  });

  final wanted = _only.isEmpty ? _routes.keys.toList() : _only.split(',');
  final (size, ratio, top, bottom, text) = _sizes[_size]!;
  for (final name in wanted) {
    for (final dark in [if (_mode != 'dark') false, if (_mode != 'light') true]) {
      testWidgets('$name ${dark ? 'dark' : 'light'}', (tester) async {
        final now = DateTime(2026, 3, 4, 18, 20);
        final db = memoryDb(), demo = Demo(db, now);
        await tester.runAsync(() async {
          if (_user == 'demo') return demo.fill();
          final s = SettingsRepository(db);
          await s.setOnboarded();
          await s.setIntroSeen();
        });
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
            foodLibraryProvider.overrideWith((ref) async => foods),
            healthSourceProvider.overrideWithValue(demo.health),
            stepSensorProvider.overrideWithValue(FakeStepSensor()),
            motionSourceProvider.overrideWithValue(FakeMotion()),
            installedVersionProvider.overrideWith((ref) async => '0.6.0'),
            fetchJsonProvider.overrideWithValue((url) async => throw StateError('no network')),
          ],
        );
        if (InsightView.values.asNameMap()[name] case final v?) box.read(analyticsViewProvider.notifier).show(v);
        if (WorkoutView.values.asNameMap()[name] case final v?) box.read(workoutViewProvider.notifier).show(v);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: box,
            child: ReparcApp(router: buildRouter(initialLocation: _routes[name]!(demo))),
          ),
        );
        for (var i = 0; i < 4; i++) {
          await tester.pump(const Duration(milliseconds: 600));
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
        }
        for (final f in _taps[name] ?? const <Finder>[]) {
          if (f.hitTestable().evaluate().isEmpty) {
            await tester.dragUntilVisible(f, find.byType(CustomScrollView).first, const Offset(0, -120));
          }
          await tester.pump();
          await tester.tap(f);
          for (var i = 0; i < 4; i++) {
            await tester.pump(const Duration(milliseconds: 400));
            await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
          }
        }
        await tester.runAsync(() async {
          for (final e in find.byType(Image).evaluate()) {
            await precacheImage((e.widget as Image).image, e);
          }
        });
        await tester.pump(const Duration(milliseconds: 1200));
        await tester.pump(const Duration(milliseconds: 600));
        await expectLater(
          find.byType(ReparcApp),
          matchesGoldenFile(
            'out/app/$name-${dark ? 'dark' : 'light'}-$_size${_user == 'demo' ? '' : '-new'}.png',
          ),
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
