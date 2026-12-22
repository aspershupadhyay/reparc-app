import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/clock.dart';
import '../../core/format.dart';
import '../../core/palette.dart';
import '../../core/theme.dart';
import '../../core/tokens.dart';
import '../../core/widgets.dart';
import '../../data/database.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../data/workout_repository.dart';
import '../../domain/plates.dart';
import '../../domain/session_time.dart';
import '../../domain/set_hints.dart';
import 'guide_controller.dart';
import 'live_set.dart';
import 'loaded_bar.dart';
import 'plate_sheet.dart';
import 'ring_clock.dart';
import 'session_clock.dart';

/// "Set 2 of 3", "Warm-up", or "Ramp-up".
String describeSetShort(SessionExerciseView e, SetEntry s) {
  if (s.setType == SetType.warmup) return isWarmupMove(e) ? 'Warm-up' : 'Ramp-up';
  final working = e.sets.where((x) => x.setType != SetType.warmup).toList();
  return 'Set ${working.indexWhere((x) => x.id == s.id) + 1} of ${working.length}';
}

/// What a set aims for: "60 kg × 8", "8 reps", "Hold 0:30". Weight and
/// reps come from the set, else from [hintFor]: the set before, the last
/// workout, or the plan.
String? aimFor(SessionExerciseView view, SetEntry set, [LiftMemory? memory]) {
  if (isTimedSet(set)) {
    final sec = set.targetSec ?? set.durationSec;
    if (sec == null) return null;
    // "Hold" suits a plank, not 5 minutes on the bike.
    return set.setType == SetType.warmup
        ? fmtClock(Duration(seconds: sec))
        : 'Hold ${fmtClock(Duration(seconds: sec))}';
  }
  final hint = hintFor(view, set, memory);
  final load = set.load ?? hint.load;
  final unit = set.load != null ? set.loadUnit : hint.unit;
  final reps = set.reps ?? hint.reps;
  if (load == null && reps == null) return null;
  if (load == null) {
    // "50%" of nothing means nothing to a new lifter: say what the weight
    // is a share of (launch review, 2026-10-10).
    return rampUp(view, set) != null ? '$reps reps · about half your set weight' : '$reps reps';
  }
  return [fmtWithUnit(load, unit, maxDecimals: 2), ?reps?.toString()].join(' × ');
}

/// The top row of the live workout: leave, the workout name, the workout
/// time, and pause.
class LiveTopBar extends ConsumerWidget {
  const LiveTopBar({super.key, required this.session, this.showTime = true});
  final WorkoutSession session;
  final bool showTime;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const p = Palette.dark;
    final t = Theme.of(context).textTheme;
    final s = session;
    final repo = ref.read(workoutRepoProvider);
    return Row(
      children: [
        const LeaveButton(),
        Expanded(
          child: Semantics(
            button: true,
            label: 'Workout name ${s.name}. Rename',
            excludeSemantics: true,
            child: InkWell(
              borderRadius: Radii.small,
              onTap: () async {
                final name = await promptText(context, title: 'Rename workout', label: 'Name', initial: s.name);
                if (name != null && context.mounted) {
                  await guardedWrite(context, () => repo.renameSession(s.id, name));
                }
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: Space.xs),
                // Large text shrinks to the height of the row.
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width - 140),
                        child: Text(
                          s.name,
                          style: t.titleSmall?.copyWith(color: p.onPanel),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (showTime)
                        SessionClock(
                          sessionId: s.id,
                          style: t.bodySmall!.tabular.copyWith(color: p.onPanelSoft),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        PauseButton(session: s),
      ],
    );
  }
}

/// Leaves the screen. The workout keeps running.
class LeaveButton extends StatelessWidget {
  const LeaveButton({super.key});

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'Leave screen. The workout keeps running.',
    onPressed: () => context.canPop() ? context.pop() : context.go('/workout'),
    icon: Icon(LucideIcons.chevronDown, color: Palette.dark.onPanel),
  );
}

class PauseButton extends ConsumerWidget {
  const PauseButton({super.key, required this.session});
  final WorkoutSession session;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const p = Palette.dark;
    final paused = session.status == SessionStatus.paused;
    return IconButton(
      tooltip: paused ? 'Continue workout' : 'Pause workout',
      style: IconButton.styleFrom(backgroundColor: p.panelRaised, foregroundColor: p.onPanel),
      onPressed: () => guardedWrite(context, () => ref.read(guideProvider.notifier).setPaused(session.id, !paused)),
      icon: Icon(paused ? LucideIcons.play : LucideIcons.pause, size: IconSizes.s),
    );
  }
}

/// The top of the live workout (handbook 4.13 and 4.15): the ring clock in
/// the middle of the loaded bar, the exercise, and one line about the
/// weight. As the sets scroll up it folds to one slim row with a small ring,
/// so the clock never leaves the screen and never covers the sets.
class LiveStageDelegate extends SliverPersistentHeaderDelegate {
  LiveStageDelegate({required this.detail, required this.top, required this.textScale, required this.size});

  final SessionDetail detail;

  /// Status bar height.
  final double top;
  final double textScale;
  final Size size;

  static const _bar = 56.0;
  static const _compact = 68.0;

  /// The clock takes under half of the width, and less on a short phone, so
  /// the sets stay in view.
  double get ring => (size.width * 0.42).clamp(132.0, 200.0).clamp(0.0, size.height * 0.22);

  double get _scale => textScale.clamp(1.0, 2.0);

  @override
  double get maxExtent => top + _bar + ring + Space.m + (30 + 26) * _scale + Space.l;

  @override
  double get minExtent => top + _compact;

  @override
  bool shouldRebuild(LiveStageDelegate old) => true;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    final range = (maxExtent - minExtent).clamp(1.0, double.infinity);
    final f = (shrinkOffset / range).clamp(0.0, 1.0);
    return _LiveStage(detail: detail, fold: f, top: top, ring: ring, maxHeight: maxExtent);
  }
}

/// What the clock shows now.
typedef _Now = ({RingPhase phase, String label, String time, String semantic, double? progress});

class _LiveStage extends ConsumerWidget {
  const _LiveStage({
    required this.detail,
    required this.fold,
    required this.top,
    required this.ring,
    required this.maxHeight,
  });

  final SessionDetail detail;

  /// 0 open, 1 folded.
  final double fold;
  final double top;
  final double ring;
  final double maxHeight;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const p = Palette.dark;
    final g = ref.watch(guideProvider);
    final focus = focusSet(detail, g, ref.watch(liveDraftProvider));
    final live = focus == null ? null : watchLiveSet(ref, focus);
    return ColoredBox(
      color: p.panel,
      child: Stack(
        children: [
          if (fold < 0.6)
            Opacity(
              opacity: (1 - fold / 0.6).clamp(0.0, 1.0),
              child: ClipRect(
                child: OverflowBox(
                  alignment: Alignment.topCenter,
                  maxHeight: maxHeight,
                  minHeight: maxHeight,
                  // Large text can make the open view taller than planned;
                  // it is clipped while it folds, never an error.
                  child: SingleChildScrollView(
                    physics: const NeverScrollableScrollPhysics(),
                    child: _open(context, ref, g, live),
                  ),
                ),
              ),
            ),
          if (fold > 0.4)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: LiveStageDelegate._compact,
              child: Opacity(
                opacity: ((fold - 0.4) / 0.6).clamp(0.0, 1.0),
                child: _folded(context, ref, g, live),
              ),
            ),
        ],
      ),
    );
  }

  _Now _compute(GuideState g, DateTime now) {
    final s = detail.session;
    final paused = s.status == SessionStatus.paused;
    final next = nextSet(detail);
    if (g.phase == GuidePhase.set) {
      final view = detail.exercises.where((e) => e.sets.any((x) => x.id == g.setId)).firstOrNull;
      final set = view?.sets.firstWhere((x) => x.id == g.setId);
      final el = g.elapsedAt(now);
      final target = g.targetSec;
      final left = (target - el).clamp(0, target);
      final warm = view != null && isWarmupMove(view);
      return (
        phase: paused ? RingPhase.paused : (warm ? RingPhase.warmup : RingPhase.set),
        label: paused ? 'Paused' : (view == null || set == null ? 'Set' : describeSetShort(view, set)),
        time: fmtClock(Duration(seconds: target > 0 ? left : el)),
        semantic: target > 0
            ? 'Set time left ${speakDuration(Duration(seconds: left))}'
            : 'Set time ${speakDuration(Duration(seconds: el))}',
        progress: target > 0 ? el / target : null,
      );
    }
    if (s.restStartedAt != null) {
      final r = restRemaining(restStartedAt: s.restStartedAt, restTargetSec: s.restTargetSec, now: s.pausedAt ?? now)!;
      final over = r.isNegative || r == Duration.zero;
      final total = s.restTargetSec ?? 0;
      return (
        phase: paused ? RingPhase.paused : RingPhase.rest,
        label: paused ? 'Paused' : (over ? 'Rest over' : 'Rest'),
        time: fmtClock(r.abs()),
        semantic: '${over ? 'Rest over by' : 'Rest left'} ${speakDuration(r.abs())}',
        progress: total > 0 ? 1 - r.inSeconds / total : null,
      );
    }
    final elapsed = sessionElapsed(
      startedAt: s.startedAt,
      endedAt: s.endedAt,
      pausedAt: s.pausedAt,
      pausedMs: s.pausedMs,
      now: now,
    );
    return (
      phase: paused ? RingPhase.paused : RingPhase.ready,
      // The clock here is the workout's time, so the label names it.
      // "Ready" over a running clock read as a countdown that had not
      // started (launch review, 2026-10-10).
      label: paused ? 'Paused' : (next == null && detail.exercises.isNotEmpty ? 'Done' : 'Workout'),
      time: fmtClock(elapsed),
      semantic: 'Elapsed ${speakDuration(elapsed)}',
      progress: null,
    );
  }

  String _title(LiveSet? live) => detail.exercises.isEmpty
      ? 'Add an exercise to start'
      : live == null
      ? 'Every set is done'
      : live.view.exercise.name;

  /// One line under the exercise: in a rest what to change on the bar, else
  /// the plates that are on it, else what the set aims for.
  String? _line(GuideState g, LiveSet? live) {
    if (live == null) {
      final n = detail.completedSets;
      return detail.exercises.isEmpty ? null : '$n set${n == 1 ? '' : 's'} in ${detail.workExercises} exercises';
    }
    final resting = g.phase != GuidePhase.set && detail.session.restStartedAt != null;
    final bar = live.bar;
    if (bar != null) {
      final done = resting ? lastDoneSet(detail) : null;
      if (done != null &&
          done.$2.id != live.set.id &&
          done.$1.item.id == live.view.item.id &&
          done.$2.load != null &&
          done.$2.loadUnit == live.unit) {
        return changeText(loadBar(done.$2.load!, bar: bar.bar, plates: live.plates), bar);
      }
      return barText(bar, live.unit);
    }
    if (live.kind.hasPlates) return 'Set the weight to see the plates';
    final aim = live.showsLoad || live.showsReps ? null : aimFor(live.view, live.set, live.memory);
    if (aim != null) return resting ? 'Next · $aim' : aim;
    return equipmentLine(live.equipment);
  }

  Widget _open(BuildContext context, WidgetRef ref, GuideState g, LiveSet? live) {
    const p = Palette.dark;
    final t = Theme.of(context).textTheme;
    final clock = ref.watch(clockProvider);
    final line = _line(g, live);
    final plates = live != null && live.kind.hasPlates;
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.0);
    Future<void> openPlates() => editPlates(context, ref, live!, detail);
    return Padding(
      padding: EdgeInsets.only(top: top, bottom: Space.l),
      child: Column(
        children: [
          SizedBox(
            height: LiveStageDelegate._bar,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.s),
              // Between sets the ring itself shows the workout time.
              child: LiveTopBar(
                session: detail.session,
                showTime: g.phase == GuidePhase.set || detail.session.restStartedAt != null,
              ),
            ),
          ),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: plates ? openPlates : null,
            child: SizedBox(
              height: ring,
              width: double.infinity,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  if (live != null && live.kind != LoadKind.none)
                    LoadedBar(
                      kind: live.kind,
                      unit: live.unit,
                      load: live.bar ?? emptyBar(ref, live),
                      weight: live.load,
                      effort: live.effort,
                      gap: ring + Space.xs,
                      height: ring * 0.84,
                    ),
                  Ticker1s(
                    builder: (context) {
                      final now = _compute(g, clock().toUtc());
                      return RingClock(
                        phase: now.phase,
                        done: detail.completedSets,
                        total: detail.totalSets,
                        current: g.phase == GuidePhase.set || detail.session.restStartedAt != null
                            ? detail.completedSets
                            : null,
                        progress: now.progress,
                        time: now.time,
                        label: now.label,
                        semantic: now.semantic,
                        size: ring,
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: Space.m),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.l),
            child: Semantics(
              liveRegion: true,
              container: true,
              child: Text(
                _title(live),
                style: t.titleLarge?.copyWith(color: p.onPanel),
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
          SizedBox(
            height: 26 * scale,
            child: line == null
                ? null
                : Semantics(
                    button: plates,
                    label: plates ? '$line. Change plates' : line,
                    excludeSemantics: true,
                    onTap: plates ? openPlates : null,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: plates ? openPlates : null,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: Space.l),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                line,
                                style: t.bodyMedium?.tabular.copyWith(color: p.onPanelSoft),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (plates) Icon(LucideIcons.chevronRight, size: 16, color: p.onPanelSoft),
                          ],
                        ),
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _folded(BuildContext context, WidgetRef ref, GuideState g, LiveSet? live) {
    const p = Palette.dark;
    final t = Theme.of(context).textTheme;
    final clock = ref.watch(clockProvider);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.s),
      child: Ticker1s(
        builder: (context) {
          final now = _compute(g, clock().toUtc());
          return Row(
            children: [
              const LeaveButton(),
              ExcludeSemantics(
                child: RingClock(
                  phase: now.phase,
                  done: detail.completedSets,
                  total: detail.totalSets,
                  current: detail.completedSets,
                  progress: now.progress,
                  time: '',
                  label: '',
                  semantic: '',
                  size: 48,
                  showText: false,
                ),
              ),
              const SizedBox(width: Space.m),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(now.time, style: t.titleLarge!.tabular.copyWith(color: p.onPanel, height: 1.1)),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 240),
                        child: Text(
                          '${now.label} · ${_title(live)}',
                          style: t.bodySmall?.copyWith(color: p.onPanelSoft),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              PauseButton(session: detail.session),
            ],
          );
        },
      ),
    );
  }
}

/// The bar with nothing on it, while the weight is not known.
BarLoad? emptyBar(WidgetRef ref, LiveSet live) {
  if (!live.kind.hasPlates) return null;
  final bar = ref.watch(currentSettingsProvider).barFor(live.kind, live.unit);
  return BarLoad(bar: bar, perSide: const [], total: bar, missing: 0);
}

/// Kit as one short line, or null when there is nothing to say.
String? equipmentLine(String? equipment) {
  if (equipment == null || equipment.isEmpty || equipment == 'other') return null;
  return '${equipment[0].toUpperCase()}${equipment.substring(1)}';
}
