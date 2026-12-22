import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/chalk.dart';
import '../../core/dial.dart';
import '../../core/format.dart';
import '../../core/motion.dart';
import '../../core/palette.dart';
import '../../core/tokens.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../data/workout_repository.dart';
import 'guide_controller.dart';
import 'live_set.dart';

/// Shows and changes the set being done, at the bottom of the live workout
/// where the thumb is (handbook 4.15): the weight dial, the reps dial, and
/// one main button. What the dials show is what the button saves.
class SetDock extends ConsumerWidget {
  const SetDock({
    super.key,
    required this.detail,
    required this.live,
    required this.resting,
    required this.onFinish,
    required this.onAddExercise,
    this.mainKey,
  });

  final SessionDetail detail;

  /// The set on the dials. Null when every set is done.
  final LiveSet? live;
  final bool resting;

  /// Saves the workout. The last set does it by itself.
  final Future<void> Function() onFinish;
  final VoidCallback onAddExercise;

  /// Finds the main button, so a new colour can flood out from it.
  final Key? mainKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.pal, live = this.live;
    ref.listen(sessionProvider(detail.session.id), (_, _) => ref.read(liveDraftProvider.notifier).recordChanged());
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: p.line)),
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 8, 20, math.max(24, MediaQuery.paddingOf(context).bottom + 8)),
        child: _Resize(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (live != null && (live.showsLoad || live.showsReps || live.sec != null))
                Padding(
                  padding: const EdgeInsets.only(top: 2, bottom: 14),
                  child: _Dials(key: ValueKey(live.set.id), live: live),
                )
              else
                const SizedBox(height: 6),
              _Buttons(
                detail: detail,
                live: live,
                resting: resting,
                onFinish: onFinish,
                onAddExercise: onAddExercise,
                mainKey: mainKey,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Dials extends ConsumerWidget {
  const _Dials({super.key, required this.live});
  final LiveSet live;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = live, settings = ref.watch(currentSettingsProvider);
    final draft = ref.read(liveDraftProvider.notifier);
    final bar = s.kind.hasPlates ? settings.barFor(s.kind, s.unit) : 0.0;
    Future<void> save({double? load, int? reps, int? sec}) =>
        guardedWrite(context, () => saveDials(ref, s, load: load, reps: reps, sec: sec));

    if (s.sec case final sec?) {
      return StepDial(
        label: 'Seconds',
        value: sec.toDouble(),
        stops: timeStops,
        start: 40,
        round: 1,
        format: (v) => v.toStringAsFixed(0),
        speak: (v) => speakDuration(Duration(seconds: v.round())),
        onChanged: (v) => draft.turn(s.set.id, sec: v.round()),
        onSettled: (v) => save(sec: v.round()),
      );
    }
    final each = s.equipment?.trim().toLowerCase().startsWith('dumbbells') ?? false;
    return Row(
      children: [
        if (s.showsLoad)
          Expanded(
            flex: 3,
            child: StepDial(
              label: '${each ? 'Each' : 'Weight'}, ${s.unit}',
              value: s.load,
              stops: loadStops(s.kind, s.unit, s.plates, bar),
              start: s.kind.hasPlates ? bar : (s.unit == Units.lb ? 20 : 10),
              max: 1500,
              format: (v) => fmtNum(v, maxDecimals: 2),
              speak: (v) => speakWithUnit(v, s.unit),
              onChanged: (v) => draft.turn(s.set.id, load: v),
              onSettled: (v) => save(load: v),
            ),
          ),
        if (s.showsLoad && s.showsReps) const SizedBox(width: Space.m),
        if (s.showsReps)
          Expanded(
            flex: 2,
            child: StepDial(
              label: 'Reps',
              value: s.reps?.toDouble(),
              stops: repStops,
              start: 8,
              max: 300,
              round: 1,
              format: (v) => v.toStringAsFixed(0),
              speak: (v) => '${v.round()} reps',
              onChanged: (v) => draft.turn(s.set.id, reps: v.round()),
              onSettled: (v) => save(reps: v.round()),
              spacing: s.showsLoad ? 54 : 78,
            ),
          ),
      ],
    );
  }
}

/// One main button, and more time while resting.
class _Buttons extends ConsumerStatefulWidget {
  const _Buttons({
    required this.detail,
    required this.live,
    required this.resting,
    required this.onFinish,
    required this.onAddExercise,
    required this.mainKey,
  });
  final SessionDetail detail;
  final LiveSet? live;
  final bool resting;
  final Future<void> Function() onFinish;
  final VoidCallback onAddExercise;
  final Key? mainKey;

  @override
  ConsumerState<_Buttons> createState() => _ButtonsState();
}

class _ButtonsState extends ConsumerState<_Buttons> {
  /// A tap is being saved. A second tap waits for it.
  bool _busy = false;

  Future<void> _run(Future<void> Function() f) async {
    if (_busy) return;
    _busy = true;
    try {
      await guardedWrite(context, f);
    } finally {
      _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final detail = widget.detail, live = widget.live, session = detail.session;
    final guide = ref.read(guideProvider.notifier), guided = ref.watch(currentSettingsProvider).guideOn;
    final g = ref.watch(guideProvider);
    final next = nextSet(detail);

    if (detail.exercises.isEmpty) return _main('Add an exercise', widget.onAddExercise);

    // A finished set is open to correct it.
    if (live != null && live.set.completed) {
      return _main('Save ${setName(live.view, live.set).toLowerCase()}', () {
        _run(() async {
          await saveDials(ref, live, load: live.shown.load, reps: live.shown.reps, sec: live.sec);
          unawaited(HapticFeedback.lightImpact());
          ref.read(liveDraftProvider.notifier).close(live.set.id);
        });
      });
    }
    if (live == null || next == null && g.phase != GuidePhase.set) {
      return _main('Finish workout', () => _run(widget.onFinish));
    }

    Future<void> goOn() async {
      if (session.status == SessionStatus.paused) await guide.setPaused(session.id, false);
    }

    if (widget.resting) {
      return Row(
        children: [
          QuietButton(
            label: '+15 s',
            spoken: 'Rest 15 seconds more',
            height: 56,
            onTap: () => _run(() => guide.addRest(15)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _main(_start(live), () {
              _run(() async {
                await goOn();
                if (!guided) {
                  await ref.read(workoutRepoProvider).stopRest(session.id);
                } else if (!await guide.tapSkipRest()) {
                  return;
                }
                unawaited(HapticFeedback.mediumImpact());
              });
            }),
          ),
        ],
      );
    }
    if (guided && g.phase != GuidePhase.set) {
      return _main(_start(live), () {
        _run(() async {
          await goOn();
          unawaited(HapticFeedback.mediumImpact());
          await guide.startSet();
        });
      });
    }
    return _main('Set done', () {
      _run(() async {
        await goOn();
        final last = openSets(detail).length == 1;
        if (guided) {
          if (!await guide.tapSetDone(shown: live.shown)) return;
        } else {
          await _doneUnguided(live, last: last);
        }
        // Reps that are not known are asked for before the workout ends.
        if (last && (live.reps != null || !live.showsReps)) await widget.onFinish();
      });
    });
  }

  /// "Start set 2", "Start warm-up".
  String _start(LiveSet live) => 'Start ${setName(live.view, live.set).toLowerCase()}';

  Widget _main(String label, VoidCallback onTap) => FilledButton(
    key: widget.mainKey,
    onPressed: onTap,
    child: FittedBox(fit: BoxFit.scaleDown, child: Text(label)),
  );

  /// Without the guide the button saves the set, and starts a rest only
  /// when the user set a rest time.
  Future<void> _doneUnguided(LiveSet live, {required bool last}) async {
    final repo = ref.read(workoutRepoProvider), rest = ref.read(currentSettingsProvider).restAfterSetSec;
    unawaited(HapticFeedback.mediumImpact());
    await repo.updateSet(live.set.id, shownValues(live.shown));
    await repo.setCompleted(live.set.id, true);
    if (rest != null && !last) await repo.startRest(widget.detail.session.id, rest);
  }
}

/// Grows and shrinks the dock smoothly. With reduced motion the size changes
/// at once: an [AnimatedSize] with no duration throws during layout.
class _Resize extends StatelessWidget {
  const _Resize({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => reduceMotion(context)
      ? child
      : AnimatedSize(
          duration: Motion.standard,
          curve: Motion.change,
          alignment: Alignment.bottomCenter,
          child: child,
        );
}
