/// Today's readiness: a few separate signals, each compared with the
/// person's own normal, and one plain rule that turns them into advice.
///
/// There is no 0–100 score. No published formula turns these signals into one
/// number, so a score would look more exact than the evidence. The person
/// sees each signal, its normal range, and the rule.
library;

import 'dart:math' as math;

import '../core/dates.dart';
import 'load.dart';
import 'sleep.dart';
import 'stats.dart';

/// A morning check-in: four answers from 1 (worst) to 5 (best). The items
/// follow the short wellness questionnaire of McLean et al. 2010.
///
/// How a person says they feel tracks training load better than most
/// measured signals (Saw et al. 2016), so the check-in counts as much as
/// a watch.
class CheckIn {
  const CheckIn({
    required this.day,
    required this.energy,
    required this.sleep,
    required this.soreness,
    required this.mood,
    this.unwell = false,
  });
  final DateTime day;
  final int energy;
  final int sleep;

  /// 5 is no soreness.
  final int soreness;

  /// 5 is relaxed, 1 is very stressed.
  final int mood;

  /// Ill, or in pain that is more than normal soreness.
  final bool unwell;

  double get mean => (energy + sleep + soreness + mood) / 4;
}

enum SignalKind {
  feeling('How you feel'),
  sleep('Sleep'),
  hrv('Heart rate variability'),
  resting('Resting heart rate'),
  load('Training load');

  const SignalKind(this.label);
  final String label;
}

enum SignalState {
  /// Not enough days yet to know what is normal.
  learning,
  good,

  /// Outside normal in the direction that asks for care.
  low,
}

/// One signal, ready to draw: the value, its normal band, and the scale.
class Signal {
  const Signal({
    required this.kind,
    required this.state,
    required this.value,
    required this.detail,
    this.at,
    this.low,
    this.high,
    this.min,
    this.max,
    this.have = 0,
    this.need = 0,
  });
  final SignalKind kind;
  final SignalState state;

  /// Shown on the right, for example "52 bpm".
  final String value;

  /// One short sentence.
  final String detail;

  /// Position data in the signal's own unit. Null when there is no band.
  final double? at, low, high, min, max;

  /// Days so far and days needed, while [state] is learning.
  final int have, need;

  bool get hasBand => at != null && low != null && high != null && min != null && max != null && max! > min!;
}

enum Verdict {
  /// Fewer than two signals have an answer.
  unknown('Not enough to say yet'),
  ready('Ready to train'),
  steady('Train, but keep some in hand'),
  easy('Keep today easy'),
  rest('Rest today');

  const Verdict(this.title);
  final String title;
}

class Readiness {
  const Readiness({required this.verdict, required this.advice, required this.signals});
  final Verdict verdict;
  final String advice;
  final List<Signal> signals;

  List<Signal> get low => [
    for (final s in signals)
      if (s.state == SignalState.low) s,
  ];
  int get known => signals.where((s) => s.state != SignalState.learning).length;
}

/// The inputs, as plain numbers per local day.
class ReadinessInput {
  const ReadinessInput({
    required this.today,
    this.age,
    this.checkIns = const [],
    this.nights = const [],
    this.hrvMs = const {},
    this.restingBpm = const {},
    this.load,
    this.hasSleepSource = false,
    this.hasHrvSource = false,
    this.hasRestingSource = false,
  });
  final DateTime today;
  final int? age;
  final List<CheckIn> checkIns;
  final List<SleepNight> nights;

  /// In milliseconds. RMSSD on Android, SDNN on iPhone: the two are never
  /// mixed, because a phone gives only one of them.
  final Map<DateTime, double> hrvMs;
  final Map<DateTime, double> restingBpm;
  final LoadCompare? load;

  /// The person shares this type, so it is listed even while it is empty.
  final bool hasSleepSource, hasHrvSource, hasRestingSource;
}

/// Works out the signals and the advice.
///
/// The rule, in order:
/// 1. Unwell today → rest.
/// 2. Heart rate variability low, or two or more signals low → easy.
/// 3. One signal low → train, with two or three reps left in each set.
/// 4. Two or more signals known and none low → ready.
///
/// Going easier when the weekly HRV average falls under a person's own band
/// is how HRV-guided training works (Plews et al. 2013). The other lines are
/// the app's own cautious choices, and the methods page says so.
Readiness readinessOf(ReadinessInput i) {
  final signals = [?_feeling(i), ?_sleep(i), ?_hrv(i), ?_resting(i), ?_load(i)];
  final today = i.checkIns.where((c) => c.day == i.today).lastOrNull;
  final low = [
    for (final s in signals)
      if (s.state == SignalState.low) s.kind,
  ];
  final known = signals.where((s) => s.state != SignalState.learning).length;
  final (Verdict v, String advice) = today?.unwell ?? false
      ? (Verdict.rest, 'You said you feel unwell. Train again when you feel normal. See a doctor if it gets worse.')
      : low.contains(SignalKind.hrv) || low.length >= 2
      ? (Verdict.easy, 'Do a short, light workout or take the day off. ${_why(low)}')
      : low.length == 1
      ? (Verdict.steady, 'Do your plan and stop each set with 2 to 3 reps left. ${_why(low)}')
      : known >= 2
      ? (Verdict.ready, 'None of your $known signals is worse than your normal.')
      : (Verdict.unknown, 'Answer the check-in each morning, or connect a watch.');
  return Readiness(verdict: v, advice: advice, signals: signals);
}

String _why(List<SignalKind> low) {
  String part(SignalKind k) => switch (k) {
    SignalKind.feeling => 'you feel worse than usual',
    SignalKind.sleep => 'you slept too little',
    SignalKind.hrv => 'your heart rate variability is under your normal',
    SignalKind.resting => 'your resting heart rate is over your normal',
    SignalKind.load => 'this week is heavier than your usual weeks',
  };
  final p = [for (final k in low) part(k)];
  final s = p.length == 1 ? p.single : '${p.sublist(0, p.length - 1).join(', ')} and ${p.last}';
  return '${s[0].toUpperCase()}${s.substring(1)}.';
}

String _n(double v, [int d = 0]) {
  final s = v.toStringAsFixed(d);
  // 1,478, as everywhere else in the app.
  return v.abs() < 1000 ? s : s.replaceAllMapped(RegExp(r'\B(?=(\d{3})+$)'), (_) => ',');
}

Signal? _feeling(ReadinessInput i) {
  final c = i.checkIns.where((c) => c.day == i.today).lastOrNull;
  if (c == null) return null;
  final byDay = {for (final x in i.checkIns) x.day: x.mean};
  // Half a point of five is the least change that is worth a word.
  final b = baselineOf(byDay, today: i.today, minHalf: 0.5);
  final floor = b?.low ?? 2.5;
  final isLow = c.mean < floor || c.mean <= 2;
  return Signal(
    kind: SignalKind.feeling,
    state: isLow ? SignalState.low : SignalState.good,
    value: '${_n(c.mean, 1)} of 5',
    detail: b == null ? 'Your normal shows after $baselineMinDays check-ins' : 'Usually ${_n(b.mean, 1)}',
    at: c.mean,
    low: b?.low,
    high: b == null ? null : math.min(5, b.high),
    min: 1,
    max: 5,
    have: byDay.length,
    need: baselineMinDays,
  );
}

Signal? _sleep(ReadinessInput i) {
  if (!i.hasSleepSource && i.nights.isEmpty) return null;
  final range = sleepRange(i.age);
  final last = i.nights.where((n) => n.day == i.today).lastOrNull;
  final avg = sleepAverage(i.nights, today: i.today, age: i.age);
  if (last == null && avg == null) {
    return Signal(
      kind: SignalKind.sleep,
      state: SignalState.learning,
      value: 'No data',
      detail: 'No sleep recorded for last night',
      have: valuesBetween(hoursByDay(i.nights), addDays(i.today, -6), i.today).length,
      need: weekMinReadings,
    );
  }
  // Last night at least an hour short, or a short week.
  final shortNight = last != null && last.hours < range.low - 1;
  final shortWeek = avg != null && avg.hours < range.low - 0.5;
  final h = last?.hours ?? avg!.hours;
  return Signal(
    kind: SignalKind.sleep,
    state: shortNight || shortWeek ? SignalState.low : SignalState.good,
    value: fmtHours(h),
    detail: last == null
        ? 'Week average. Last night is missing'
        : avg == null
        ? 'Aim for ${_n(range.low)} hours or more'
        : 'Week average ${fmtHours(avg.hours)}',
    at: h,
    low: range.low,
    high: range.high,
    min: math.min(4, h),
    max: math.max(11, h),
  );
}

/// The average works on logarithms, as in the HRV studies, because raw HRV
/// is skewed. The value shown is turned back into milliseconds.
Signal? _hrv(ReadinessInput i) {
  if (!i.hasHrvSource && i.hrvMs.isEmpty) return null;
  final ln = {
    for (final e in i.hrvMs.entries)
      if (e.value > 0) e.key: math.log(e.value),
  };
  final b = baselineOf(ln, today: i.today, minHalf: 0.03), w = weekAverage(ln, i.today);
  if (b == null || w == null) {
    return _learning(SignalKind.hrv, ln, i.today, w == null ? null : '${_n(math.exp(w.mean))} ms');
  }
  final isLow = w.mean < b.low;
  return Signal(
    kind: SignalKind.hrv,
    state: isLow ? SignalState.low : SignalState.good,
    value: '${_n(math.exp(w.mean))} ms',
    detail: 'Week average. Normal ${_n(math.exp(b.low))}–${_n(math.exp(b.high))} ms',
    at: w.mean,
    low: b.low,
    high: b.high,
    min: math.min(b.mean - 5 * b.half, w.mean),
    max: math.max(b.mean + 5 * b.half, w.mean),
    have: b.days,
  );
}

Signal? _resting(ReadinessInput i) {
  if (!i.hasRestingSource && i.restingBpm.isEmpty) return null;
  final b = baselineOf(i.restingBpm, today: i.today, minHalf: 1), w = weekAverage(i.restingBpm, i.today);
  if (b == null || w == null) {
    return _learning(SignalKind.resting, i.restingBpm, i.today, w == null ? null : '${_n(w.mean)} bpm');
  }
  return Signal(
    kind: SignalKind.resting,
    state: w.mean > b.high ? SignalState.low : SignalState.good,
    value: '${_n(w.mean)} bpm',
    detail: 'Week average. Normal ${_n(b.low)}–${_n(b.high)} bpm',
    at: w.mean,
    low: b.low,
    high: b.high,
    min: math.min(b.mean - 5 * b.half, w.mean),
    max: math.max(b.mean + 5 * b.half, w.mean),
    have: b.days,
  );
}

Signal? _learning(SignalKind kind, Map<DateTime, double> byDay, DateTime today, String? value) {
  final from = addDays(today, -(baselineDays + 6));
  final n = byDay.keys.where((d) => !d.isBefore(from)).length;
  return Signal(
    kind: kind,
    state: SignalState.learning,
    value: value ?? 'Learning',
    detail: n >= baselineMinDays
        ? 'Needs $weekMinReadings readings this week'
        : 'Learning your normal: $n of $baselineMinDays days',
    have: n,
    need: baselineMinDays,
  );
}

Signal? _load(ReadinessInput i) {
  final l = i.load;
  if (l == null || (l.week.items == 0 && l.before.every((w) => w.items == 0))) return null;
  final u = l.usual, state = l.state;
  if (u == null || state == null) {
    final weeks = l.before.where((w) => w.rated > 0 && w.isComplete).length;
    return Signal(
      kind: SignalKind.load,
      state: SignalState.learning,
      value: _n(l.week.total),
      detail: l.week.isComplete
          ? 'Learning your usual week: $weeks of 3 weeks'
          : 'Rate your workouts: ${l.week.rated} of ${l.week.items} have an answer',
      have: weeks,
      need: 3,
    );
  }
  final top = math.max(u.high * 1.6, l.week.total);
  return Signal(
    kind: SignalKind.load,
    state: state == Against.above ? SignalState.low : SignalState.good,
    value: _n(l.week.total),
    detail: 'Last 7 days. Usual ${_n(u.low)}–${_n(u.high)}',
    at: l.week.total,
    low: u.low,
    high: u.high,
    min: 0,
    max: top,
  );
}

/// "7 h 25 min", "8 h", or "20 min".
String fmtHours(double h) {
  final m = (h * 60).round();
  if (m < 60) return '$m min';
  return m % 60 == 0 ? '${m ~/ 60} h' : '${m ~/ 60} h ${m % 60} min';
}
