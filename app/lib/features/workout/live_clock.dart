import '../../core/format.dart';
import '../../data/database.dart';
import '../../data/models.dart';
import '../../data/workout_repository.dart';
import '../../domain/session_time.dart';
import 'guide_controller.dart';
import 'live_set.dart';

/// What the clock in the middle of the bar shows (handbook 4.13).
class LiveClock {
  const LiveClock({required this.label, required this.time, required this.part, required this.spoken});

  /// "Set 2 of 4", "Rest", "Ready", "Paused".
  final String label;

  /// "1:15".
  final String time;

  /// How full the inner ring is. A set fills it, a rest empties it.
  final double part;
  final String spoken;

  @override
  bool operator ==(Object other) => other is LiveClock && other.label == label && other.time == time;
  @override
  int get hashCode => Object.hash(label, time);
}

/// The person rests now: the screen is light. It is black while they lift
/// and before the first set.
///
/// With the guide off, no one ends the rest, so it ends by itself.
bool isResting(SessionDetail d, GuideState g, {required bool guided, required DateTime now}) {
  final s = d.session;
  if (g.phase == GuidePhase.set || s.restStartedAt == null) return false;
  if (guided) return true;
  final left = restRemaining(
    restStartedAt: s.restStartedAt,
    restTargetSec: s.restTargetSec,
    now: s.pausedAt ?? now,
  );
  return left != null && left > Duration.zero;
}

/// "Set 2 of 4", or "Warm-up".
String setOfText(SessionExerciseView e, SetEntry s) {
  if (s.setType == SetType.warmup) return 'Warm-up';
  final n = e.sets.where((x) => x.setType != SetType.warmup).length;
  return '${setName(e, s)} of $n';
}

/// Works out the clock from stored times, never from counted ticks.
LiveClock liveClock(
  SessionDetail d,
  GuideState g, {
  required (SessionExerciseView, SetEntry)? next,
  required bool guided,
  required DateTime now,
}) {
  final s = d.session, paused = s.status == SessionStatus.paused, at = s.pausedAt ?? now;
  LiveClock face(String label, Duration t, double part, String spoken) => LiveClock(
    label: paused ? 'Paused' : label,
    time: fmtClock(t.isNegative ? Duration.zero : t),
    part: part.clamp(0.0, 1.0),
    spoken: paused ? 'Paused. $spoken' : spoken,
  );
  // A set the person ends has no end to fill towards: the ring is full
  // after 40 seconds, about as long as a set of 10 takes.
  double open(Duration t) => (t.inMilliseconds / 40000).clamp(0.004, 1);

  if (g.phase == GuidePhase.set) {
    final on = d.exercises.where((e) => e.sets.any((x) => x.id == g.setId)).firstOrNull;
    final set = on?.sets.firstWhere((x) => x.id == g.setId);
    final t = g.pausedSec != null || g.startedAt == null
        ? Duration(seconds: g.pausedSec ?? 0)
        : at.difference(g.startedAt!);
    final label = on == null || set == null ? 'Set' : setOfText(on, set);
    if (g.targetSec > 0) {
      final left = Duration(seconds: g.targetSec) - t;
      return face(label, left, t.inMilliseconds / (g.targetSec * 1000), '$label, ${speakDuration(left)} left');
    }
    return face(label, t, open(t), '$label, ${speakDuration(t)}');
  }
  if (isResting(d, g, guided: guided, now: now)) {
    final left =
        restRemaining(restStartedAt: s.restStartedAt, restTargetSec: s.restTargetSec, now: at) ?? Duration.zero;
    final total = (s.restTargetSec ?? 0) * 1000;
    // Rounded up, so a rest of 1:30 starts on 1:30 and ends on 0:00.
    final shown = Duration(seconds: (left.inMilliseconds / 1000).ceil());
    return left > Duration.zero
        ? face('Rest', shown, total == 0 ? 0 : left.inMilliseconds / total, 'Rest, ${speakDuration(shown)} left')
        : face('Ready', Duration.zero, 0, 'Rest is over');
  }
  final total = sessionElapsed(
    startedAt: s.startedAt,
    endedAt: s.endedAt,
    pausedAt: s.pausedAt,
    pausedMs: s.pausedMs,
    now: now,
  );
  if (next == null) {
    return d.exercises.isEmpty
        ? face('Ready', Duration.zero, 0, 'No exercises yet')
        : face('Done', total, 1, 'Every set is done, ${speakDuration(total)}');
  }
  if (guided) return face('Ready', Duration.zero, 0, 'Ready for ${setOfText(next.$1, next.$2)}');
  // With the guide off the clock runs from the last thing that happened.
  var from = s.startedAt;
  for (final t in [
    lastDoneSet(d)?.$2.completedAt,
    if (s.restStartedAt != null) s.restStartedAt!.add(Duration(seconds: s.restTargetSec ?? 0)),
  ].nonNulls) {
    if (t.isAfter(from)) from = t;
  }
  final t = at.difference(from), label = setOfText(next.$1, next.$2);
  return face(label, t, open(t), '$label, ${speakDuration(t.isNegative ? Duration.zero : t)}');
}
