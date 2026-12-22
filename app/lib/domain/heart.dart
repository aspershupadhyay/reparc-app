/// Heart rate: the highest rate, zones, weekly activity minutes, and an
/// estimate of cardio fitness.
library;

import 'dart:math' as math;

import 'track.dart';

/// One heart rate reading, or the average of one minute.
class Beat {
  const Beat(this.at, this.bpm);
  final DateTime at;
  final double bpm;
}

/// The highest heart rate the zones use, and where it came from.
class MaxRate {
  const MaxRate(this.bpm, {required this.measured, this.at});
  final double bpm;

  /// True when a device measured it; false when it comes from age.
  final bool measured;
  final DateTime? at;
}

/// Highest heart rate from age: 208 − 0.7 × age (Tanaka et al. 2001).
/// People of one age differ by about 10 beats either way.
double maxRateFromAge(int age) => 208 - 0.7 * age;

/// Uses the highest measured rate when it is at or above the age estimate:
/// a hard effort shows the real limit, an easy month does not. A reading
/// over 220 is a sensor fault.
MaxRate? maxRate({required int? age, double? measured, DateTime? at}) {
  final fromAge = age == null || age < 10 || age > 100 ? null : maxRateFromAge(age);
  final ok = measured != null && measured >= 120 && measured <= 220;
  if (ok && (fromAge == null || measured >= fromAge)) return MaxRate(measured, measured: true, at: at);
  return fromAge == null ? null : MaxRate(fromAge, measured: false);
}

/// Five zones, each a tenth of the highest heart rate (Edwards 1993).
enum HeartZone {
  z1('Very light', 0.50, 0.60),
  z2('Light', 0.60, 0.70),
  z3('Moderate', 0.70, 0.80),
  z4('Hard', 0.80, 0.90),
  z5('Very hard', 0.90, 1.01);

  const HeartZone(this.label, this.low, this.high);
  final String label;
  final double low;
  final double high;

  int get number => index + 1;

  /// The zone for a rate, or null under half of the highest.
  static HeartZone? of(double bpm, double max) {
    final s = bpm / max;
    if (s < 0.5) return null;
    for (final z in values) {
      if (s < z.high) return z;
    }
    return z5;
  }

  (int, int) range(double max) =>
      ((low * max).ceil(), this == z5 ? max.round() : math.max((low * max).ceil(), (high * max).ceil() - 1));
}

/// Seconds a reading may stand for. A longer gap means the sensor lost the
/// pulse, and that time belongs to no zone.
const maxBeatGap = Duration(seconds: 90);

/// Time in each zone. Each reading counts until the next one.
Map<HeartZone, Duration> zoneTimes(List<Beat> beats, double max, {DateTime? end}) {
  final out = <HeartZone, Duration>{};
  for (final (i, b) in beats.indexed) {
    final next = i + 1 < beats.length ? beats[i + 1].at : end;
    if (next == null) continue;
    var d = next.difference(b.at);
    if (d.isNegative || d == Duration.zero) continue;
    if (d > maxBeatGap) d = const Duration(seconds: 60);
    final z = HeartZone.of(b.bpm, max);
    if (z != null) out[z] = (out[z] ?? Duration.zero) + d;
  }
  return out;
}

/// Share of [start]–[end] that has readings, 0 to 1.
double beatCoverage(List<Beat> beats, DateTime start, DateTime end) {
  final total = end.difference(start).inSeconds;
  if (total <= 0 || beats.isEmpty) return 0;
  var covered = 0;
  for (final (i, b) in beats.indexed) {
    final next = i + 1 < beats.length ? beats[i + 1].at : end;
    covered += math.min(maxBeatGap.inSeconds, math.max(0, next.difference(b.at).inSeconds));
  }
  return math.min(1, covered / total);
}

/// Below this share of a workout with readings, its zones are not shown.
const minBeatCoverage = 0.7;

// -------------------------------------------------- Weekly activity minutes

/// Minutes of moderate and vigorous activity.
class ActiveMinutes {
  const ActiveMinutes(this.moderate, this.vigorous);
  static const none = ActiveMinutes(0, 0);
  final double moderate;
  final double vigorous;

  /// One vigorous minute counts as two (WHO 2020).
  double get equivalent => moderate + 2 * vigorous;

  ActiveMinutes operator +(ActiveMinutes o) => ActiveMinutes(moderate + o.moderate, vigorous + o.vigorous);
}

/// WHO 2020 for adults: 150 to 300 moderate minutes a week, or half that
/// vigorous, or a mix; and muscle-strengthening work on 2 or more days.
const weeklyMinutesLow = 150.0;
const weeklyMinutesHigh = 300.0;
const weeklyStrengthDays = 2;

/// Under 18 the WHO asks for an average of 60 minutes a day.
double weeklyMinutesGoal(int? age) => age != null && age < 18 ? 420 : weeklyMinutesLow;

/// Minutes from heart rate: moderate is 64–76% of the highest rate, vigorous
/// is 77% and up (ACSM, as listed by the CDC).
ActiveMinutes minutesFromHeart(List<Beat> beats, double max, {DateTime? end}) {
  var mod = 0.0, vig = 0.0;
  for (final (i, b) in beats.indexed) {
    final next = i + 1 < beats.length ? beats[i + 1].at : end;
    if (next == null) continue;
    final s = next.difference(b.at).inSeconds;
    if (s <= 0) continue;
    final m = math.min(s, maxBeatGap.inSeconds) / 60, share = b.bpm / max;
    if (share >= 0.77) {
      vig += m;
    } else if (share >= 0.64) {
      mod += m;
    }
  }
  return ActiveMinutes(mod, vig);
}

/// Minutes from speed, when there is no heart rate. From the 2011 Compendium
/// of Physical Activities: running and cycling at 16 km/h or more are
/// vigorous (6 METs and up), slower cycling and walking at 4 km/h or more
/// are moderate, and slower walking counts as light.
ActiveMinutes minutesFromSpeed(ActivityKind kind, {required double metres, required Duration moving}) {
  final min = moving.inSeconds / 60;
  if (min <= 0 || metres <= 0) return ActiveMinutes.none;
  final kmh = metres / 1000 / (min / 60);
  return switch (kind) {
    ActivityKind.run => kmh >= 6.4 ? ActiveMinutes(0, min) : ActiveMinutes(min, 0),
    ActivityKind.ride => kmh >= 16 ? ActiveMinutes(0, min) : ActiveMinutes(min, 0),
    ActivityKind.walk => kmh >= 4 ? ActiveMinutes(min, 0) : ActiveMinutes.none,
  };
}

// ------------------------------------------------------------ Cardio fitness

/// VO2 max estimate from the highest and the resting heart rate:
/// 15.3 × highest ÷ resting (Uth et al. 2004). It was made with well-trained
/// men; the paper's own error is about 4.7 ml/kg/min with an age-based
/// highest rate. The app shows it as a range and as an estimate.
class FitnessEstimate {
  const FitnessEstimate(this.vo2max, this.error, {required this.measuredMax});
  final double vo2max;
  final double error;
  final bool measuredMax;
  double get low => vo2max - error;
  double get high => vo2max + error;
}

FitnessEstimate? fitnessEstimate({required MaxRate? max, required double? resting}) {
  if (max == null || resting == null || resting < 30 || resting > 110) return null;
  final v = 15.3 * max.bpm / resting;
  return FitnessEstimate(v, max.measured ? 0.078 * v : math.max(4.7, 0.078 * v), measuredMax: max.measured);
}

/// Metres covered for each heartbeat in a run, walk, or ride. When it rises
/// at the same kind of effort, the same work costs the heart less. It is a
/// plain division of two measured numbers. Null without enough readings.
double? metresPerBeat({required double metres, required Duration moving, required List<Beat> beats}) {
  if (metres < 1000 || moving.inMinutes < 8 || beats.length < 5) return null;
  final avg = beats.fold(0.0, (a, b) => a + b.bpm) / beats.length;
  return avg <= 0 ? null : metres / (avg * moving.inSeconds / 60);
}
