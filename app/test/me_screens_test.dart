import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:reparc/ai/ai_controller.dart';
import 'package:reparc/ai/gateway_client.dart';
import 'package:reparc/ai/rpc.dart';
import 'package:reparc/app/app.dart';
import 'package:reparc/app/router.dart';
import 'package:reparc/core/chalk.dart';
import 'package:reparc/core/clock.dart';
import 'package:reparc/core/dial.dart';
import 'package:reparc/core/widgets.dart';
import 'package:reparc/data/database.dart';
import 'package:reparc/data/models.dart';
import 'package:reparc/data/program_repository.dart';
import 'package:reparc/data/providers.dart';
import 'package:reparc/data/settings_repository.dart';
import 'package:reparc/domain/guide.dart';
import 'package:reparc/domain/plates.dart';
import 'package:reparc/domain/roadmap.dart';
import 'package:reparc/domain/targets.dart';
import 'package:reparc/features/exercises/library/library.dart';
import 'package:reparc/features/me/privacy_screen.dart';
import 'package:reparc/features/workout/plans.dart';
import 'package:reparc/features/me/me_screen.dart';
import 'package:reparc/health/health_service.dart';
import 'package:reparc/health/live_steps.dart';
import 'package:reparc/updates/update_controller.dart';

import 'demo_data.dart';
import 'fake_health.dart';
import 'helpers.dart';

/// The Me tab and its pages: each row saves what it says, a plan is never
/// replaced without the plan builder, the health page is plain about each
/// state, and deleting asks twice.
void main() {
  late AppDatabase db;
  late Demo demo;
  final library = ExerciseLibrary.parse(File('assets/exercises/library.json').readAsStringSync());
  final now = DateTime(2026, 3, 4, 18, 20);

  setUpAll(() async {
    final font = File('assets/fonts/Inter-Variable.ttf').readAsBytesSync();
    await (FontLoader('Inter')..addFont(Future.value(ByteData.sublistView(font)))).load();
  });
  setUp(() {
    db = memoryDb();
    demo = Demo(db, now, weeks: 1);
  });
  // A test that failed leaves its page open, which would hold the close.
  tearDown(() => db.close().timeout(const Duration(seconds: 1), onTimeout: () {}));

  /// Opens [at] on a screen so tall that every row is on it.
  Future<void> pump(
    WidgetTester tester,
    String at, {
    Size size = const Size(390, 4200),
    double text = 1,
    bool filled = true,
    AiController Function()? ai,
    Future<void> Function(SettingsRepository)? before,
  }) async {
    tester.view.physicalSize = size * 2;
    tester.view.devicePixelRatio = 2;
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.runAsync(() async {
      final s = SettingsRepository(db);
      if (filled) await demo.fill();
      await s.setOnboarded();
      await s.setIntroSeen();
      await before?.call(s);
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(() => now),
          libraryProvider.overrideWith((ref) async => library),
          healthSourceProvider.overrideWithValue(demo.health),
          secretStoreProvider.overrideWithValue(MemorySecrets()),
          if (ai != null) aiControllerProvider.overrideWith(ai),
          stepSensorProvider.overrideWithValue(FakeStepSensor()),
          motionSourceProvider.overrideWithValue(FakeMotion()),
          packageInfoProvider.overrideWith(
            (ref) async => PackageInfo(appName: 'RepArc', packageName: 'test', version: '0.6.0', buildNumber: '1'),
          ),
          installedVersionProvider.overrideWith((ref) async => '0.6.0'),
          fetchJsonProvider.overrideWithValue((url) async => throw StateError('no network')),
        ],
        child: ReparcApp(router: buildRouter(initialLocation: at)),
      ),
    );
    await tester.pumpAndSettle();
  }

  // Drift closes its queries on a zero-length timer; let it run.
  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 6));
  }

  Future<AppSettings> saved(WidgetTester tester) async =>
      (await tester.runAsync(() => SettingsRepository(db).watch().first))!;
  Finder row(String title) => find.widgetWithText(LineRow, title);
  Finder inRow(String title, String value) => find.descendant(of: row(title), matching: find.text(value));
  Finder toggle(String title) => find.widgetWithText(SwitchRow, title);
  bool isOn(WidgetTester tester, String title) => tester.widget<SwitchRow>(toggle(title)).value;
  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  /// Scrolls to [f], away from the page's bar and the tabs.
  Future<void> show(WidgetTester tester, Finder f) async {
    await Scrollable.ensureVisible(tester.element(f), alignment: 0.5);
    await tester.pumpAndSettle();
  }

  /// Taps a row, then an answer in its sheet.
  Future<void> pick(WidgetTester tester, String title, String answer) async {
    await tap(tester, row(title));
    await tap(tester, find.widgetWithText(PickRow, answer));
  }

  testWidgets('a sheet over the page, wherever the page is scrolled to', (tester) async {
    // A row at the edge of the list once broke the accessibility tree here,
    // so a screen reader lost the page.
    await pump(tester, '/me', size: const Size(390, 900));
    final page = tester.element(find.byType(MeScreen));
    final at = tester
        .state<ScrollableState>(find.descendant(of: find.byType(MeScreen), matching: find.byType(Scrollable)).first)
        .position;
    for (var y = 0.0; y < 700; y += 40) {
      at.jumpTo(y);
      await tester.pumpAndSettle();
      final before = tester.getTopLeft(find.byType(MeScreen));
      unawaited(showAppSheet<void>(page, (_) => const SheetBody(title: 'Sheet', children: [Text('Hello')])));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'scrolled to $y');
      expect(tester.getTopLeft(find.byType(MeScreen)), isNot(before), reason: 'The page steps back');
      expect(find.text('Hello'), findsOneWidget);
      Navigator.of(page, rootNavigator: true).pop();
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.byType(MeScreen)), before);
      expect(tester.element(find.byType(MeScreen)), same(page));
    }
    await unmount(tester);
  });

  group('Me saves', () {
    testWidgets('the look, the units, and calories', (tester) async {
      await pump(tester, '/me');
      await tap(tester, find.text('Dark'));
      expect((await saved(tester)).themeMode, 'dark');
      expect(Theme.of(tester.element(find.byType(MeScreen))).brightness, Brightness.dark, reason: 'It takes effect');
      await tap(tester, find.text('Light'));
      expect((await saved(tester)).themeMode, 'light');
      await tap(tester, find.text('Auto'));
      expect((await saved(tester)).themeMode, 'system');

      await tap(tester, find.text('mi'));
      expect((await saved(tester)).distanceUnit, 'mi');

      expect(find.textContaining('kcal'), findsOneWidget);
      await tap(tester, toggle('Show calories'));
      expect((await saved(tester)).showEnergy, isFalse);
      expect(find.textContaining('kcal'), findsNothing);
      expect(find.textContaining('g protein'), findsOneWidget);

      await tap(tester, find.text('lb'));
      expect((await saved(tester)).loadUnit, 'lb');
      expect(find.text('45 lb bar'), findsOneWidget, reason: 'The gym follows the unit');
      await unmount(tester);
    });

    testWidgets('the workout switches, and the rest timer when Coach mode is off', (tester) async {
      await pump(tester, '/me');
      await tap(tester, toggle('Voice'));
      expect((await saved(tester)).voice, 'off');
      await tap(tester, toggle('Voice'));
      expect((await saved(tester)).voice, 'charlie');
      await tap(tester, toggle('Start the next set when rest ends'));
      expect((await saved(tester)).autoStartSets, isFalse);
      expect(row('Rest timer'), findsNothing);

      await tap(tester, toggle('Coach mode'));
      expect((await saved(tester)).guideOn, isFalse);
      expect(toggle('Voice'), findsNothing);
      await pick(tester, 'Rest timer', '2 min');
      expect((await saved(tester)).restAfterSetSec, 120);
      expect(inRow('Rest timer', '2 min'), findsOneWidget);
      await pick(tester, 'Rest timer', 'Off');
      expect((await saved(tester)).restAfterSetSec, isNull);
      await unmount(tester);
    });

    testWidgets('the bar and the plates, and at least one pair stays', (tester) async {
      await pump(tester, '/me');
      await tap(tester, find.text('15 kg bar'));
      expect((await saved(tester)).barFor(LoadKind.barbell, 'kg'), 15);
      await tap(tester, find.bySemanticsLabel('25 kg plates'));
      expect((await saved(tester)).platesFor('kg'), isNot(contains(25)));
      await tap(tester, find.bySemanticsLabel('25 kg plates'));
      expect((await saved(tester)).platesFor('kg'), contains(25));

      final all = (await saved(tester)).platesFor('kg');
      for (final p in all.skip(1)) {
        await tap(tester, find.bySemanticsLabel('${plateText(p)} kg plates'));
      }
      expect((await saved(tester)).platesFor('kg'), [all.first]);
      await tap(tester, find.bySemanticsLabel('${plateText(all.first)} kg plates'));
      expect((await saved(tester)).platesFor('kg'), [all.first]);
      expect(find.text('Keep at least one pair of plates'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('the food answers, and the target follows', (tester) async {
      await pump(tester, '/me');
      String target() => tester.widget<LineRow>(row('Daily target')).value!;
      final before = target();
      // "Goal" is also a row of the plan, which comes first.
      await tap(tester, row('Goal').last);
      await tap(tester, find.widgetWithText(PickRow, 'Lose fat'));
      expect((await saved(tester)).profile.goal, BodyGoal.lose);
      expect(target(), isNot(before));
      await pick(tester, 'Diet', 'Vegan');
      await pick(tester, 'Activity', 'Mostly sitting');
      final p = (await saved(tester)).profile;
      expect((p.diet, p.activity, p.goal), (Diet.vegan, Activity.sedentary, BodyGoal.lose));
      expect((p.weightKg, p.heightCm, p.ageYears), (79.4, 178, 31), reason: 'One answer never clears another');
      await unmount(tester);
    });

    testWidgets('about you: when the sheet closes, with the new weight in the history', (tester) async {
      await pump(tester, '/me', size: const Size(390, 900));
      final count = (await tester.runAsync(() => db.select(db.bodyWeights).get()))!.length;
      await tap(tester, find.text('Change'));
      expect(find.byType(StepDial), findsNWidgets(3));
      await tap(tester, find.text('Female'));
      await tester.drag(find.byType(StepDial).last, const Offset(-76 * 3, 0));
      await tester.pumpAndSettle();
      expect((await saved(tester)).profile.sex, Sex.male, reason: 'Nothing is saved while the sheet is open');
      // A tap above the sheet closes it.
      await tester.tapAt(const Offset(195, 20));
      await tester.pumpAndSettle();
      final p = (await saved(tester)).profile;
      expect(p.sex, Sex.female);
      expect(p.weightKg, greaterThan(79.4));
      expect((p.heightCm, p.ageYears), (178, 31));
      final weights = (await tester.runAsync(() => db.select(db.bodyWeights).get()))!;
      expect(weights, hasLength(count + 1));
      await unmount(tester);
    });
  });

  group('a plan', () {
    Future<List<Program>> plans(WidgetTester tester) async =>
        (await tester.runAsync(() => db.select(db.programs).get()))!;

    testWidgets('another goal opens the builder, and the plan in use stays', (tester) async {
      await pump(tester, '/me', size: const Size(390, 900));
      final before = await plans(tester);
      await show(tester, row('Goal').first);
      await tap(tester, row('Goal').first);
      expect(find.textContaining('stays saved'), findsOneWidget, reason: 'It says so before the tap');
      await tap(tester, find.widgetWithText(PickRow, 'Get stronger'));
      expect(find.byType(PlanBuilderScreen), findsOneWidget);
      expect(await plans(tester), before);
      await unmount(tester);
    });

    testWidgets('the answer it already has changes nothing', (tester) async {
      await pump(tester, '/me');
      final before = await plans(tester);
      await tap(tester, row('Experience'));
      await tap(tester, find.widgetWithText(PickRow, 'Some experience'));
      expect(find.byType(PlanBuilderScreen), findsNothing);
      expect(await plans(tester), before);
      await unmount(tester);
    });

    testWidgets('the same number of days moves the workouts; another number needs the builder', (tester) async {
      await pump(tester, '/me', size: const Size(390, 900));
      final before = await plans(tester);
      Future<ProgramPlan> plan() async =>
          (await tester.runAsync(() => ProgramRepository(db, () => now).watchActive().first))!.plan;
      final old = await plan();
      expect(old.weekdays, hasLength(4));
      final off = [
        for (var d = 1; d <= 7; d++)
          if (!old.weekdays.contains(d)) d,
      ];
      const names = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
      Future<void> day(int d) => tap(tester, find.bySemanticsLabel(names[d - 1]));
      Future<void> open() async {
        await show(tester, row('Training days'));
        await tap(tester, row('Training days'));
      }

      await open();
      await day(old.weekdays.first);
      await day(off.first);
      await tap(tester, find.text('Save'));
      final moved = await plan();
      expect(moved.weekdays, {...old.weekdays.skip(1), off.first}.toList()..sort());
      expect([for (final d in moved.days) d.name], [for (final d in old.days) d.name], reason: 'Same workouts');

      await open();
      await day(off.last);
      await tap(tester, find.text('Build a 5 day plan'));
      expect(find.byType(PlanBuilderScreen), findsOneWidget);
      expect(await plans(tester), hasLength(before.length));
      expect((await plan()).weekdays, moved.weekdays);
      await unmount(tester);
    });

    testWidgets('without a plan, Me says so', (tester) async {
      await pump(tester, '/me', filled: false);
      expect(inRow('Goal', 'No plan yet'), findsOneWidget);
      expect(row('Training days'), findsNothing);
      expect(find.text('Not set'), findsWidgets, reason: 'No made-up body numbers');
      expect(inRow('Daily target', 'Needs your weight'), findsOneWidget);
      await unmount(tester);
    });
  });

  group('Times and voice', () {
    testWidgets('every row saves', (tester) async {
      await pump(tester, '/me/training');
      await pick(tester, 'Each warm-up move', '45 s');
      await pick(tester, 'Rest after warm-up', '2 min');
      await pick(tester, 'Each set', '1:30');
      await pick(tester, 'Rest between sets', '3 min');
      await pick(tester, 'Next set', 'Pyramid');
      await pick(tester, 'Speaker', 'Matilda');
      for (final t in [
        'End each set on time',
        'Start the next set when rest ends',
        'Speak when locked',
        'Halfway',
        'Ten seconds left',
        '3-2-1 countdown',
        'End of rest and set',
      ]) {
        expect(isOn(tester, t), isTrue, reason: t);
        await tap(tester, toggle(t));
        expect(isOn(tester, t), isFalse, reason: t);
      }
      final s = await saved(tester);
      expect((s.warmupSec, s.warmupRestSec, s.setSec, s.restAfterSetSec), (45, 120, 90, 180));
      expect((s.loadStyle, s.voice), (LoadStyle.pyramid, 'matilda'));
      expect((s.finishRepSets, s.autoStartSets, s.lockAlerts), (false, false, false));
      expect(s.cuesOff, Cue.values.toSet());
      // Auto clears the time, it does not save a zero.
      await pick(tester, 'Each set', 'Auto');
      expect((await saved(tester)).setSec, isNull);
      await unmount(tester);
    });
  });

  group('Body and goals', () {
    testWidgets('targets, protein, and calories follow the settings', (tester) async {
      await pump(tester, '/me/body');
      expect(isOn(tester, 'Show targets in Meal'), isTrue);
      await tap(tester, toggle('Show targets in Meal'));
      expect((await saved(tester)).targetsOn, isFalse);

      expect((await saved(tester)).profile.proteinPerKg, isNull);
      await tester.drag(find.byType(StepDial), const Offset(-76 * 2, 0));
      await tester.pumpAndSettle();
      expect((await saved(tester)).profile.proteinPerKg, greaterThan(1.6));
      await tap(tester, find.textContaining('Use the default'));
      expect((await saved(tester)).profile.proteinPerKg, isNull);

      await tap(tester, row('Where these numbers come from'));
      expect(find.byType(SheetBody), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('no energy numbers when calories are hidden', (tester) async {
      await pump(tester, '/me/body', before: (s) => s.setShowEnergy(false));
      expect(find.textContaining('kcal'), findsNothing);
      expect(row('Protein'), findsOneWidget);
      await unmount(tester);
    });
  });

  group('Health', () {
    Future<void> off(SettingsRepository s) async {
      for (final f in HealthFeature.values) {
        await s.setHealth(f.name, false);
      }
    }

    testWidgets('off: it says what it reads and writes before the one button', (tester) async {
      await pump(tester, '/me/health', before: off);
      expect(find.text('Test Health is off'), findsOneWidget);
      final list = tester.getRect(find.textContaining('Read: steps, distance'));
      expect(list.bottom, lessThan(tester.getRect(find.text('Allow all')).top));
      for (final f in HealthFeature.values) {
        expect(isOn(tester, f.label), isFalse);
      }
      expect(find.text('What RepArc sees'), findsNothing);
      expect(demo.health.requested, isEmpty, reason: 'Opening the page asks nothing');
      await unmount(tester);
    });

    testWidgets('partly on: it counts, and Allow all asks only for the rest', (tester) async {
      await pump(tester, '/me/health');
      expect(find.text('8 of 10 types are on'), findsOneWidget);
      await tap(tester, find.text('Allow all'));
      expect(demo.health.requested, [HealthFeature.writeWorkouts, HealthFeature.writeMeals]);
      expect(find.text('Allow all'), findsNothing, reason: 'Nothing is left to ask for');
      expect(find.text('What it reads'), findsOneWidget);
      await tester.pump(const Duration(seconds: 4));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
      await unmount(tester);
    });

    testWidgets('a type asks first, and goes off at once', (tester) async {
      await pump(tester, '/me/health', before: off);
      await tap(tester, toggle('Sleep'));
      expect(find.text('Read sleep?'), findsOneWidget);
      await tap(tester, find.text('Cancel'));
      expect(demo.health.requested, isEmpty);
      expect(isOn(tester, 'Sleep'), isFalse);
      await tap(tester, toggle('Sleep'));
      await tap(tester, find.text('Continue'));
      expect(demo.health.requested, [HealthFeature.sleep]);
      expect((await saved(tester)).health, {'sleep'});
      await tap(tester, toggle('Sleep'));
      expect((await saved(tester)).health, isEmpty);
      expect(find.textContaining('RepArc stopped reading sleep'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('not installed, not on this phone, and no answer each say so', (tester) async {
      demo.health.state = HealthAvailability.needsInstall;
      await pump(tester, '/me/health');
      expect(find.text('Install or update Health Connect'), findsOneWidget);
      expect(find.text('Open Play Store'), findsOneWidget);
      expect(find.byType(SwitchRow), findsNothing);
      await unmount(tester);

      demo.health.state = HealthAvailability.unsupported;
      await pump(tester, '/me/health', filled: false);
      expect(find.text('Test Health is not available'), findsOneWidget);
      expect(find.byType(SwitchRow), findsNothing);
      expect(find.byType(FilledButton), findsNothing);
      await unmount(tester);
    });

    testWidgets('a day without data is not shown as zero', (tester) async {
      demo.health
        ..steps = {}
        ..distance = {}
        ..energy = {}
        ..weight = null;
      await pump(
        tester,
        '/me/health',
        filled: false,
        before: (s) async {
          for (final f in ['steps', 'distance', 'activeEnergy', 'weight']) {
            await s.setHealth(f, true);
          }
        },
      );
      expect(inRow('Steps today', 'No data'), findsOneWidget);
      expect(inRow('Distance today', 'No data'), findsOneWidget);
      expect(inRow('Energy today', 'No data'), findsOneWidget);
      expect(inRow('Latest weight', 'No data in the last 90 days'), findsOneWidget);
      await unmount(tester);
    });
  });

  group('AI connections', () {
    testWidgets('each data type starts off and saves', (tester) async {
      await pump(tester, '/me/ai');
      const names = {
        'Workouts': 'gym',
        'Meals': 'meal',
        'Health data': 'health',
        'Plan suggestions': 'plans',
      };
      for (final MapEntry(key: title, value: scope) in names.entries) {
        expect(isOn(tester, title), isFalse);
        await tap(tester, toggle(title));
        expect((await saved(tester)).aiScopes, contains(scope));
      }
      expect((await saved(tester)).aiScopes, names.values.toSet());
      await unmount(tester);
    });

    testWidgets('the Wi-Fi key is never shown whole, and a copy holds all of it', (tester) async {
      const key = 'rp_wifi_0123456789abcdefghijklmnop';
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String?;
        return null;
      });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      final ai = _FakeAi(
        AiState(
          wifiOn: true,
          wifiUntil: now.add(const Duration(hours: 1)),
          wifiPort: 8787,
          wifiAddresses: const ['192.168.1.20'],
          wifiKey: key,
        ),
      );
      await pump(tester, '/me/ai', ai: () => ai);
      expect(find.text('Open to this network'), findsOneWidget);
      expect(find.textContaining(key), findsNothing);
      expect(find.textContaining('••••'), findsOneWidget);
      expect(find.textContaining('the connection is not encrypted'), findsOneWidget);
      await tap(tester, find.bySemanticsLabel('Copy Access key'));
      expect(copied, key);

      await tap(tester, find.text('New key'));
      await tap(tester, find.text('Cancel'));
      expect(ai.done, isEmpty, reason: 'A new key asks first');
      await tap(tester, find.text('Turn off'));
      expect(ai.done, ['stopWifi']);
      await unmount(tester);
    });

    testWidgets('a sign-in shows its code; removing an app asks first', (tester) async {
      final api = _FakeApi();
      final ai = _FakeAi(AiState(gatewayUrl: api.base), api);
      await pump(tester, '/me/ai', ai: () => ai);
      expect(find.text('Claude wants to connect'), findsOneWidget);
      expect(find.text('KXQP'), findsOneWidget);
      await tap(tester, find.text('Deny'));
      expect(api.done, ['decide r1 false']);
      await tap(tester, find.text('Approve'));
      expect(api.done.last, 'decide r1 true');

      await tap(tester, find.text('Remove'));
      expect(find.text('Remove Codex on laptop?'), findsOneWidget);
      await tap(tester, find.text('Cancel'));
      expect(api.done, hasLength(2));
      await tap(tester, find.text('Remove'));
      await tap(tester, find.widgetWithText(TextButton, 'Remove').last);
      expect(api.done.last, 'revoke a1');

      await tap(tester, row('Forget this gateway'));
      await tap(tester, find.text('Cancel'));
      expect(ai.done, isEmpty);
      await unmount(tester);
    });
  });

  testWidgets('the check-in saves four answers, and not before', (tester) async {
    await pump(tester, '/analytics', filled: false);
    await tap(tester, find.text('Check in'));
    FilledButton save() => tester.widget(find.widgetWithText(FilledButton, 'Save'));
    expect(save().onPressed, isNull);
    for (final a in ['Energy: Fresh', 'Sleep: Good', 'Muscles: A little sore']) {
      await tap(tester, find.bySemanticsLabel(a));
    }
    expect(save().onPressed, isNull, reason: 'One question is open');
    await tap(tester, find.bySemanticsLabel('Mood: Relaxed'));
    await tap(tester, find.text('Save'));
    final c = (await tester.runAsync(() => db.select(db.checkIns).getSingle()))!;
    expect((c.day, c.energy, c.sleep, c.soreness, c.mood, c.unwell), ('2026-03-04', 4, 4, 3, 4, false));
    await unmount(tester);
  });

  testWidgets('Privacy shows every fact', (tester) async {
    await pump(tester, '/me/privacy');
    for (final (title, text) in privacyFacts) {
      expect(find.widgetWithText(SectionTitle, title), findsOneWidget);
      expect(find.text(text), findsOneWidget);
    }
    await unmount(tester);
  });

  group('Export or delete', () {
    Future<int> sessions(WidgetTester tester) async =>
        (await tester.runAsync(() => db.select(db.workoutSessions).get()))!.length;

    testWidgets('deleting asks, then wants the word, and Cancel keeps everything', (tester) async {
      await pump(tester, '/me/data', size: const Size(390, 900));
      final n = await sessions(tester);
      expect(n, greaterThan(0));
      await tap(tester, find.text('Delete all records'));
      expect(find.text('Delete all records?'), findsOneWidget);
      await tap(tester, find.text('Cancel'));
      expect(await sessions(tester), n);

      await tap(tester, find.text('Delete all records'));
      await tap(tester, find.text('Continue'));
      await tester.enterText(find.byType(TextField), 'delete');
      await tap(tester, find.text('Delete all'));
      expect(await sessions(tester), n);
      expect(find.text('Nothing deleted. The text did not match.'), findsOneWidget);

      await tap(tester, find.text('Delete all records'));
      await tap(tester, find.text('Continue'));
      await tester.enterText(find.byType(TextField), 'DELETE');
      await tester.tap(find.text('Delete all'));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
      await tester.pumpAndSettle();
      expect(await sessions(tester), 0);
      await unmount(tester);
    });

    testWidgets('the delete button is red and is not the main button', (tester) async {
      await pump(tester, '/me/data');
      final delete = find.widgetWithText(OutlinedButton, 'Delete all records');
      expect(delete, findsOneWidget);
      final style = DefaultTextStyle.of(tester.element(find.text('Delete all records'))).style;
      expect(style.color, Theme.of(tester.element(delete)).colorScheme.error);
      await unmount(tester);
    });

    testWidgets('an export that fails says the records are safe', (tester) async {
      await pump(tester, '/me/data');
      expect(find.textContaining('It is not encrypted'), findsOneWidget);
      await tester.tap(find.text('Export my records'));
      // The test has no share sheet, so the export cannot end well.
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump();
      }
      await tester.pumpAndSettle();
      expect(find.text('Export failed. Your records are not changed. Try again.'), findsOneWidget);
      expect(find.text('Export my records'), findsOneWidget, reason: 'The button works again');
      await unmount(tester);
    });
  });

  group('no overflow, on a narrow phone and with large text:', () {
    for (final (name, at) in [
      ('Me', '/me'),
      for (final p in [
        'body',
        'training',
        'health',
        'privacy',
        'data',
        'backup',
        'updates',
        'ai',
        'ai/file',
        'ai/setup',
      ])
        (p, '/me/$p'),
    ]) {
      testWidgets(name, (tester) async {
        await pump(tester, at, size: const Size(340, 9000));
        await unmount(tester);
        await pump(tester, at, size: const Size(340, 16000), text: 2, filled: false);
        await unmount(tester);
      });
    }

    testWidgets('AI connections with both ways on, and a plan to review', (tester) async {
      final api = _FakeApi();
      final on = AiState(
        wifiOn: true,
        wifiUntil: now.add(const Duration(hours: 1)),
        wifiPort: 8787,
        wifiAddresses: const ['192.168.100.120'],
        wifiKey: 'rp_wifi_0123456789abcdefghijklmnop',
        gatewayUrl: Uri.parse('https://a-long-gateway-name-for-a-person.vercel.app'),
        onlineOn: true,
        onlineUntil: now.add(const Duration(hours: 1)),
        relay: RelayStatus.retrying,
        activity: [ActivityEntry(at: now, tool: 'get_health_summary', client: 'Claude', via: 'online', ok: false)],
      );
      late String id;
      Future<void> propose(SettingsRepository _) async {
        final box = ProviderContainer(
          overrides: [
            databaseProvider.overrideWithValue(db),
            clockProvider.overrideWithValue(() => now),
            libraryProvider.overrideWith((ref) async => library),
          ],
        );
        id = await box
            .read(proposalRepoProvider)
            .create(
              kind: ProposalKind.mealPlan,
              client: 'Claude',
              via: 'wifi',
              summary: 'One day of meals with a little more protein than your last two weeks.',
              payload: {
                'meals': [
                  {
                    'date': '2026-03-05',
                    'slot': 'breakfast',
                    'name': 'Oats with milk, banana, and peanut butter',
                    'amount': 1,
                    'unit': 'bowl',
                    'energy_kcal': 520,
                    'protein_g': 24,
                    'carbs_g': 70,
                    'fat_g': 16,
                  },
                ],
              },
            );
        box.dispose();
      }

      for (final (text, before) in [(1.0, propose), (2.0, null)]) {
        await pump(
          tester,
          '/me/ai',
          size: const Size(340, 12000),
          text: text,
          filled: false,
          ai: () => _FakeAi(on, api),
          before: before,
        );
        expect(row('Meal plan from Claude'), findsOneWidget);
        await unmount(tester);
        await pump(tester, '/me/ai/proposal/$id', size: const Size(340, 6000), text: text, filled: false);
        expect(inRow('Oats with milk, banana, and peanut butter', '520 kcal'), findsOneWidget);
        await unmount(tester);
      }
    });

    testWidgets('the sheets', (tester) async {
      Future<void> close() async {
        // The phone's back closes it. With large text a sheet can fill the
        // screen, so there is no page left above it to tap.
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byType(SheetBody), findsNothing);
      }

      for (final text in [1.0, 1.6]) {
        await pump(tester, '/me', size: const Size(340, 740), text: text, filled: text == 1);
        await tap(tester, find.text('Change'));
        await close();
        for (final r in ['Goal', if (text == 1) 'Training days', if (text == 1) 'Experience', 'Diet', 'Activity']) {
          for (var i = 0; i < 40 && row(r).evaluate().isEmpty; i++) {
            await tester.drag(find.byType(Scrollable).first, const Offset(0, -200));
            await tester.pump();
          }
          await show(tester, row(r).first);
          await tap(tester, row(r).first);
          expect(find.byType(SheetBody), findsOneWidget, reason: r);
          await close();
        }
        await unmount(tester);
      }
    });
  });
}

/// An AI controller that holds still in one state and notes what was asked.
class _FakeAi extends AiController {
  _FakeAi(this.fixed, [this._api]);
  final AiState fixed;
  final GatewayApi? _api;
  final done = <String>[];

  @override
  AiState build() => fixed;
  @override
  Future<GatewayApi?> api() async => _api;
  @override
  Future<void> stopWifi() async => done.add('stopWifi');
  @override
  Future<void> rotateWifiKey() async => done.add('rotateWifiKey');
  @override
  Future<void> forgetGateway() async => done.add('forgetGateway');
}

class _FakeApi extends GatewayApi {
  _FakeApi() : super(Uri.parse('https://gateway.example'), 'owner');
  final done = <String>[];

  @override
  Future<GatewayState> state() async => GatewayState(
    requests: const [SignInRequest(id: 'r1', client: 'Claude', match: 'KXQP', returnsTo: 'claude.ai')],
    apps: [GatewayApp(id: 'a1', name: 'Codex on laptop', kind: 'key', createdAt: DateTime(2026, 3))],
  );
  @override
  Future<void> decide(String requestId, {required bool approve}) async => done.add('decide $requestId $approve');
  @override
  Future<void> revoke(String appId) async => done.add('revoke $appId');
}
