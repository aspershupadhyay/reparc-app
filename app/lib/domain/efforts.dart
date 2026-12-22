/// Best efforts inside a run, walk, or ride, what they suggest for other
/// distances, and an estimate of the energy used.
library;

import 'dart:math' as math;

import 'track.dart';

/// Distances with a best time, in metres.
const effortDistances = [1000.0, 1609.344, 5000.0, 10000.0, 21097.5];

String effortName(double metres) => switch (metres) {
  1000.0 => '1 km',
  1609.344 => '1 mile',
  5000.0 => '5 km',
  10000.0 => '10 km',
  21097.5 => 'Half marathon',
  _ => '${(metres / 1000).toStringAsFixed(1)} km',
};

class BestEffort {
  const BestEffort(this.metres, this.time, this.startMetre);
  final double metres;
  final Duration time;

  /// Where in the activity it began.
  final double startMetre;
  double get secPerKm => time.inMilliseconds / metres;
}

/// The fastest stretch of [target] metres, by clock time with no pause in
/// it. [used] are the cleaned points of [trackStats], and [total] its
/// distance: the points are scaled to it, so smoothing does not shorten the
/// distance. Null when no unbroken part is long enough.
BestEffort? bestEffort(List<TrackPoint> used, double target, {required double total}) {
  if (used.length < 2 || total < target) return null;
  final at = List.filled(used.length, 0.0);
  for (var i = 1; i < used.length; i++) {
    at[i] = at[i - 1] + (used[i].segment == used[i - 1].segment ? _metres(used[i - 1], used[i]) : 0);
  }
  if (at.last <= 0) return null;
  final scale = total / at.last;
  // Smoothing shortens a track a little. More than this is not smoothing.
  if (scale > 1.15 || scale < 0.85) return null;
  BestEffort? best;
  var a = 0;
  for (var b = 1; b < used.length; b++) {
    if (used[b].segment != used[a].segment) {
      a = b;
      continue;
    }
    while (a + 1 < b && (at[b] - at[a + 1]) * scale >= target) {
      a++;
    }
    final metres = (at[b] - at[a]) * scale;
    if (metres < target) continue;
    // Share out the part that is longer than the target.
    final ms = used[b].at.difference(used[a].at).inMilliseconds * target / metres;
    if (ms <= 0) continue;
    if (best == null || ms < best.time.inMilliseconds) {
      best = BestEffort(target, Duration(milliseconds: ms.round()), at[a] * scale);
    }
  }
  return best;
}

double _metres(TrackPoint a, TrackPoint b) => haversine(a.lat, a.lon, b.lat, b.lon);

/// Time for [target] metres from a best effort: T × (D2 ÷ D1)^1.06
/// (Riegel 1981).
///
/// In recreational runners it fits up to a half marathon and is at least 10
/// minutes too fast for half of them at the marathon (Vickers and Vertosick
/// 2016), so the app stops at the half. Null when the effort is under 3.5
/// minutes, or the target is more than about four times as far.
Duration? predictTime(BestEffort from, double target) {
  if (from.time < const Duration(seconds: 210) || target > 21098 || target < from.metres) return null;
  if (target / from.metres > 4.3) return null;
  return Duration(milliseconds: (from.time.inMilliseconds * math.pow(target / from.metres, 1.06)).round());
}

/// Times for longer distances, from the longest effort that [predictTime]
/// can use. Null when there is none, or nothing longer is in its range.
({BestEffort from, List<(double metres, Duration time)> times})? raceTimes(List<BestEffort> efforts) {
  BestEffort? from;
  for (final e in efforts) {
    if (e.time >= const Duration(seconds: 210) && (from == null || e.metres > from.metres)) from = e;
  }
  if (from == null) return null;
  final times = [
    for (final d in effortDistances)
      if (d > from.metres)
        if (predictTime(from, d) case final t?) (d, t),
  ];
  return times.isEmpty ? null : (from: from, times: times);
}

/// Energy cost on level ground by speed, from the 2024 Compendium of
/// Physical Activities: (from mph, METs). Each value holds up to the next
/// speed. The first codes are 12026, 17151, and 01018.
const _mets = {
  ActivityKind.run: [
    (2.6, 3.3),
    (4.0, 6.5),
    (4.3, 7.8),
    (5.0, 8.5),
    (5.5, 9.0),
    (6.0, 9.3),
    (6.7, 10.5),
    (7.0, 11.0),
    (7.5, 11.8),
    (8.0, 12.0),
    (8.6, 12.5),
    (9.0, 13.0),
    (9.3, 14.8),
    (11.0, 16.8),
    (12.0, 18.5),
    (13.0, 19.8),
    (14.0, 23.0),
  ],
  ActivityKind.walk: [
    (1.0, 2.3),
    (2.0, 2.8),
    (2.5, 3.0),
    (2.8, 3.8),
    (3.5, 4.8),
    (4.0, 5.5),
    (4.5, 7.0),
    (5.0, 8.5),
  ],
  ActivityKind.ride: [(5.5, 3.5), (9.4, 5.8), (10.0, 6.8), (12.0, 8.0), (14.0, 10.0), (16.0, 12.0), (20.0, 16.8)],
};

/// Energy in kcal, rest included: METs × weight × hours of moving time.
///
/// Null without a weight, under 5 minutes, or at a speed the table does not
/// list. Hills, wind, and drafting are not in it.
double? activityEnergy(ActivityKind kind, {required double metres, required Duration moving, double? weightKg}) {
  if (weightKg == null || weightKg < 25 || weightKg > 300) return null;
  if (moving < const Duration(minutes: 5) || metres <= 0) return null;
  final hours = moving.inMilliseconds / Duration.millisecondsPerHour;
  final mph = metres / 1609.344 / hours;
  // Over 5.5 mph a walk is a run, and over 15 mph a run is a ride.
  if (kind == ActivityKind.walk && mph > 5.5 || kind == ActivityKind.run && mph > 15) return null;
  double? met;
  for (final (from, v) in _mets[kind]!) {
    if (mph >= from) met = v;
  }
  return met == null ? null : met * weightKg * hours;
}
