/// Weekly sets for each muscle.
library;

import 'analytics.dart';
import '../data/workout_repository.dart';

/// Hard sets for one muscle: one for an exercise that trains it directly, a
/// half for one that uses it as a helper. This "fractional" count fitted
/// muscle growth best in a 2025 analysis of 67 studies (Pelland et al.,
/// preprint).
Map<M, double> fractionalSets<M>(
  Iterable<SetRecord> sets, {
  required ({Set<M> direct, Set<M> helper})? Function(SetRecord) musclesOf,
}) {
  final out = <M, double>{};
  for (final r in workingSets(sets)) {
    final m = musclesOf(r);
    if (m == null) continue;
    for (final x in m.direct) {
      out[x] = (out[x] ?? 0) + 1;
    }
    for (final x in m.helper) {
      if (!m.direct.contains(x)) out[x] = (out[x] ?? 0) + 0.5;
    }
  }
  return out;
}

/// Sets a week that suit most people who want a muscle to grow. More sets
/// give more growth, with less extra from each one (Schoenfeld et al. 2017).
const growthSetsLow = 10.0;
const growthSetsHigh = 20.0;

enum SetsBand { none, low, good, high }

SetsBand setsBand(double perWeek) => perWeek <= 0
    ? SetsBand.none
    : perWeek < growthSetsLow
    ? SetsBand.low
    : perWeek <= growthSetsHigh
    ? SetsBand.good
    : SetsBand.high;
