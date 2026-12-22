import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:health/health.dart';

import '../domain/heart.dart';
import '../domain/sleep.dart';
import '../domain/track.dart';

/// One health feature the user can switch on by itself (handbook 9.2).
///
/// Each feature names one data type, whether RepArc reads or writes it, and
/// why. RepArc asks the operating system for that type only when the user
/// switches the feature on. Sleep and heart types are read only, and are
/// never shared with an AI app ([aiReadable]; D-041). Location, blood
/// values, cycle, and clinical records are not requested (handbook 9.3).
enum HealthFeature {
  steps(
    'Steps',
    'Read',
    'Shows today\'s steps on Home and in your AI summary.',
    HealthDataType.STEPS,
    HealthDataAccess.READ,
  ),
  distance(
    'Distance',
    'Read',
    'Shows how far you walked and ran each day, next to your steps.',
    HealthDataType.DISTANCE_DELTA,
    HealthDataAccess.READ,
  ),
  activeEnergy(
    'Active energy',
    'Read',
    'Shows energy burned through activity next to the energy you ate.',
    HealthDataType.ACTIVE_ENERGY_BURNED,
    HealthDataAccess.READ,
  ),
  weight(
    'Body weight',
    'Read',
    'Shows your latest weight so meal targets can use it. RepArc does not write weight.',
    HealthDataType.WEIGHT,
    HealthDataAccess.READ,
  ),
  sleep(
    'Sleep',
    'Read',
    'Shows how long and how regularly you sleep, and uses it for readiness.',
    HealthDataType.SLEEP_ASLEEP,
    HealthDataAccess.READ,
  ),
  restingHeart(
    'Resting heart rate',
    'Read',
    'Compares your week with your own normal, for readiness.',
    HealthDataType.RESTING_HEART_RATE,
    HealthDataAccess.READ,
  ),
  heartVariability(
    'Heart rate variability',
    'Read',
    'Compares your week with your own normal, for readiness.',
    HealthDataType.HEART_RATE_VARIABILITY_RMSSD,
    HealthDataAccess.READ,
  ),
  heartRate(
    'Heart rate',
    'Read',
    'Shows your zones in workouts, runs, walks, and rides.',
    HealthDataType.HEART_RATE,
    HealthDataAccess.READ,
  ),
  writeWorkouts(
    'Workouts',
    'Write',
    'Saves each finished workout as strength training, and each run, walk, or ride as that activity, with its start and end time.',
    HealthDataType.WORKOUT,
    HealthDataAccess.WRITE,
  ),
  writeMeals(
    'Nutrition',
    'Write',
    'Saves meals you mark as eaten with their energy, protein, carbohydrate, and fat values.',
    HealthDataType.NUTRITION,
    HealthDataAccess.WRITE,
  );

  const HealthFeature(this.label, this.access, this.purpose, this._type, this.permission);

  final String label;

  /// 'Read' or 'Write', shown to the user before the system sheet opens.
  final String access;
  final String purpose;
  final HealthDataType _type;

  /// The platform's type. Apple Health keeps walking and running distance
  /// as its own type; Health Connect has one distance type.
  ///
  /// Apple Health keeps heart rate variability as SDNN, Health Connect as
  /// RMSSD. The app never compares the two.
  HealthDataType get type => !Platform.isIOS
      ? _type
      : switch (this) {
          HealthFeature.distance => HealthDataType.DISTANCE_WALKING_RUNNING,
          HealthFeature.heartVariability => HealthDataType.HEART_RATE_VARIABILITY_SDNN,
          _ => _type,
        };
  final HealthDataAccess permission;

  bool get writes => permission == HealthDataAccess.WRITE;

  /// Types the AI health tool may return when the user allows it. Sleep and
  /// heart data stay out: that needs its own decision (D-041).
  bool get aiReadable => switch (this) {
    steps || distance || activeEnergy || weight => true,
    _ => false,
  };

  /// Sleep and heart types, which the readiness signals use.
  bool get isRecovery => switch (this) {
    sleep || restingHeart || heartVariability || heartRate => true,
    _ => false,
  };
}

enum HealthAvailability {
  /// Apple Health or Health Connect can be used.
  available,

  /// Android: Health Connect must be installed or updated first.
  needsInstall,

  /// This device has no supported health store (for example an iPad or an
  /// old Android version).
  unsupported,
}

/// A body weight reading with its source and time (handbook 9.5).
class WeightReading {
  const WeightReading(this.kg, this.at, this.source);
  final double kg;
  final DateTime at;
  final String source;
}

/// Access to Apple Health or Health Connect.
///
/// The app reads health values when it needs them and does not copy them
/// into its database. An empty answer never means the user denied access:
/// Apple does not tell apps about denied read access (handbook 9.4).
abstract class HealthSource {
  String get platformName;
  Future<HealthAvailability> availability();

  /// Opens the system permission sheet for one feature. True if the
  /// request finished; this does not prove that read access was granted.
  Future<bool> request(HealthFeature feature);

  /// Opens one system sheet for all [features] at once (owner request,
  /// 2026-11-08). The user can still untick any type in that sheet.
  /// Returns the features to switch on: on Android the ones Health Connect
  /// reports as granted; on iPhone all of them, because Apple does not tell
  /// apps whether read access was granted.
  Future<Set<HealthFeature>> requestAll(List<HealthFeature> features);

  /// Opens the platform's install page (Android) when Health Connect is missing.
  Future<void> install();

  /// Steps per local day, keyed yyyy-MM-dd. A missing key means no data.
  Future<Map<String, int>> dailySteps(DateTime fromDay, DateTime toDay);

  /// Active energy per local day in kcal.
  Future<Map<String, double>> dailyActiveEnergy(DateTime fromDay, DateTime toDay);

  /// Distance per local day in metres.
  Future<Map<String, double>> dailyDistance(DateTime fromDay, DateTime toDay);

  /// Latest weight on or before [until], within the last 90 days.
  Future<WeightReading?> latestWeight(DateTime until);

  /// Every weigh-in from [fromDay] to [toDay], in kg, latest of each day.
  Future<Map<String, double>> dailyWeight(DateTime fromDay, DateTime toDay);

  /// Sleep stretches that end from [fromDay] to [toDay], from every source.
  Future<List<SleepSpan>> sleep(DateTime fromDay, DateTime toDay);

  /// Resting heart rate per local day, in beats a minute.
  Future<Map<String, double>> dailyResting(DateTime fromDay, DateTime toDay);

  /// Heart rate variability per local day, in milliseconds: the average of
  /// the readings between midnight and noon, so nights compare with nights.
  Future<Map<String, double>> dailyVariability(DateTime fromDay, DateTime toDay);

  /// Average heart rate for each [slice] between two moments. A slice with no
  /// reading is left out.
  Future<List<Beat>> heart(DateTime from, DateTime to, {Duration slice = const Duration(minutes: 1)});

  /// Writes a workout. [activity] makes it a run, walk, or ride; without
  /// it the workout is strength training.
  Future<bool> writeWorkout({
    required String id,
    required String title,
    required DateTime start,
    required DateTime end,
    ActivityKind? activity,
  });

  Future<bool> writeMeal({
    required String id,
    required String name,
    required String? slotKind,
    required DateTime at,
    double? energyKcal,
    double? proteinG,
    double? carbsG,
    double? fatG,
  });
}

String _day(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Local days from [fromDay] to [toDay] as query runs: (start, end, bucket
/// length in seconds). The health stores cut a range into equal buckets, so
/// days of 24 hours share one run, and a day with a clock change (23 or 25
/// hours) gets a run of its own. Each bucket then starts at local midnight.
List<(DateTime, DateTime, int)> dayRuns(DateTime fromDay, DateTime toDay) {
  final runs = <(DateTime, DateTime, int)>[];
  var day = DateTime(fromDay.year, fromDay.month, fromDay.day);
  final last = DateTime(toDay.year, toDay.month, toDay.day);
  DateTime? runStart;
  while (!day.isAfter(last)) {
    final next = DateTime(day.year, day.month, day.day + 1);
    final length = next.difference(day);
    if (length == const Duration(days: 1)) {
      runStart ??= day;
    } else {
      if (runStart != null) runs.add((runStart, day, Duration.secondsPerDay));
      runStart = null;
      runs.add((day, next, length.inSeconds));
    }
    day = next;
  }
  if (runStart != null) runs.add((runStart, day, Duration.secondsPerDay));
  return runs;
}

/// One stretch from the Android side (MainActivity, "sleep"). Null when a
/// field is missing, so one bad record never hides the night.
SleepSpan? sleepSpanFrom(Map<Object?, Object?> r) => switch (r) {
  {'start': final int start, 'end': final int end, 'stage': final String stage, 'source': final String source} =>
    SleepSpan(
      DateTime.fromMillisecondsSinceEpoch(start),
      DateTime.fromMillisecondsSinceEpoch(end),
      SleepStage.values.asNameMap()[stage] ?? SleepStage.asleep,
      source,
    ),
  _ => null,
};

/// The real platform stores through the `health` package.
class PlatformHealth implements HealthSource {
  PlatformHealth();

  final Health _health = Health();
  static const _channel = MethodChannel('app.reparc/health');
  bool _configured = false;

  Future<void> _ready() async {
    if (_configured) return;
    await _health.configure();
    _configured = true;
  }

  @override
  String get platformName => Platform.isIOS ? 'Apple Health' : 'Health Connect';

  @override
  Future<HealthAvailability> availability() async {
    if (!Platform.isIOS && !Platform.isAndroid) return HealthAvailability.unsupported;
    try {
      await _ready();
      if (Platform.isIOS) return HealthAvailability.available;
      final status = await _health.getHealthConnectSdkStatus();
      return switch (status) {
        HealthConnectSdkStatus.sdkAvailable => HealthAvailability.available,
        HealthConnectSdkStatus.sdkUnavailableProviderUpdateRequired => HealthAvailability.needsInstall,
        _ => HealthAvailability.unsupported,
      };
    } catch (_) {
      return HealthAvailability.unsupported;
    }
  }

  @override
  Future<void> install() async {
    await _ready();
    await _health.installHealthConnect();
  }

  @override
  Future<bool> request(HealthFeature feature) async {
    await _ready();
    return _health.requestAuthorization([feature.type], permissions: [feature.permission]);
  }

  @override
  Future<Set<HealthFeature>> requestAll(List<HealthFeature> features) async {
    await _ready();
    await _health.requestAuthorization(
      [for (final f in features) f.type],
      permissions: [for (final f in features) f.permission],
    );
    if (Platform.isIOS) return features.toSet();
    final granted = <HealthFeature>{};
    for (final f in features) {
      if (await _health.hasPermissions([f.type], permissions: [f.permission]) == true) granted.add(f);
    }
    return granted;
  }

  Future<List<HealthDataPoint>> _points(HealthDataType type, DateTime fromDay, DateTime toDay) async {
    await _ready();
    final end = DateTime(toDay.year, toDay.month, toDay.day + 1);
    // The plugin already removes duplicate points.
    return _health.getHealthDataFromTypes(types: [type], startTime: fromDay, endTime: end);
  }

  /// Totals per local day, worked out by the health store itself.
  ///
  /// Adding up raw readings counts a step twice when the phone and a watch
  /// both record it. Health Connect's aggregate and HealthKit's statistics
  /// query count each moment once, by the user's source priority, and split
  /// a reading that crosses midnight between the two days.
  Future<Map<String, double>> _dailyTotals(HealthFeature feature, DateTime fromDay, DateTime toDay) async {
    await _ready();
    if (Platform.isAndroid) {
      // Health Connect's daily groups, in local days (MainActivity). The
      // plugin's interval query sends its bucket length in a form that
      // Android cannot read, so the app asks Health Connect directly.
      final raw = await _channel.invokeMapMethod<String, double>('dailyTotals', {
        'type': feature.name,
        'from': _day(fromDay),
        'to': _day(toDay),
      });
      return raw ?? {};
    }
    final type = feature.type;
    final out = <String, double>{};
    for (final (start, end, slice) in dayRuns(fromDay, toDay)) {
      final points = await _health.getHealthIntervalDataFromTypes(
        startDate: start,
        endDate: end,
        types: [type],
        interval: slice,
      );
      for (final p in points) {
        // HealthKit leaves days with no data out, so none becomes 0.
        final v = p.value;
        if (v is! NumericHealthValue) continue;
        final key = _day(p.dateFrom.toLocal());
        out[key] = (out[key] ?? 0) + v.numericValue.toDouble();
      }
    }
    return out;
  }

  @override
  Future<Map<String, int>> dailySteps(DateTime fromDay, DateTime toDay) async => {
    for (final e in (await _dailyTotals(HealthFeature.steps, fromDay, toDay)).entries) e.key: e.value.round(),
  };

  @override
  Future<Map<String, double>> dailyActiveEnergy(DateTime fromDay, DateTime toDay) =>
      _dailyTotals(HealthFeature.activeEnergy, fromDay, toDay);

  @override
  Future<Map<String, double>> dailyDistance(DateTime fromDay, DateTime toDay) =>
      _dailyTotals(HealthFeature.distance, fromDay, toDay);

  @override
  Future<WeightReading?> latestWeight(DateTime until) async {
    final from = DateTime(until.year, until.month, until.day - 90);
    final points = await _points(HealthDataType.WEIGHT, from, until);
    points.sort((a, b) => b.dateFrom.compareTo(a.dateFrom));
    for (final p in points) {
      final v = p.value;
      if (v is NumericHealthValue) return WeightReading(v.numericValue.toDouble(), p.dateFrom, p.sourceName);
    }
    return null;
  }

  @override
  Future<Map<String, double>> dailyWeight(DateTime fromDay, DateTime toDay) async {
    final points = await _points(HealthDataType.WEIGHT, fromDay, toDay);
    points.sort((a, b) => a.dateFrom.compareTo(b.dateFrom));
    return {
      for (final p in points)
        if (p.value case NumericHealthValue(:final numericValue)) _day(p.dateFrom.toLocal()): numericValue.toDouble(),
    };
  }

  /// The mean of each day's readings. [inDay] leaves readings out.
  Future<Map<String, double>> _dailyMean(
    HealthFeature f,
    DateTime fromDay,
    DateTime toDay, {
    bool Function(DateTime)? inDay,
  }) async {
    final sums = <String, (double, int)>{};
    for (final p in await _points(f.type, fromDay, toDay)) {
      final v = p.value;
      if (v is! NumericHealthValue || v.numericValue <= 0) continue;
      final at = p.dateFrom.toLocal();
      if (inDay != null && !inDay(at)) continue;
      final (sum, n) = sums[_day(at)] ?? (0.0, 0);
      sums[_day(at)] = (sum + v.numericValue, n + 1);
    }
    return {for (final e in sums.entries) e.key: e.value.$1 / e.value.$2};
  }

  @override
  Future<Map<String, double>> dailyResting(DateTime fromDay, DateTime toDay) =>
      _dailyMean(HealthFeature.restingHeart, fromDay, toDay);

  @override
  Future<Map<String, double>> dailyVariability(DateTime fromDay, DateTime toDay) =>
      _dailyMean(HealthFeature.heartVariability, fromDay, toDay, inDay: (t) => t.hour < 12);

  @override
  Future<List<SleepSpan>> sleep(DateTime fromDay, DateTime toDay) async {
    await _ready();
    // A night starts the evening before.
    final from = DateTime(fromDay.year, fromDay.month, fromDay.day - 1, 12);
    final to = DateTime(toDay.year, toDay.month, toDay.day + 1);
    if (Platform.isAndroid) {
      final raw = await _channel.invokeListMethod<Map<Object?, Object?>>('sleep', {
        'from': from.millisecondsSinceEpoch,
        'to': to.millisecondsSinceEpoch,
      });
      return [for (final r in raw ?? const <Map<Object?, Object?>>[]) ?sleepSpanFrom(r)];
    }
    const stages = {
      HealthDataType.SLEEP_ASLEEP: SleepStage.asleep,
      HealthDataType.SLEEP_LIGHT: SleepStage.light,
      HealthDataType.SLEEP_DEEP: SleepStage.deep,
      HealthDataType.SLEEP_REM: SleepStage.rem,
      HealthDataType.SLEEP_AWAKE: SleepStage.awake,
    };
    final points = await _health.getHealthDataFromTypes(
      types: stages.keys.toList(),
      startTime: from,
      endTime: to,
    );
    return [
      for (final p in points)
        if (stages[p.type] case final stage?) SleepSpan(p.dateFrom.toLocal(), p.dateTo.toLocal(), stage, p.sourceName),
    ];
  }

  @override
  Future<List<Beat>> heart(DateTime from, DateTime to, {Duration slice = const Duration(minutes: 1)}) async {
    if (!to.isAfter(from)) return const [];
    await _ready();
    final out = <Beat>[];
    // Health Connect allows 5,000 groups in one request.
    final most = slice * 4000;
    for (var a = from; a.isBefore(to); a = a.add(most)) {
      final end = a.add(most), b = end.isBefore(to) ? end : to;
      if (Platform.isAndroid) {
        final raw = await _channel.invokeListMethod<Map<Object?, Object?>>('heart', {
          'from': a.millisecondsSinceEpoch,
          'to': b.millisecondsSinceEpoch,
          'sliceSec': slice.inSeconds,
        });
        for (final r in raw ?? const <Map<Object?, Object?>>[]) {
          if (r case {'at': final int at, 'bpm': final num bpm} when bpm > 0) {
            out.add(Beat(DateTime.fromMillisecondsSinceEpoch(at), bpm.toDouble()));
          }
        }
      } else {
        // HealthKit averages discrete types over each interval.
        for (final p in await _health.getHealthIntervalDataFromTypes(
          startDate: a,
          endDate: b,
          types: [HealthDataType.HEART_RATE],
          interval: slice.inSeconds,
        )) {
          if (p.value case NumericHealthValue(:final numericValue) when numericValue > 0) {
            out.add(Beat(p.dateFrom.toLocal(), numericValue.toDouble()));
          }
        }
      }
    }
    return out..sort((a, b) => a.at.compareTo(b.at));
  }

  @override
  Future<bool> writeWorkout({
    required String id,
    required String title,
    required DateTime start,
    required DateTime end,
    ActivityKind? activity,
  }) async {
    await _ready();
    // Only the session: its distance would need a separate write
    // permission, which RepArc does not ask for.
    return _health.writeWorkoutData(
      activityType: switch (activity) {
        ActivityKind.run => HealthWorkoutActivityType.RUNNING,
        ActivityKind.walk => HealthWorkoutActivityType.WALKING,
        ActivityKind.ride => HealthWorkoutActivityType.BIKING,
        null =>
          Platform.isIOS
              ? HealthWorkoutActivityType.TRADITIONAL_STRENGTH_TRAINING
              : HealthWorkoutActivityType.STRENGTH_TRAINING,
      },
      start: start,
      end: end,
      title: title,
      recordingMethod: RecordingMethod.manual,
    );
  }

  @override
  Future<bool> writeMeal({
    required String id,
    required String name,
    required String? slotKind,
    required DateTime at,
    double? energyKcal,
    double? proteinG,
    double? carbsG,
    double? fatG,
  }) async {
    await _ready();
    return _health.writeMeal(
      mealType: switch (slotKind) {
        'breakfast' => MealType.BREAKFAST,
        'lunch' => MealType.LUNCH,
        'dinner' => MealType.DINNER,
        'snack' => MealType.SNACK,
        _ => MealType.UNKNOWN,
      },
      startTime: at,
      endTime: at.add(const Duration(minutes: 1)),
      clientRecordId: id,
      caloriesConsumed: energyKcal,
      protein: proteinG,
      carbohydrates: carbsG,
      fatTotal: fatG,
      name: name,
    );
  }
}

/// The health store. Tests override it with a fake.
final healthSourceProvider = Provider<HealthSource>((ref) => PlatformHealth());
