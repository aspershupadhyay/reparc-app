import 'dart:async';
import 'dart:io';

import 'package:geolocator/geolocator.dart' show Geolocator;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/chalk.dart';
import '../../core/clock.dart';
import '../../core/dates.dart';
import '../../core/format.dart';
import '../../core/palette.dart';
import '../../core/tokens.dart';
import '../../core/widgets.dart';
import '../../data/body_repository.dart';
import '../../data/providers.dart';
import '../../health/health_service.dart';
import '../../health/health_sync.dart';
import '../../health/live_steps.dart';

final healthAvailabilityProvider = FutureProvider.autoDispose(
  (ref) => ref.watch(healthSourceProvider).availability(),
);

/// Today's values from the health store.
typedef HealthToday = ({int? steps, double? distance, double? energy, WeightReading? weight});

/// Today's values for the types the user switched on. Read live from the
/// platform; RepArc does not copy them into its database. Each type is read
/// on its own, so one failure never hides the others. The values are read
/// again when the app comes back, and while a screen shows them: every 5
/// minutes with Live steps on (the step sensor counts in between), else
/// every minute.
final healthTodayProvider = FutureProvider.autoDispose<HealthToday>((ref) async {
  final s = ref.watch(currentSettingsProvider);
  final h = ref.watch(healthSourceProvider);
  final timer = Timer(Duration(minutes: s.liveSteps ? 5 : 1), ref.invalidateSelf);
  final life = AppLifecycleListener(onResume: ref.invalidateSelf);
  ref.onDispose(() {
    timer.cancel();
    life.dispose();
  });
  final today = dayOf(ref.read(clockProvider)());
  final key = dayKey(today);
  bool on(HealthFeature f) => s.health.contains(f.name);
  // Shown as "no data" on failure; never as zero.
  Future<T?> read<T>(HealthFeature f, Future<T?> Function() get) async {
    if (!on(f)) return null;
    try {
      return await get();
    } catch (_) {
      return null;
    }
  }

  final (steps, distance, energy, weight) = await (
    read(HealthFeature.steps, () async => (await h.dailySteps(today, today))[key]),
    read(HealthFeature.distance, () async => (await h.dailyDistance(today, today))[key]),
    read(HealthFeature.activeEnergy, () async => (await h.dailyActiveEnergy(today, today))[key]),
    read(HealthFeature.weight, () => h.latestWeight(addDays(today, 1))),
  ).wait;
  return (steps: steps, distance: distance, energy: energy, weight: weight);
});

/// Steps, distance, and active energy for each day of a range, for
/// Analytics. Keyed by (first day, last day). Read live, never stored.
typedef HealthDays = ({Map<String, int>? steps, Map<String, double>? distance, Map<String, double>? energy});

final healthDaysProvider = FutureProvider.autoDispose.family<HealthDays, (DateTime, DateTime)>((ref, range) async {
  final s = ref.watch(currentSettingsProvider);
  final h = ref.watch(healthSourceProvider);
  final life = AppLifecycleListener(onResume: ref.invalidateSelf);
  ref.onDispose(life.dispose);
  Future<Map<String, T>?> read<T>(HealthFeature f, Future<Map<String, T>> Function() get) async {
    if (!s.health.contains(f.name)) return null;
    try {
      return await get();
    } catch (_) {
      return null;
    }
  }

  final (steps, distance, energy) = await (
    read(HealthFeature.steps, () => h.dailySteps(range.$1, range.$2)),
    read(HealthFeature.distance, () => h.dailyDistance(range.$1, range.$2)),
    read(HealthFeature.activeEnergy, () => h.dailyActiveEnergy(range.$1, range.$2)),
  ).wait;
  return (steps: steps, distance: distance, energy: energy);
});

/// Why RepArc asks for [f], in the words of this page and of the question
/// before the system's own sheet. Each line names what the app does with it.
String healthPurpose(HealthFeature f) => switch (f) {
  HealthFeature.steps => 'Your day on Home, and your step line',
  HealthFeature.distance => 'How far you moved, next to your steps',
  HealthFeature.activeEnergy => 'The energy you burned by moving',
  HealthFeature.weight => 'Your weight line, with the weights you log here',
  HealthFeature.sleep => 'How long and how regularly you sleep, and readiness',
  HealthFeature.restingHeart => 'Your week against your own normal, for readiness',
  HealthFeature.heartVariability => 'Your week against your own normal, for readiness',
  HealthFeature.heartRate => 'Zones in your workouts, runs, walks, and rides',
  HealthFeature.writeWorkouts => 'Finished workouts, runs, walks, and rides, with their times',
  HealthFeature.writeMeals => 'Meals you mark as eaten: energy, protein, carbs, and fat',
};

/// Me → Health (handbook section 9, D-020, D-041): what is read and why,
/// what is written, and how to turn each one off.
class HealthScreen extends ConsumerWidget {
  const HealthScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final health = ref.watch(healthSourceProvider);
    final store = health.platformName;
    return AppPage(
      title: 'Health',
      back: true,
      children: [
        const PageTitle('Health', sub: 'Everything here is optional.'),
        ...ref
            .watch(healthAvailabilityProvider)
            .when(
              loading: () => const [SizedBox(height: 240)],
              error: (_, _) => [
                _Note(
                  title: '$store did not answer',
                  text: 'RepArc could not ask if it is available.',
                  action: FilledButton(
                    onPressed: () => ref.invalidate(healthAvailabilityProvider),
                    child: const Text('Try again'),
                  ),
                ),
              ],
              data: (a) => switch (a) {
                HealthAvailability.available => _types(context, ref),
                HealthAvailability.needsInstall => [
                  _Note(
                    title: 'Install or update Health Connect',
                    text: 'Android needs the Health Connect app before RepArc can connect.',
                    action: FilledButton(onPressed: health.install, child: const Text('Open Play Store')),
                  ),
                ],
                HealthAvailability.unsupported => [
                  _Note(
                    title: '$store is not available',
                    text: Platform.isAndroid
                        ? 'Health Connect needs Android 9 or later with Google Play services.'
                        : 'This device has no Health app.',
                  ),
                ],
              },
            ),
        const SizedBox(height: Space.xl),
        Text('Workouts, food, and weight all work without this.', style: t.bodySmall),
      ],
    );
  }

  List<Widget> _types(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final p = context.pal;
    final health = ref.watch(healthSourceProvider);
    final store = health.platformName;
    final s = ref.watch(currentSettingsProvider);
    bool on(HealthFeature f) => s.health.contains(f.name);
    final reads = [
      for (final f in HealthFeature.values)
        if (!f.writes) f,
    ];
    final writes = [
      for (final f in HealthFeature.values)
        if (f.writes) f,
    ];
    final n = HealthFeature.values.where(on).length, all = HealthFeature.values.length;
    Text soft(String s) => Text(s, style: t.bodyLarge?.copyWith(color: p.inkSoft));

    Widget row(HealthFeature f, bool last) => SwitchRow(
      title: f.label,
      sub: healthPurpose(f),
      value: on(f),
      onChanged: (v) => _toggle(context, ref, f, v),
      last: last,
    );

    return [
      if (n < all) ...[
        SectionTitle(
          n == 0 ? '$store is off' : '$n of $all types are on',
          top: Space.xl,
        ),
        // The list comes before the question (Google Play's rule for a
        // prominent disclosure).
        soft(
          'Read: steps, distance, active energy, body weight, sleep, heart rate, resting heart rate, and heart rate '
          'variability. '
          'Write: finished workouts, runs, walks, and rides, and meals you mark as eaten. '
          '$store shows one screen with every type. Untick any you do not want.',
        ),
        const SizedBox(height: Space.l),
        FilledButton(onPressed: () => _connectAll(context, ref), child: const Text('Allow all')),
      ],
      SectionTitle(
        'What it reads',
        top: n < all ? Space.section : Space.xl,
        sub: 'Read only, and used on this phone. RepArc does not copy it into your records.',
      ),
      for (final f in reads) row(f, f == reads.last),
      const SizedBox(height: Space.s),
      Text(
        'An AI app you connect can ask for steps, distance, active energy, and body weight if you allow that in '
        'AI connections. It can never ask for sleep or heart data.',
        style: t.bodySmall,
      ),
      if (on(HealthFeature.steps)) ...[const SectionTitle('While you walk'), const _LiveSteps()],
      const SectionTitle('What it writes'),
      for (final f in writes) row(f, f == writes.last),
      const SizedBox(height: Space.s),
      Text(
        'Only what you finish after you switch writing on, once each. '
        'Edits made later are not sent. Change them in $store.',
        style: t.bodySmall,
      ),
      if (reads.any(on)) const _Today(),
      const SectionTitle('Turn it off'),
      soft(
        'Switch a type off and RepArc stops using it at once. To take the permission away too, open $store.',
      ),
      const SizedBox(height: Space.l),
      OutlinedButton(
        onPressed: () => launchUrl(
          Uri.parse(Platform.isIOS ? 'x-apple-health://' : 'market://details?id=com.google.android.apps.healthdata'),
          mode: LaunchMode.externalApplication,
        ),
        style: OutlinedButton.styleFrom(minimumSize: const Size(minTarget, 56)),
        child: Text('Open $store'),
      ),
    ];
  }

  Future<void> _toggle(BuildContext context, WidgetRef ref, HealthFeature f, bool on) async {
    final health = ref.read(healthSourceProvider);
    final repo = ref.read(settingsRepoProvider);
    if (!on) {
      await repo.setHealth(f.name, false);
      if (context.mounted) {
        showMessage(
          context,
          'RepArc stopped ${f.writes ? 'writing' : 'reading'} ${f.label.toLowerCase()}. '
          'To remove the permission too, open ${health.platformName}.',
        );
      }
      return;
    }
    final go = await confirmAction(
      context,
      title: '${f.access} ${f.label.toLowerCase()}?',
      body:
          '${healthPurpose(f)}.\n\n${health.platformName} will ask you next. Allow only "${f.label}". '
          'You can turn this off here or in ${health.platformName} at any time.',
      confirmLabel: 'Continue',
    );
    if (!go) return;
    try {
      await health.request(f);
      await repo.setHealth(f.name, true);
      ref.invalidate(healthTodayProvider);
      if (f.writes) unawaited(ref.read(healthSyncProvider).run());
    } catch (_) {
      if (context.mounted) showMessage(context, '${health.platformName} could not open. Try again.');
    }
  }

  /// One system sheet for every type that is still off (owner request,
  /// 2026-11-08). The words above the button list each type first.
  Future<void> _connectAll(BuildContext context, WidgetRef ref) async {
    final health = ref.read(healthSourceProvider);
    final repo = ref.read(settingsRepoProvider);
    final s = ref.read(currentSettingsProvider);
    final off = [
      for (final f in HealthFeature.values)
        if (!s.health.contains(f.name)) f,
    ];
    try {
      final granted = await health.requestAll(off);
      for (final f in granted) {
        await repo.setHealth(f.name, true);
      }
      ref.invalidate(healthTodayProvider);
      if (granted.any((f) => f.writes)) unawaited(ref.read(healthSyncProvider).run());
      if (!context.mounted) return;
      final missed = off.length - granted.length;
      showMessage(
        context,
        missed == 0
            ? 'Connected ${granted.length} types.'
            : 'Connected ${granted.length} of ${off.length} types. Switch on the others below if you want them.',
      );
    } catch (_) {
      if (context.mounted) showMessage(context, '${health.platformName} could not open. Try again.');
    }
  }
}

/// The page when there is nothing to switch.
class _Note extends StatelessWidget {
  const _Note({required this.title, required this.text, this.action});
  final String title;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SectionTitle(title, top: Space.xl),
      Text(text, style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: context.pal.inkSoft)),
      if (action != null) ...[const SizedBox(height: Space.l), action!],
    ],
  );
}

class _LiveSteps extends ConsumerWidget {
  const _LiveSteps();

  @override
  Widget build(BuildContext context, WidgetRef ref) => SwitchRow(
    title: 'Live steps',
    sub:
        'Counts each step while RepArc is open, with your phone\'s step sensor. Nothing is saved. '
        '${Platform.isIOS ? 'Needs Motion & Fitness.' : 'Needs Physical activity.'}',
    value: ref.watch(currentSettingsProvider).liveSteps,
    last: true,
    onChanged: (on) async {
      final repo = ref.read(settingsRepoProvider);
      if (!on) return repo.setLiveSteps(false);
      final allowed = await ref.read(stepSensorProvider).request();
      if (allowed) return repo.setLiveSteps(true);
      if (context.mounted) {
        showMessage(
          context,
          'Live steps needs the ${Platform.isIOS ? 'Motion & Fitness' : 'Physical activity'} permission.',
          actionLabel: 'Settings',
          onAction: Geolocator.openAppSettings,
        );
      }
    },
  );
}

/// What the health store gives today, so the user can see that it works.
class _Today extends ConsumerWidget {
  const _Today();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final s = ref.watch(currentSettingsProvider);
    final store = ref.watch(healthSourceProvider).platformName;
    final v = ref.watch(healthTodayProvider).value;
    final steps = ref.watch(liveStepsProvider).steps ?? v?.steps;
    const none = 'No data';
    final rows = [
      if (s.health.contains(HealthFeature.steps.name)) ('Steps today', steps == null ? none : fmtNum(steps)),
      if (s.health.contains(HealthFeature.distance.name))
        ('Distance today', fmtDistance(v?.distance, s.distanceUnit) ?? none),
      if (s.health.contains(HealthFeature.activeEnergy.name))
        ('Energy today', v?.energy == null ? none : '${fmtNum(v!.energy, maxDecimals: 0)} kcal'),
      if (s.health.contains(HealthFeature.weight.name))
        (
          'Latest weight',
          v?.weight == null
              ? 'No data in the last 90 days'
              : '${fmtNum(fromKg(v!.weight!.kg, s.loadUnit))} ${s.loadUnit}, ${v.weight!.source}',
        ),
    ];
    if (rows.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionTitle('What RepArc sees'),
        for (final (i, (name, value)) in rows.indexed) LineRow(title: name, value: value, last: i == rows.length - 1),
        const SizedBox(height: Space.s),
        Text(
          Platform.isIOS
              ? '"No data" can also mean that access was not allowed. $store does not tell apps.'
              : '"No data" can also mean that access was taken away in $store.',
          style: t.bodySmall,
        ),
      ],
    );
  }
}
