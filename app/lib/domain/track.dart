import 'dart:math' as math;

/// GPS activities: runs, walks, and rides (handbook 4.14).
///
/// Everything here works from stored points and timestamps, so the numbers
/// are the same live, after a restart, and when a saved activity is opened.
enum ActivityKind {
  run('Run', maxSpeed: 11, movingSpeed: 1.0, maxAccuracy: 20, drift: 3),
  walk('Walk', maxSpeed: 4, movingSpeed: 0.4, maxAccuracy: 20, drift: 1.5),
  ride('Ride', maxSpeed: 25, movingSpeed: 1.5, maxAccuracy: 25, drift: 6);

  const ActivityKind(
    this.label, {
    required this.maxSpeed,
    required this.movingSpeed,
    required this.maxAccuracy,
    required this.drift,
  });

  /// How fast (m/s) the true position can wander from the smoothed one
  /// between fixes: the smoothing filter's process noise.
  final double drift;

  final String label;

  /// Faster than this (m/s) between two fixes is a GPS jump, not movement:
  /// 11 m/s is a 1:31 min/km pace, 25 m/s is 90 km/h.
  final double maxSpeed;

  /// Slower than this (m/s) counts as standing, not moving time.
  final double movingSpeed;

  /// Fixes less precise than this (metres) are not used.
  final double maxAccuracy;

  /// Rides show speed; runs and walks show pace.
  bool get showsSpeed => this == ActivityKind.ride;
}

/// One GPS fix. [segment] grows by one after each pause, so no distance is
/// counted across a pause.
class TrackPoint {
  const TrackPoint({
    required this.at,
    required this.lat,
    required this.lon,
    required this.accuracy,
    this.altitude,
    this.altitudeAccuracy,
    this.segment = 0,
  });

  final DateTime at;
  final double lat;
  final double lon;

  /// Horizontal accuracy in metres (68% radius).
  final double accuracy;
  final double? altitude;
  final double? altitudeAccuracy;
  final int segment;
}

/// Mean earth radius in metres (IUGG).
const _earthRadius = 6371008.8;

/// Great-circle distance in metres.
double haversine(double lat1, double lon1, double lat2, double lon2) {
  double rad(double d) => d * math.pi / 180;
  final dLat = rad(lat2 - lat1);
  final dLon = rad(lon2 - lon1);
  final a =
      math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(rad(lat1)) * math.cos(rad(lat2)) * math.sin(dLon / 2) * math.sin(dLon / 2);
  return 2 * _earthRadius * math.asin(math.min(1, math.sqrt(a)));
}

/// The time to cover one split (a kilometre or a mile).
class TrackSplit {
  const TrackSplit(this.index, this.metres, this.time);

  /// 1 for the first split.
  final int index;

  /// The split's length: the full unit, or less for the last part.
  final double metres;
  final Duration time;
}

class TrackStats {
  const TrackStats({
    required this.distance,
    required this.moving,
    required this.elevationGain,
    required this.maxSpeed,
    required this.splits,
    required this.used,
  });

  /// Metres.
  final double distance;

  /// Time spent moving. Stops at lights and pauses are not counted.
  final Duration moving;

  /// Metres climbed, or null without altitude. GPS altitude is rough, so
  /// this is an estimate.
  final double? elevationGain;

  /// m/s, over at least 10 seconds, or null.
  final double? maxSpeed;

  final List<TrackSplit> splits;

  /// Points that passed the filters: the route to draw.
  final List<TrackPoint> used;

  /// Seconds per kilometre over moving time, or null.
  double? get paceSecPerKm => distance < 10 ? null : moving.inMilliseconds / 1000 / (distance / 1000);

  /// Metres per second over moving time, or null.
  double? get avgSpeed => moving.inSeconds == 0 ? null : distance / (moving.inMilliseconds / 1000);
}

/// Whether [p] is good enough to use after [last], the last point used.
///
/// A fix is dropped when its accuracy is poor, when it is not later than
/// the last one, or when reaching it would need a speed this activity
/// cannot reach (a GPS jump).
bool acceptPoint(TrackPoint p, TrackPoint? last, ActivityKind kind) {
  if (p.accuracy <= 0 || p.accuracy > kind.maxAccuracy) return false;
  if (last == null || last.segment != p.segment) return true;
  final dt = p.at.difference(last.at).inMilliseconds / 1000;
  if (dt <= 0) return false;
  final d = haversine(last.lat, last.lon, p.lat, p.lon);
  return d / dt <= kind.maxSpeed;
}

/// The distance from [a] to [b] that counts. Standing still, GPS wanders a
/// few metres; a step shorter than the two fixes' uncertainty is wander,
/// not movement.
double? countedStep(TrackPoint a, TrackPoint b) {
  final d = haversine(a.lat, a.lon, b.lat, b.lon);
  // The anchor stays put until the user has truly moved, so slow walking
  // still adds up along the route; only wander is left out.
  final noise = math.max(3.0, (a.accuracy + b.accuracy) / 2);
  return d < noise ? null : d;
}

/// Works out distance, moving time, climbing, and splits from raw [points]
/// in time order. [splitMetres] is 1000 for kilometres, 1609.344 for miles.
TrackStats trackStats(List<TrackPoint> points, ActivityKind kind, {double splitMetres = 1000}) {
  final m = TrackMeter(kind, splitMetres: splitMetres);
  points.forEach(m.add);
  return m.stats();
}

/// Measures a track point by point, so a live recording works on its new
/// points only: a five-hour ride has 18,000 of them.
class TrackMeter {
  TrackMeter(this.kind, {this.splitMetres = 1000});
  final ActivityKind kind;
  final double splitMetres;

  final _used = <TrackPoint>[];
  double _distance = 0;
  int _movingMs = 0;
  double? _gain, _altRef, _maxSpeed;
  final _splits = <TrackSplit>[];
  int _splitStartMs = 0;

  /// The last point that distance was counted to.
  TrackPoint? _anchor;

  /// A 10 s window for the top speed.
  final _window = <(int ms, double m)>[];

  // Smoothing: a Kalman filter on position. Each fix pulls the estimate in
  // proportion to how precise it is, against how far the user could have
  // moved since the last one. Raw GPS zig-zags a few metres side to side,
  // which adds about 10% to a walk.
  double _lat = 0, _lon = 0, _var = 0;

  /// The newest raw fix that passed. A segment ends there: the smoothed
  /// track trails a few metres behind a moving user.
  TrackPoint? _raw;

  void _step(TrackPoint from, TrackPoint to, double? counted) {
    final step = counted ?? haversine(from.lat, from.lon, to.lat, to.lon);
    if (step <= 0) return;
    // The catch-up to a segment's raw end can take no time at all.
    final ms = math.max(0, to.at.difference(from.at).inMilliseconds);
    // Long gaps (the fix was lost) and slow steps are not moving time.
    final moved = ms > 0 && step / (ms / 1000) >= kind.movingSpeed && ms <= 60000;
    final before = _distance;
    _distance += step;
    if (moved) _movingMs += ms;

    // Splits: the moving time at which each full unit was reached, found
    // by sharing this step's time out along its length.
    var crossed = (before / splitMetres).floor() + 1;
    while (_distance >= crossed * splitMetres) {
      final part = (crossed * splitMetres - before) / step;
      final at = (_movingMs - (moved ? ms : 0)) + (moved ? (ms * part).round() : 0);
      _splits.add(TrackSplit(crossed, splitMetres, Duration(milliseconds: at - _splitStartMs)));
      _splitStartMs = at;
      crossed++;
    }

    // Top speed over at least 10 seconds. A segment's catch-up to its raw
    // end makes up a few metres of smoothing lag at once: not a sprint.
    if (counted == null) return;
    _window.add((to.at.millisecondsSinceEpoch, _distance));
    while (_window.length > 2 && _window.last.$1 - _window[1].$1 >= 10000) {
      _window.removeAt(0);
    }
    final span = (_window.last.$1 - _window.first.$1) / 1000;
    if (span >= 10) {
      final v = (_window.last.$2 - _window.first.$2) / span;
      if (v <= kind.maxSpeed && (_maxSpeed == null || v > _maxSpeed!)) _maxSpeed = v;
    }
  }

  /// Takes the next fix. Points must come in time order.
  void add(TrackPoint p0) {
    final rawLast = _raw;
    if (!acceptPoint(p0, rawLast, kind)) return;
    _raw = p0;
    final fresh = rawLast == null || rawLast.segment != p0.segment;
    if (fresh) {
      _lat = p0.lat;
      _lon = p0.lon;
      _var = p0.accuracy * p0.accuracy;
    } else {
      final dt = p0.at.difference(rawLast.at).inMilliseconds / 1000;
      _var += dt * kind.drift * kind.drift;
      final k = _var / (_var + p0.accuracy * p0.accuracy);
      _lat += k * (p0.lat - _lat);
      _lon += k * (p0.lon - _lon);
      _var = (1 - k) * _var;
    }
    final p = TrackPoint(
      at: p0.at,
      lat: _lat,
      lon: _lon,
      accuracy: math.sqrt(_var),
      altitude: p0.altitude,
      altitudeAccuracy: p0.altitudeAccuracy,
      segment: p0.segment,
    );
    _used.add(p);
    _climb(p);

    final anchor = _anchor;
    if (anchor == null || fresh) {
      // A pause (or the start): finish the last segment first.
      if (anchor != null && rawLast != null) _step(anchor, rawLast, null);
      _anchor = p;
      _window.clear();
      return;
    }
    final step = countedStep(anchor, p);
    if (step == null) return;
    _step(anchor, p, step);
    _anchor = p;
  }

  /// Climbing with a 3 m dead band, from fixes with a usable altitude.
  void _climb(TrackPoint p) {
    final alt = _height(p);
    if (alt == null) return;
    _gain ??= 0;
    final ref = _altRef;
    if (ref == null) {
      _altRef = alt;
    } else if (alt > ref + 3) {
      _gain = _gain! + (alt - ref);
      _altRef = alt;
    } else if (alt < ref - 3) {
      _altRef = alt;
    }
  }

  /// The numbers up to the newest fix. The meter can go on after it.
  TrackStats stats() {
    final (distance, movingMs, count, start) = (_distance, _movingMs, _splits.length, _splitStartMs);
    // The last few metres, up to the last raw fix, count too.
    if (_anchor case final a?) _step(a, _raw!, null);
    final rest = _distance - _splits.length * splitMetres;
    final out = TrackStats(
      distance: _distance,
      moving: Duration(milliseconds: _movingMs),
      elevationGain: _gain,
      maxSpeed: _maxSpeed,
      splits: [
        ..._splits,
        if (rest >= 10) TrackSplit(_splits.length + 1, rest, Duration(milliseconds: _movingMs - _splitStartMs)),
      ],
      used: List.of(_used),
    );
    _distance = distance;
    _movingMs = movingMs;
    _splitStartMs = start;
    _splits.length = count;
    return out;
  }
}

/// A fix's altitude when it is precise enough to use.
double? _height(TrackPoint p) => p.altitudeAccuracy != null && p.altitudeAccuracy! > 15 ? null : p.altitude;

/// One place along a track, for a chart read with a finger.
class TrackSample {
  const TrackSample({
    required this.metres,
    required this.at,
    required this.lat,
    required this.lon,
    required this.speed,
    required this.altitude,
  });

  /// Distance from the start.
  final double metres;
  final DateTime at;
  final double lat;
  final double lon;

  /// m/s over the stretch around this place, or null.
  final double? speed;

  /// The middle height of that stretch, or null.
  final double? altitude;
}

/// Evenly spaced places along a track, each with the speed over the stretch
/// around it. [used] are the cleaned points of [trackStats] and [total] its
/// distance. Stops, pauses, and lost fixes take no part, as in moving time.
List<TrackSample> trackSamples(List<TrackPoint> used, ActivityKind kind, {required double total, int count = 72}) {
  if (used.length < 3 || total < 200) return const [];
  // Moving distance and time up to each point.
  final n = used.length, m = List.filled(n, 0.0), ms = List.filled(n, 0.0);
  for (var i = 1; i < n; i++) {
    final a = used[i - 1], b = used[i];
    var d = 0.0, t = 0.0;
    if (a.segment == b.segment) {
      t = b.at.difference(a.at).inMilliseconds.toDouble();
      d = haversine(a.lat, a.lon, b.lat, b.lon);
      if (t <= 0 || t > 60000 || d / (t / 1000) < kind.movingSpeed) d = t = 0;
    }
    m[i] = m[i - 1] + d;
    ms[i] = ms[i - 1] + t;
  }
  if (m.last <= 0) return const [];
  final scale = total / m.last, places = math.min(count, (total / 25).floor());
  // Long enough to be steadier than the GPS, short enough to show a hill.
  final half = math.max(40.0, total / places) / scale;

  double timeAt(double x) {
    var lo = 0, hi = n - 1;
    while (hi - lo > 1) {
      final mid = (lo + hi) >> 1;
      m[mid] <= x ? lo = mid : hi = mid;
    }
    final len = m[hi] - m[lo];
    return len <= 0 ? ms[lo] : ms[lo] + (ms[hi] - ms[lo]) * ((x - m[lo]) / len).clamp(0.0, 1.0);
  }

  final out = <TrackSample>[];
  var from = 0, to = 0, near = 0;
  for (var i = 0; i <= places; i++) {
    final x = m.last * i / places;
    final a = math.max(0.0, x - half), b = math.min(m.last, x + half);
    final secs = (timeAt(b) - timeAt(a)) / 1000;
    while (from < n - 1 && m[from] < a) {
      from++;
    }
    while (to < n && m[to] <= b) {
      to++;
    }
    while (near < n - 1 && m[near] < x) {
      near++;
    }
    final heights = [for (var j = from; j < to; j++) ?_height(used[j])]..sort();
    final v = secs <= 0 ? null : (b - a) * scale / secs;
    out.add(
      TrackSample(
        metres: x * scale,
        at: used[near].at,
        lat: used[near].lat,
        lon: used[near].lon,
        speed: v == null || v > kind.maxSpeed ? null : v,
        altitude: heights.isEmpty ? null : heights[heights.length ~/ 2],
      ),
    );
  }
  return out;
}

/// Pace as "5:07" (per km or mile), or null.
String? fmtPace(double? secPerKm, {bool miles = false}) {
  if (secPerKm == null || !secPerKm.isFinite || secPerKm <= 0) return null;
  final s = (miles ? secPerKm * 1.609344 : secPerKm).round();
  if (s >= 60 * 60) return null;
  return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
}

/// Pace over the last [window] of moving: the pace the runner sees now.
double? currentPace(List<TrackPoint> used, {Duration window = const Duration(seconds: 30)}) {
  if (used.length < 2) return null;
  final last = used.last;
  var metres = 0.0;
  var i = used.length - 1;
  while (i > 0 && last.at.difference(used[i - 1].at) <= window && used[i - 1].segment == last.segment) {
    metres += haversine(used[i - 1].lat, used[i - 1].lon, used[i].lat, used[i].lon);
    i--;
  }
  final secs = last.at.difference(used[i].at).inMilliseconds / 1000;
  if (metres < 20 || secs < 5) return null;
  return secs / (metres / 1000);
}

/// Step length in metres, for distance without GPS (owner request,
/// 2026-11-08: indoors, a treadmill, or no precise location). A walking
/// step is about 0.415 of body height; a running step at an easy pace about
/// 0.6. Without a height, 170 cm is used. It is an estimate: real steps
/// change with speed, slope, and the person.
double stepLength(ActivityKind kind, double? heightCm) {
  final h = (heightCm == null || heightCm < 100 || heightCm > 250 ? 170 : heightCm) / 100;
  return h * (kind == ActivityKind.run ? 0.6 : 0.415);
}

/// The distance to show: GPS when it measured the activity, else the step
/// estimate. GPS counts when it found at least half the distance the steps
/// suggest; less means it had no usable fix for much of the time (indoors,
/// a treadmill). Rides have no steps, so they always use GPS.
({double metres, bool fromSteps}) bestDistance({
  required double gpsMetres,
  required int? steps,
  required ActivityKind kind,
  double? heightCm,
}) {
  if (kind == ActivityKind.ride || steps == null || steps < 20) return (metres: gpsMetres, fromSteps: false);
  final estimate = steps * stepLength(kind, heightCm);
  if (gpsMetres >= 10 && gpsMetres >= estimate / 2) return (metres: gpsMetres, fromSteps: false);
  return (metres: estimate, fromSteps: true);
}
