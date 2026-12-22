/// How each exercise moves over time, from saved sets.
library;

import '../core/dates.dart';
import '../data/workout_repository.dart';
import 'analytics.dart';
import 'stats.dart';

const _kgPerLb = 0.45359237;

/// What a [LiftLine] measures.
enum LiftMeasure {
  oneRep('Estimated max for one rep'),
  heaviest('Heaviest set'),
  reps('Most reps in a set');

  const LiftMeasure(this.label);
  final String label;
}

/// One exercise's best per training day.
class LiftLine {
  LiftLine({
    required this.exerciseId,
    required this.name,
    required this.unit,
    required this.byDay,
    this.measure = LiftMeasure.oneRep,
  });
  final LiftMeasure measure;
  final String exerciseId;
  final String name;

  /// 'kg' or 'lb' for an estimated one-rep max, 'reps' for a move without
  /// weight.
  final String unit;

  /// Oldest first.
  final Map<DateTime, double> byDay;

  bool get isWeight => measure != LiftMeasure.reps;
  double get latest => byDay.values.last;
  double get best => byDay.values.reduce((a, b) => a > b ? a : b);
  late final TrendLine? trend = trendLine(byDay);

  /// The change over the period, or null when the days do not show a clear
  /// one. A single good or bad day is not a change.
  double? get change => switch (trend) {
    final t? when t.isClear => t.change,
    _ => null,
  };

  /// [change] as a share of where the line started.
  double get growth => switch ((change, trend)) {
    (final c?, final t?) when t.start > 0 => c / t.start,
    _ => 0,
  };
}

/// Lines for every exercise with two or more days in [sets], the most used
/// first. Weighted exercises use the best estimated one-rep max of the day
/// (sets of 1 to 10 reps). One that is always done for more reps uses its
/// heaviest set, because the estimate is not reliable there. The others use
/// the most reps in one set. [minDays] 1 also gives an exercise done once.
List<LiftLine> liftLines(Iterable<SetRecord> sets, {required String unit, int minDays = 2}) {
  final weight = <String, Map<DateTime, double>>{}, reps = <String, Map<DateTime, double>>{};
  final heavy = <String, Map<DateTime, double>>{};
  double inUnit(double v, String from) {
    final kg = from == 'lb' ? v * _kgPerLb : v;
    return unit == 'lb' ? kg / _kgPerLb : kg;
  }

  final names = <String, String>{}, uses = <String, int>{};
  for (final r in workingSets(sets)) {
    final id = r.exercise.id, n = r.set.reps;
    if (n == null || n < 1) continue;
    names[id] = r.exercise.name;
    uses[id] = (uses[id] ?? 0) + 1;
    final day = localDayOfInstant(r.session.startedAt, r.session.utcOffsetMinutes);
    void keep(Map<String, Map<DateTime, double>> into, double v) {
      final m = into[id] ??= {};
      if (v > (m[day] ?? 0)) m[day] = v;
    }

    final load = r.set.load, from = r.set.loadUnit;
    if (load == null || load == 0) {
      keep(reps, n.toDouble());
    } else if (from != null && load > 0) {
      keep(heavy, inUnit(load, from));
      if (setEstimate(r) case final e?) keep(weight, inUnit(e, from));
    }
  }
  final out = <LiftLine>[
    for (final MapEntry(key: id, value: name) in names.entries)
      if ((weight[id], heavy[id], reps[id]) case (final w, final h, final n))
        if ((w?.length ?? 0) >= minDays && w!.length * 2 >= h!.length)
          LiftLine(exerciseId: id, name: name, unit: unit, byDay: _sorted(w))
        else if ((h?.length ?? 0) >= minDays)
          LiftLine(exerciseId: id, name: name, unit: unit, byDay: _sorted(h!), measure: LiftMeasure.heaviest)
        else if (h == null && (n?.length ?? 0) >= minDays)
          LiftLine(exerciseId: id, name: name, unit: 'reps', byDay: _sorted(n!), measure: LiftMeasure.reps),
  ];
  return out..sort((a, b) => uses[b.exerciseId]!.compareTo(uses[a.exerciseId]!));
}

Map<DateTime, double> _sorted(Map<DateTime, double> m) =>
    Map.fromEntries(m.entries.toList()..sort((a, b) => a.key.compareTo(b.key)));

/// The lift that grew most, as a share of itself, or null when none shows a
/// clear rise. Weight comes before reps.
LiftLine? topLift(List<LiftLine> lines) {
  LiftLine? best;
  for (final l in lines) {
    if (l.growth <= 0) continue;
    if (best == null || (l.isWeight && !best.isWeight) || (l.isWeight == best.isWeight && l.growth > best.growth)) {
      best = l;
    }
  }
  return best;
}

/// Whether the workout [sessionId] holds a new best among [sets] of one
/// exercise: the best estimated one-rep max, else the heaviest load, else the
/// most reps. A first time is not a new best.
bool isNewBest(Iterable<SetRecord> sets, String sessionId) {
  final work = workingSets(sets).toList();
  final now = work.where((r) => r.session.id == sessionId).toList();
  if (now.isEmpty) return false;
  final before = work.where((r) => r.session.startedAt.isBefore(now.first.session.startedAt)).toList();
  double kg(double v, String? unit) => unit == 'lb' ? v * _kgPerLb : v;
  double? est(SetRecord r) => switch (setEstimate(r)) {
    final e? => kg(e, r.set.loadUnit),
    _ => null,
  };
  double? load(SetRecord r) => switch (r.set.load) {
    final l? when l > 0 => kg(l, r.set.loadUnit),
    _ => null,
  };
  double? best(Iterable<SetRecord> of, double? Function(SetRecord) f) {
    double? out;
    for (final v in of.map(f)) {
      if (v != null && (out == null || v > out)) out = v;
    }
    return out;
  }

  for (final (f, least) in [(est, 0.05), (load, 0.05), ((SetRecord r) => r.set.reps?.toDouble(), 0.5)]) {
    final a = best(before, f), b = best(now, f);
    if (a != null && b != null) return b > a + least;
  }
  return false;
}
