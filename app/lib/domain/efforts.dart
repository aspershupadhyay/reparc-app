/// Best efforts inside a run, walk, or ride, and what they suggest for other
/// distances.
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
