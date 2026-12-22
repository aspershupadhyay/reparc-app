/// Small statistics shared by the analytics engine: a person's own normal
/// range, and a trend line that says when a change is more than scatter.
///
/// Rules for all of it (handbook 6): a missing day is never filled in or
/// read as zero, and every answer says how many days it rests on.
library;

import 'dart:math' as math;

import '../core/dates.dart';

double meanOf(Iterable<double> v) => v.isEmpty ? double.nan : v.reduce((a, b) => a + b) / v.length;

/// Sample standard deviation. Zero for fewer than two values.
double sdOf(Iterable<double> v) {
  final n = v.length;
  if (n < 2) return 0;
  final m = meanOf(v);
  return math.sqrt(v.fold(0.0, (a, x) => a + (x - m) * (x - m)) / (n - 1));
}

/// Values from [from] to [to], both days included, oldest first.
List<double> valuesBetween(Map<DateTime, double> byDay, DateTime from, DateTime to) => [
  for (final e in (byDay.entries.toList()..sort((a, b) => a.key.compareTo(b.key))))
    if (!e.key.isBefore(from) && !e.key.isAfter(to) && e.value.isFinite) e.value,
];

/// What is normal for this person: the mean of their own earlier days, and
/// a band of half a standard deviation on each side.
///
/// Half a standard deviation is the "smallest worthwhile change" used for
/// heart rate variability (Plews et al. 2012, 2013).
class Baseline {
  const Baseline({required this.mean, required this.sd, required this.days, required this.half});
  final double mean;
  final double sd;

  /// Days with a value behind it.
  final int days;

  /// Half the width of the normal band.
  final double half;

  double get low => mean - half;
  double get high => mean + half;
}

/// Days used for "your normal": 60 days that end before this week, so a
/// bad week cannot hide inside its own baseline.
const baselineDays = 60;

/// Fewest days with a value before the app says what is normal.
const baselineMinDays = 14;

/// Fewest readings in a week before its average is used. Three random days a
/// week gave the same answer as seven in trained triathletes (Plews et al.
/// 2014).
const weekMinReadings = 3;

/// The baseline for the week that ends on [today]. Null while there are too
/// few days. [minHalf] keeps the band wider than the device can resolve.
Baseline? baselineOf(Map<DateTime, double> byDay, {required DateTime today, double minHalf = 0}) {
  final to = addDays(today, -7), from = addDays(to, -(baselineDays - 1));
  final v = valuesBetween(byDay, from, to);
  if (v.length < baselineMinDays) return null;
  final sd = sdOf(v);
  return Baseline(mean: meanOf(v), sd: sd, days: v.length, half: math.max(sd / 2, minHalf));
}

/// Average of the seven days that end on [today], or null with fewer than
/// [weekMinReadings] readings.
({double mean, int days})? weekAverage(Map<DateTime, double> byDay, DateTime today) {
  final v = valuesBetween(byDay, addDays(today, -6), today);
  return v.length < weekMinReadings ? null : (mean: meanOf(v), days: v.length);
}

/// Where a value sits against the normal band.
enum Against { below, within, above }

Against against(double v, Baseline b) => v < b.low
    ? Against.below
    : v > b.high
    ? Against.above
    : Against.within;

/// A straight line through dated values.
class TrendLine {
  const TrendLine({
    required this.perDay,
    required this.error,
    required this.start,
    required this.end,
    required this.first,
    required this.last,
    required this.points,
  });

  /// Change per day, and its standard error.
  final double perDay;
  final double error;

  /// The line's value on the first and the last day.
  final double start;
  final double end;
  final DateTime first;
  final DateTime last;
  final int points;

  int get days => daysBetween(first, last);
  double get change => end - start;
  double get perWeek => perDay * 7;

  /// True when the slope is at least twice its own error: the change is
  /// larger than the scatter of the readings explains.
  bool get isClear => perDay != 0 && perDay.abs() >= 2 * error;
}

/// Whole days from [a] to [b], correct over a clock change.
int daysBetween(DateTime a, DateTime b) =>
    DateTime.utc(b.year, b.month, b.day).difference(DateTime.utc(a.year, a.month, a.day)).inDays;

/// Least-squares line through [byDay]. Null with fewer than [minPoints]
/// values or a span under [minDays] days.
TrendLine? trendLine(Map<DateTime, double> byDay, {int minPoints = 4, int minDays = 14}) {
  final e = [
    for (final x in byDay.entries)
      if (x.value.isFinite) x,
  ]..sort((a, b) => a.key.compareTo(b.key));
  if (e.length < minPoints) return null;
  final first = e.first.key, last = e.last.key;
  final span = daysBetween(first, last);
  if (span < minDays) return null;
  final xs = [for (final p in e) daysBetween(first, p.key).toDouble()], ys = [for (final p in e) p.value];
  final mx = meanOf(xs), my = meanOf(ys);
  var sxx = 0.0, sxy = 0.0;
  for (var i = 0; i < xs.length; i++) {
    sxx += (xs[i] - mx) * (xs[i] - mx);
    sxy += (xs[i] - mx) * (ys[i] - my);
  }
  if (sxx == 0) return null;
  final slope = sxy / sxx, at0 = my - slope * mx;
  var rss = 0.0;
  for (var i = 0; i < xs.length; i++) {
    final r = ys[i] - (at0 + slope * xs[i]);
    rss += r * r;
  }
  final error = xs.length > 2 ? math.sqrt(rss / (xs.length - 2) / sxx) : double.infinity;
  return TrendLine(
    perDay: slope,
    error: error,
    start: at0,
    end: at0 + slope * span,
    first: first,
    last: last,
    points: e.length,
  );
}

/// Centred average of up to [reach] readings on each side, for the calm line
/// over the raw dots. It never makes up a value for a missing day.
List<double> smooth(List<double> v, {int reach = 2}) => [
  for (var i = 0; i < v.length; i++) meanOf(v.sublist(math.max(0, i - reach), math.min(v.length, i + reach + 1))),
];
