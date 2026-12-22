import '../core/format.dart';
import '../domain/track.dart';

/// Distance as a number and a unit for big displays: ('2.31', 'km').
/// Kilometres and miles keep two decimals, as running apps show them.
(String, String) distanceParts(double metres, String unit) => switch (unit) {
  'mi' => ((metres / 1609.344).toStringAsFixed(2), 'mi'),
  'm' => (fmtNum(metres, maxDecimals: 0), 'm'),
  _ => ((metres / 1000).toStringAsFixed(2), 'km'),
};

/// "/km" or "/mi" for pace.
String paceUnit(String unit) => unit == 'mi' ? '/mi' : '/km';

/// Pace for runs and walks, speed for rides: ('5:12', '/km') or
/// ('24.3', 'km/h'). The value is '–' when there is not enough data.
(String, String) paceOrSpeed(ActivityKind kind, {double? secPerKm, double? metresPerSec, required String unit}) {
  final miles = unit == 'mi';
  if (kind.showsSpeed) {
    final v = metresPerSec ?? (secPerKm == null || secPerKm <= 0 ? null : 1000 / secPerKm);
    if (v == null) return ('–', miles ? 'mph' : 'km/h');
    return ((miles ? v * 2.236936 : v * 3.6).toStringAsFixed(1), miles ? 'mph' : 'km/h');
  }
  final s = secPerKm ?? (metresPerSec == null || metresPerSec <= 0 ? null : 1000 / metresPerSec);
  return (fmtPace(s, miles: miles) ?? '–', paceUnit(unit));
}

/// "1:02:15" or "4:05".
String fmtActivityTime(Duration d) => fmtClock(d);

/// "2.4 km" or "1.5 mi": a place along a route.
String fmtPlace(double metres, String unit) => switch (unit) {
  'mi' => '${(metres / 1609.344).toStringAsFixed(1)} mi',
  'm' => '${fmtNum(metres, maxDecimals: 0)} m',
  _ => '${(metres / 1000).toStringAsFixed(1)} km',
};

/// A height or a climb: ('64', 'm') or ('210', 'ft').
(String, String) heightParts(double metres, String unit) => unit == 'mi'
    ? (fmtNum((metres * 3.28084).roundToDouble(), maxDecimals: 0), 'ft')
    : (fmtNum(metres.roundToDouble(), maxDecimals: 0), 'm');

/// A predicted time, no finer than it can be known: to 5 seconds under 20
/// minutes, else to the minute.
String fmtAbout(Duration d) {
  if (d.inMinutes < 20) {
    final s = (d.inSeconds / 5).round() * 5;
    return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
  }
  final m = (d.inSeconds / 60).round();
  return m < 60 ? '$m min' : '${m ~/ 60} h ${m % 60} min';
}

/// "2.3 kilometres" for screen readers.
String speakDistance(double metres, String unit) => switch (unit) {
  'mi' => '${(metres / 1609.344).toStringAsFixed(1)} miles',
  'm' => '${metres.round()} metres',
  _ => '${(metres / 1000).toStringAsFixed(1)} kilometres',
};

/// The full kilometres or miles, without the last part.
List<TrackSplit> wholeSplits(TrackStats s, String unit) => [
  for (final x in s.splits)
    if (x.metres >= (unit == 'mi' ? 1609 : 1000)) x,
];
