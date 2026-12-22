/// Training load: how hard a workout felt times how long it took
/// (session-RPE, Foster 1998 and 2001). It works for lifting and for runs,
/// and needs no watch (review: Haddad et al. 2017).
///
/// The app compares a person's week with their own usual weeks. It does not
/// use the "acute to chronic ratio" and never turns load into an injury risk:
/// that use has been heavily criticised (Impellizzeri et al. 2020, 2021).
library;

import 'dart:math' as math;

import '../core/dates.dart';
import 'stats.dart';

/// The 0–10 answers to "How hard was the whole workout?" (Foster 2001).
const effortWords = [
  'Rest',
  'Very, very easy',
  'Easy',
  'Moderate',
  'Somewhat hard',
  'Hard',
  'Hard',
  'Very hard',
  'Very hard',
  'Very hard',
  'Maximal',
];

/// One workout or run, for load.
class LoadItem {
  const LoadItem({required this.day, required this.minutes, required this.effort, this.id});
  final DateTime day;
  final double minutes;

  /// 0–10, or null when the person did not answer.
  final int? effort;
  final String? id;

  double? get load => effort == null ? null : minutes * effort!;
}

/// Seven days of load.
class LoadWeek {
  const LoadWeek({required this.from, required this.byDay, required this.items, required this.rated});
  final DateTime from;

  /// Seven values, rest days as 0: resting is a real zero, unlike a missing
  /// reading.
  final List<double> byDay;
  final int items;
  final int rated;

  double get total => byDay.fold(0, (a, b) => a + b);

  /// All, or nearly all, workouts have an answer, so the total is not too low.
  bool get isComplete => items == 0 || rated / items >= 0.8;

  /// Average daily load divided by its spread. High means every day is the
  /// same, with no easy days (Foster 1998). Null in a week without load.
  double? get monotony {
    final m = meanOf(byDay);
    if (m <= 0) return null;
    final sd = sdOf(byDay);
    return sd == 0 ? null : m / sd;
  }

  double? get strain => switch (monotony) {
    null => null,
    final m => total * m,
  };
}

/// The seven days that end on [to].
LoadWeek loadWeek(Iterable<LoadItem> items, DateTime to) {
  final from = addDays(to, -6);
  final days = List.filled(7, 0.0);
  var n = 0, rated = 0;
  for (final i in items) {
    if (i.day.isBefore(from) || i.day.isAfter(to)) continue;
    n++;
    final l = i.load;
    if (l == null) continue;
    rated++;
    days[daysBetween(from, i.day)] += l;
  }
  return LoadWeek(from: from, byDay: days, items: n, rated: rated);
}

/// This week against the four weeks before it.
class LoadCompare {
  const LoadCompare({required this.week, required this.before, required this.usual});
  final LoadWeek week;

  /// Oldest first.
  final List<LoadWeek> before;

  /// The person's usual range, or null with too few weeks to say.
  final ({double low, double high, double mean})? usual;

  Against? get state {
    final u = usual;
    if (u == null || !week.isComplete) return null;
    return week.total > u.high
        ? Against.above
        : week.total < u.low
        ? Against.below
        : Against.within;
  }

  /// This week as a share of the usual week, for example 1.2.
  double? get ratio => usual == null || usual!.mean <= 0 ? null : week.total / usual!.mean;
}

/// "Usual" is the mean of the four earlier weeks, one standard deviation each
/// way and at least 15%. It needs three complete weeks with training.
LoadCompare compareLoad(Iterable<LoadItem> items, DateTime today) {
  final list = items.toList();
  final before = [for (var w = 4; w >= 1; w--) loadWeek(list, addDays(today, -7 * w))];
  final usable = [
    for (final w in before)
      if (w.rated > 0 && w.isComplete) w.total,
  ];
  ({double low, double high, double mean})? usual;
  if (usable.length >= 3) {
    final m = meanOf(usable), half = math.max(sdOf(usable), m * 0.15);
    usual = (low: math.max(0, m - half), high: m + half, mean: m);
  }
  return LoadCompare(week: loadWeek(list, today), before: before, usual: usual);
}
