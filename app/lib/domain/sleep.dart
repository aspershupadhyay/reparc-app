/// Sleep from a watch or a phone: nights, length, timing, and regularity.
///
/// A device estimates sleep from movement and heart rate. Against a sleep
/// lab, such devices find sleep well but miss much of the time awake, and
/// their stages are less certain (Chinoy et al. 2021). So the app judges
/// length and regularity, and only shows stages.
library;

import 'dart:math' as math;

import '../core/dates.dart';
import 'stats.dart';

enum SleepStage {
  /// Asleep, stage not known.
  asleep('Asleep'),
  light('Light'),
  deep('Deep'),
  rem('REM'),
  awake('Awake');

  const SleepStage(this.label);
  final String label;
  bool get isAsleep => this != SleepStage.awake;
}

/// One stretch from the health store, in local time.
class SleepSpan {
  const SleepSpan(this.start, this.end, this.stage, this.source);
  final DateTime start;
  final DateTime end;
  final SleepStage stage;

  /// The app or device that recorded it.
  final String source;

  int get minutes => math.max(0, end.difference(start).inMinutes);
}

/// One night, or the longest sleep that ended on [day].
class SleepNight {
  SleepNight({required this.day, required this.spans, required this.source});

  /// The local day the person woke up on.
  final DateTime day;

  /// In time order, from one source.
  final List<SleepSpan> spans;
  final String source;

  DateTime get start => spans.first.start;
  DateTime get end => spans.map((s) => s.end).reduce((a, b) => a.isAfter(b) ? a : b);

  /// Time asleep: every stretch that is not awake, each minute once.
  late final int asleepMin = _union(spans.where((s) => s.stage.isAsleep));
  int get inBedMin => end.difference(start).inMinutes;
  int stageMin(SleepStage s) => _union(spans.where((x) => x.stage == s));
  bool get hasStages => spans.any((s) => s.stage == SleepStage.deep || s.stage == SleepStage.rem);

  double get hours => asleepMin / 60;
}

int _union(Iterable<SleepSpan> spans) {
  final s = spans.toList()..sort((a, b) => a.start.compareTo(b.start));
  var total = Duration.zero;
  DateTime? from, to;
  for (final x in s) {
    if (!x.end.isAfter(x.start)) continue;
    if (to == null || x.start.isAfter(to)) {
      if (to != null) total += to.difference(from!);
      from = x.start;
      to = x.end;
    } else if (x.end.isAfter(to)) {
      to = x.end;
    }
  }
  if (to != null) total += to.difference(from!);
  return total.inMinutes;
}

/// Groups raw stretches into nights, newest last.
///
/// - Two devices can record the same night. The app uses one of them: the
///   one with stages, then the one with more sleep. It never adds them up.
/// - Stretches less than 90 minutes apart are one sleep. The longest sleep
///   that ends on a day is that day's night; shorter ones are naps and are
///   left out.
/// - A sleep under one hour is not a night.
List<SleepNight> nightsFrom(Iterable<SleepSpan> spans) {
  final bySource = <String, List<SleepSpan>>{};
  for (final s in spans) {
    if (s.end.isAfter(s.start)) (bySource[s.source] ??= []).add(s);
  }
  final best = <DateTime, SleepNight>{};
  for (final MapEntry(key: source, value: list) in bySource.entries) {
    list.sort((a, b) => a.start.compareTo(b.start));
    final blocks = <List<SleepSpan>>[];
    DateTime? end;
    for (final s in list) {
      if (end == null || s.start.difference(end) >= const Duration(minutes: 90)) {
        blocks.add([s]);
        end = s.end;
      } else {
        blocks.last.add(s);
        if (s.end.isAfter(end)) end = s.end;
      }
    }
    for (final b in blocks) {
      // A night starts and ends with sleep, not with lying awake.
      while (b.length > 1 && !b.first.stage.isAsleep) {
        b.removeAt(0);
      }
      while (b.length > 1 && !b.last.stage.isAsleep) {
        b.removeLast();
      }
      final to = b.map((s) => s.end).reduce((a, x) => a.isAfter(x) ? a : x);
      final n = SleepNight(day: dayOf(to), spans: b, source: source);
      if (n.asleepMin < 60) continue;
      final cur = best[n.day];
      if (cur == null || _better(n, cur)) best[n.day] = n;
    }
  }
  return best.values.toList()..sort((a, b) => a.day.compareTo(b.day));
}

bool _better(SleepNight a, SleepNight b) {
  if (a.source != b.source && a.hasStages != b.hasStages) {
    // Stages win, unless that device only saw a piece of the night.
    final staged = a.hasStages ? a : b, plain = a.hasStages ? b : a;
    if (staged.asleepMin >= plain.asleepMin * 0.6) return identical(staged, a);
  }
  return a.asleepMin > b.asleepMin;
}

/// Recommended hours for an age, lowest and highest.
///
/// 13–17: 8–10 h (AASM 2016). 18–64: at least 7 h (AASM and SRS 2015);
/// 7–9 h (National Sleep Foundation 2015). 65 and over: 7–8 h (NSF 2015).
({double low, double high}) sleepRange(int? age) => switch (age) {
  final a? when a < 18 => (low: 8, high: 10),
  final a? when a >= 65 => (low: 7, high: 8),
  _ => (low: 7, high: 9),
};

/// Sleep Regularity Index: how likely the person is in the same state,
/// asleep or awake, at the same clock time on two days in a row. 100 is the
/// same sleep every day; 0 is what random sleep gives (Phillips et al.
/// 2017). It compares only pairs of days that both have a night.
///
/// Null with fewer than five such pairs.
({double value, int pairs})? sleepRegularity(List<SleepNight> nights, {required DateTime today, int days = 14}) {
  const step = 5;
  final from = addDays(today, -(days - 1));
  final byDay = {
    for (final n in nights)
      if (!n.day.isBefore(from) && !n.day.isAfter(today)) n.day: n,
  };
  // One row per noon-to-noon day, so a night is never cut in two.
  List<bool>? row(DateTime day) {
    final n = byDay[day];
    if (n == null) return null;
    final prev = addDays(day, -1), noon = DateTime(prev.year, prev.month, prev.day, 12);
    final out = List.filled(24 * 60 ~/ step, false);
    for (final s in n.spans.where((s) => s.stage.isAsleep)) {
      final a = s.start.difference(noon).inMinutes ~/ step, b = s.end.difference(noon).inMinutes ~/ step;
      for (var i = math.max(0, a); i < math.min(out.length, b); i++) {
        out[i] = true;
      }
    }
    return out;
  }

  var same = 0, all = 0, pairs = 0;
  List<bool>? before = row(from);
  for (var d = addDays(from, 1); !d.isAfter(today); d = addDays(d, 1)) {
    final now = row(d);
    if (before != null && now != null) {
      pairs++;
      for (var i = 0; i < now.length; i++) {
        all++;
        if (now[i] == before[i]) same++;
      }
    }
    before = now;
  }
  if (pairs < 5) return null;
  return (value: (-100 + 200 * same / all).clamp(0.0, 100.0), pairs: pairs);
}

/// A clock time as minutes after noon, so 23:30 and 00:30 are an hour apart.
double _afterNoon(DateTime t) => ((t.hour * 60 + t.minute - 12 * 60) % (24 * 60)).toDouble();

/// Usual time of falling asleep and waking, as the middle value. Null with
/// fewer than three nights.
({int bedMinute, int wakeMinute, int nights})? usualTimes(List<SleepNight> nights) {
  if (nights.length < 3) return null;
  int mid(List<double> v) {
    v.sort();
    final m = v.length.isOdd ? v[v.length ~/ 2] : (v[v.length ~/ 2 - 1] + v[v.length ~/ 2]) / 2;
    return ((m + 12 * 60) % (24 * 60)).round();
  }

  return (
    bedMinute: mid([for (final n in nights) _afterNoon(n.start)]),
    wakeMinute: mid([for (final n in nights) _afterNoon(n.end)]),
    nights: nights.length,
  );
}

/// Hours asleep per wake-up day.
Map<DateTime, double> hoursByDay(Iterable<SleepNight> nights) => {for (final n in nights) n.day: n.hours};

/// Average hours over the [days] that end on [today], with the nights it
/// rests on. Null with fewer than [weekMinReadings] nights.
({double hours, int nights, int short})? sleepAverage(
  List<SleepNight> nights, {
  required DateTime today,
  required int? age,
  int days = 7,
}) {
  final v = valuesBetween(hoursByDay(nights), addDays(today, -(days - 1)), today);
  if (v.length < weekMinReadings) return null;
  final low = sleepRange(age).low;
  return (hours: meanOf(v), nights: v.length, short: v.where((h) => h < low).length);
}
