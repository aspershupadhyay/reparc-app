import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/clock.dart';
import '../../core/dates.dart';
import '../../data/analytics_repository.dart';
import '../../data/providers.dart';
import '../../domain/analytics.dart';
import '../../domain/body_trend.dart';
import '../../domain/findings.dart';
import '../../domain/heart.dart';
import '../../domain/lifts.dart';
import '../../domain/load.dart';
import '../../domain/nutrition.dart';
import '../../domain/readiness.dart';
import '../../domain/sleep.dart';
import '../../domain/stats.dart';
import '../../domain/targets.dart';
import '../../health/health_service.dart';

/// What Analytics reads, one provider for each source, so a slow health
/// store never holds back the app's own records (handbook 6.6).
///
/// Health values are read live and kept in memory for a few minutes. They
/// are never written to RepArc's database.

final todayProvider = Provider.autoDispose<DateTime>((ref) => dayOf(ref.watch(clockProvider)()));

/// Keeps a health read for a while after its screen closes, and reads again
/// when the app comes back to the front.
void _keep(Ref ref, [Duration time = const Duration(minutes: 5)]) {
  final link = ref.keepAlive();
  Timer? timer;
  ref.onCancel(() => timer = Timer(time, link.close));
  ref.onResume(() => timer?.cancel());
  final life = AppLifecycleListener(onResume: ref.invalidateSelf);
  ref.onDispose(() {
    timer?.cancel();
    life.dispose();
  });
}

/// Sleep, resting heart rate, and heart rate variability.
class Recovery {
  const Recovery({
    this.nights = const [],
    this.resting = const {},
    this.variability = const {},
    this.on = const {},
    this.failed = false,
  });
  final List<SleepNight> nights;
  final Map<DateTime, double> resting;
  final Map<DateTime, double> variability;

  /// Types the person shares.
  final Set<HealthFeature> on;

  /// A read failed. The screen says so; it never shows zero.
  final bool failed;

  bool has(HealthFeature f) => on.contains(f);
}

Map<DateTime, double> _byDate(Map<String, double> m) => {for (final e in m.entries) parseDayKey(e.key): e.value};

/// The last [days] days of recovery data.
final recoveryProvider = FutureProvider.autoDispose.family<Recovery, int>((ref, days) async {
  final shared = ref.watch(currentSettingsProvider.select((s) => s.health));
  final h = ref.watch(healthSourceProvider);
  final today = ref.watch(todayProvider), from = addDays(today, -(days - 1));
  _keep(ref);
  final on = {
    for (final f in HealthFeature.values)
      if (f.isRecovery && shared.contains(f.name)) f,
  };
  var failed = false;
  Future<T> read<T>(HealthFeature f, T none, Future<T> Function() get) async {
    if (!on.contains(f)) return none;
    try {
      return await get();
    } catch (_) {
      failed = true;
      return none;
    }
  }

  final (spans, resting, variability) = await (
    read(HealthFeature.sleep, const <SleepSpan>[], () => h.sleep(from, today)),
    read(HealthFeature.restingHeart, const <String, double>{}, () => h.dailyResting(from, today)),
    read(HealthFeature.heartVariability, const <String, double>{}, () => h.dailyVariability(from, today)),
  ).wait;
  return Recovery(
    nights: nightsFrom(spans),
    resting: _byDate(resting),
    variability: _byDate(variability),
    on: on,
    failed: failed,
  );
});

/// Days the readiness signals need: this week and the 60 days before it.
const recoveryDays = baselineDays + 14;

final checkInsProvider = StreamProvider.autoDispose<List<CheckIn>>(
  (ref) => ref.watch(bodyRepoProvider).watchCheckIns(addDays(ref.watch(todayProvider), -(recoveryDays - 1))),
);

/// Finished workouts and activities of the last [days] days.
final workProvider = StreamProvider.autoDispose.family<List<WorkDone>, int>(
  (ref, days) => ref.watch(analyticsRepoProvider).watchWork(addDays(ref.watch(todayProvider), -(days - 1))),
);

/// This week's training load against the four weeks before.
final loadCompareProvider = Provider.autoDispose<AsyncValue<LoadCompare>>((ref) {
  final today = ref.watch(todayProvider);
  return ref.watch(workProvider(35)).whenData((w) => compareLoad([for (final x in w) x.asLoad], today));
});

/// Today's signals. It shows what the phone's own records say at once, and
/// adds the health signals when they arrive.
final readinessProvider = Provider.autoDispose<AsyncValue<Readiness>>((ref) {
  final checkIns = ref.watch(checkInsProvider), load = ref.watch(loadCompareProvider);
  final health = ref.watch(recoveryProvider(recoveryDays));
  if (checkIns.isLoading && !checkIns.hasValue ||
      load.isLoading && !load.hasValue ||
      health.isLoading && !health.hasValue) {
    return const AsyncLoading();
  }
  final r = health.value ?? const Recovery();
  return AsyncData(
    readinessOf(
      ReadinessInput(
        today: ref.watch(todayProvider),
        age: ref.watch(currentSettingsProvider.select((s) => s.profile.ageYears)),
        checkIns: checkIns.value ?? const [],
        nights: r.nights,
        hrvMs: r.variability,
        restingBpm: r.resting,
        load: load.value,
        hasSleepSource: r.has(HealthFeature.sleep),
        hasHrvSource: r.has(HealthFeature.heartVariability),
        hasRestingSource: r.has(HealthFeature.restingHeart),
      ),
    ),
  );
});

// --------------------------------------------------------------------- Heart

/// Heart rate from [start] to [end], minute by minute. Empty when the type is
/// off or nothing was recorded.
final beatsProvider = FutureProvider.autoDispose.family<List<Beat>, (DateTime, DateTime)>((ref, span) async {
  final on = ref.watch(currentSettingsProvider.select((s) => s.health.contains(HealthFeature.heartRate.name)));
  if (!on) return const [];
  _keep(ref, const Duration(minutes: 20));
  try {
    return await ref.watch(healthSourceProvider).heart(span.$1, span.$2);
  } catch (_) {
    return const [];
  }
});

/// One workout or activity with its heart rate worked out.
class WorkHeart {
  const WorkHeart(this.work, this.beats, this.coverage);
  final WorkDone work;
  final List<Beat> beats;

  /// Share of the time that has readings.
  final double coverage;

  bool get usable => coverage >= minBeatCoverage;
  double? get average => beats.isEmpty ? null : beats.fold(0.0, (a, b) => a + b.bpm) / beats.length;
  double? get highest => beats.isEmpty ? null : beats.map((b) => b.bpm).reduce((a, b) => a > b ? a : b);
}

/// Everything the Heart view shows for the last [days] days.
class HeartSummary {
  const HeartSummary({
    required this.works,
    required this.max,
    required this.zones,
    required this.minutesByDay,
    required this.perBeat,
    required this.measured,
  });
  final List<WorkHeart> works;
  final MaxRate? max;

  /// Time in each zone, over the workouts with enough readings.
  final Map<HeartZone, Duration> zones;

  /// Active minutes a day. A day without any workout has no entry.
  final Map<DateTime, ActiveMinutes> minutesByDay;

  /// Metres for each heartbeat, for each run, walk, or ride.
  final List<(WorkDone, double)> perBeat;

  /// Workouts whose zones are measured.
  final int measured;

  ActiveMinutes minutesIn(DateTime from, DateTime to) => minutesByDay.entries
      .where((e) => !e.key.isBefore(from) && !e.key.isAfter(to))
      .fold(ActiveMinutes.none, (a, e) => a + e.value);
}

/// Works out [HeartSummary] from workouts and their readings.
HeartSummary heartSummary(List<WorkHeart> works, {required int? age}) {
  double? top;
  DateTime? at;
  for (final w in works) {
    if (!w.usable) continue;
    final h = w.highest;
    if (h != null && h <= 220 && (top == null || h > top)) (top, at) = (h, w.work.day);
  }
  final max = maxRate(age: age, measured: top, at: at);
  final zones = <HeartZone, Duration>{}, minutes = <DateTime, ActiveMinutes>{};
  final perBeat = <(WorkDone, double)>[];
  var measured = 0;
  for (final w in works) {
    final x = w.work;
    ActiveMinutes? m;
    if (w.usable && max != null) {
      measured++;
      zoneTimes(w.beats, max.bpm, end: x.end).forEach((z, d) => zones[z] = (zones[z] ?? Duration.zero) + d);
      m = minutesFromHeart(w.beats, max.bpm, end: x.end);
    } else if (x.kind != null && x.metres != null) {
      m = minutesFromSpeed(x.kind!, metres: x.metres!, moving: x.moving);
    }
    if (m != null) minutes[x.day] = (minutes[x.day] ?? ActiveMinutes.none) + m;
    if (w.usable && x.kind != null && x.metres != null) {
      final v = metresPerBeat(metres: x.metres!, moving: x.moving, beats: w.beats);
      if (v != null) perBeat.add((x, v));
    }
  }
  return HeartSummary(
    works: works,
    max: max,
    zones: zones,
    minutesByDay: minutes,
    perBeat: perBeat,
    measured: measured,
  );
}

final heartProvider = FutureProvider.autoDispose.family<HeartSummary, int>((ref, days) async {
  final age = ref.watch(currentSettingsProvider.select((s) => s.profile.ageYears));
  final works = await ref.watch(workProvider(days).future);
  final out = <WorkHeart>[];
  // A few at a time: the health store limits how fast an app may read.
  for (var i = 0; i < works.length; i += 4) {
    final part = works.skip(i).take(4).toList();
    final beats = await Future.wait([for (final w in part) ref.watch(beatsProvider((w.start, w.end)).future)]);
    for (final (j, w) in part.indexed) {
      out.add(WorkHeart(w, beats[j], beatCoverage(beats[j], w.start, w.end)));
    }
  }
  return heartSummary(out, age: age);
});

// ------------------------------------------------------------- Body and food

/// Weight per day in kg: what the person logged, and the health store on
/// days without an entry.
final weightByDayProvider = FutureProvider.autoDispose.family<Map<DateTime, double>, int>((ref, days) {
  final today = ref.watch(todayProvider);
  return ref.watch(weightBetweenProvider((addDays(today, -(days - 1)), today)).future);
});

/// The same, for any two days. Every page reads weight from here, so two
/// pages never show different numbers for one day.
final weightBetweenProvider = FutureProvider.autoDispose.family<Map<DateTime, double>, (DateTime, DateTime)>((
  ref,
  span,
) async {
  final (from, to) = span;
  final logged = await ref.watch(weightsProvider.future);
  final out = <DateTime, double>{};
  if (ref.watch(currentSettingsProvider.select((s) => s.health.contains(HealthFeature.weight.name)))) {
    try {
      out.addAll(_byDate(await ref.watch(healthSourceProvider).dailyWeight(from, to)));
    } catch (_) {
      // The logged weights still show.
    }
  }
  for (final w in logged) {
    final day = parseDayKey(w.day);
    if (day.isBefore(from) || day.isAfter(to)) continue;
    out[day] = w.unit == 'lb' ? w.value * 0.45359237 : w.value;
  }
  return Map.fromEntries(out.entries.toList()..sort((a, b) => a.key.compareTo(b.key)));
});

/// Energy eaten a day in kcal, for days with food marked as eaten.
final energyByDayProvider = FutureProvider.autoDispose.family<Map<DateTime, double>, int>((ref, days) async {
  final today = ref.watch(todayProvider);
  final s = await ref.watch(progressProvider((addDays(today, -(days - 1)), today)).future);
  return {
    for (final e in s.nutritionByDay.entries) parseDayKey(e.key): ?e.value.energyKcal.value,
  };
});

final maintenanceProvider = FutureProvider.autoDispose<RealMaintenance?>((ref) async {
  final kcal = await ref.watch(energyByDayProvider(29).future);
  final kg = await ref.watch(weightByDayProvider(29).future);
  final p = ref.watch(currentSettingsProvider.select((s) => s.profile));
  return realMaintenance(
    kcalByDay: kcal,
    kgByDay: kg,
    today: ref.watch(todayProvider),
    restingKcal: p.isComplete ? maintenanceEnergy(p) / p.activity!.factor : null,
  );
});

/// The sentences on the Today view.
final findingsProvider = FutureProvider.autoDispose<List<Finding>>((ref) async {
  final settings = ref.watch(currentSettingsProvider);
  final today = ref.watch(todayProvider), weekAgo = addDays(today, -6);
  final quarter = await ref.watch(progressProvider((addDays(today, -89), today)).future);
  final work = await ref.watch(workProvider(35).future);
  final recovery = await ref.watch(recoveryProvider(recoveryDays).future);
  final kg = await ref.watch(weightByDayProvider(29).future);
  final week = [
    for (final w in work)
      if (!w.day.isBefore(weekAgo)) w,
  ];
  final heart = week.any((w) => !w.isLift) ? await ref.watch(heartProvider(7).future) : null;
  final protein = settings.targets.where((t) => t.nutrient == Nutrient.protein).firstOrNull;
  return findingsOf(
    FindingInput(
      today: today,
      age: settings.profile.ageYears,
      unit: settings.loadUnit,
      goal: settings.profile.goal,
      lifts: liftLines(quarter.sets, unit: settings.loadUnit),
      load: compareLoad([for (final w in work) w.asLoad], today),
      nights: recovery.nights,
      pace: weightPace(kg, today: today),
      proteinHit: protein == null
          ? null
          : daysOnTarget(
              {
                for (final e in quarter.nutritionByDay.entries)
                  if (!parseDayKey(e.key).isBefore(weekAgo) && e.key != dayKey(today)) e.key: e.value,
              },
              Nutrient.protein,
              protein.amount,
            ),
      minutes: heart?.minutesIn(weekAgo, today),
      strengthDays: {
        for (final w in week)
          if (w.isLift) w.day,
      }.length,
      unrated: week.where((w) => w.effort == null).length,
      workouts: week.length,
    ),
  );
});
