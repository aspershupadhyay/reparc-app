import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/dial.dart';
import '../../core/format.dart';
import '../../core/motion.dart';
import '../../core/palette.dart';
import '../../core/theme.dart';
import '../../core/tokens.dart';
import '../../core/widgets.dart';
import '../../data/database.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../data/workout_repository.dart';
import '../../domain/set_hints.dart';
import 'guide_controller.dart';
import 'live_set.dart';

/// Shows and changes the set being done, at the bottom of the live workout
/// where the thumb is (handbook 4.15).
///
/// The weight dial, the reps dial, and one lime button. What the dials show
/// is what the button saves.
class SetDock extends ConsumerWidget {
  const SetDock({super.key, required this.detail, required this.onFinish});
  final SessionDetail detail;
  final VoidCallback onFinish;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (detail.exercises.isEmpty) return const SizedBox.shrink();
    const p = Palette.dark;
    ref.listen(sessionProvider(detail.session.id), (_, _) => ref.read(liveDraftProvider.notifier).recordChanged());
    final g = ref.watch(guideProvider);
    final focus = focusSet(detail, g, ref.watch(liveDraftProvider));
    final live = focus == null ? null : watchLiveSet(ref, focus);
    return Material(
      color: p.panel,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(Radii.l)),
      clipBehavior: Clip.antiAlias,
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.only(bottom: Space.m),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Space.l, Space.s, Space.l, 0),
          child: _Resize(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (live != null) ...[
                  _LabelRow(detail: detail, live: live),
                  if (live.showsLoad || live.showsReps) ...[
                    _Dials(key: ValueKey(live.set.id), detail: detail, live: live),
                    const SizedBox(height: Space.m),
                  ],
                ] else
                  const SizedBox(height: Space.xs),
                _Controls(detail: detail, g: g, live: live, onFinish: onFinish),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Which set the dials show, and what was done last time. In a rest, the
/// set just done and the next one stand side by side: the first can still
/// be corrected, the second can be made ready.
class _LabelRow extends ConsumerWidget {
  const _LabelRow({required this.detail, required this.live});
  final SessionDetail detail;
  final LiveSet live;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const p = Palette.dark;
    final t = Theme.of(context).textTheme;
    final rest = detail.session.restStartedAt;
    final done = rest == null ? null : lastDoneSet(detail);
    final next = nextSet(detail);
    final onDone = done != null && done.$2.id == live.set.id;
    final unsaved = onDone && needsReps(live.view, live.set);
    final last = live.memory == null || live.view.sets.every(isTimedSet)
        ? ''
        : lastTimeText(live.memory!.last, (v) => fmtNum(v, maxDecimals: 2));
    final showDone = done != null && !isTimedSet(done.$2) && !isWarmupMove(done.$1);
    final working = live.view.sets.where((x) => x.setType != SetType.warmup).length;

    void pick(SetEntry s) {
      unawaited(HapticFeedback.selectionClick());
      ref.read(liveDraftProvider.notifier).pick(s.id, rest);
    }

    return SizedBox(
      height: minTarget * MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.3),
      child: Row(
        children: [
          if (showDone && next != null) ...[
            _SetTab(
              text: setName(done.$1, done.$2),
              selected: onDone,
              done: !needsReps(done.$1, done.$2),
              missing: needsReps(done.$1, done.$2),
              onTap: () => pick(done.$2),
            ),
            const SizedBox(width: Space.xs),
            _SetTab(
              text: done.$1.item.id == next.$1.item.id ? setName(next.$1, next.$2) : 'Next exercise',
              selected: !onDone,
              onTap: () => pick(next.$2),
            ),
          ] else
            Text(
              live.set.setType == SetType.warmup ? live.shortName : '${live.shortName} of $working',
              style: t.titleSmall?.copyWith(color: p.onPanel),
            ),
          const SizedBox(width: Space.m),
          Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child: unsaved
                  ? TextButton(
                      style: TextButton.styleFrom(foregroundColor: p.energy),
                      onPressed: () => guardedWrite(context, () async {
                        final v = live.shown;
                        await saveDials(ref, live, load: v.load, reps: v.reps);
                        unawaited(HapticFeedback.lightImpact());
                        if (next != null) ref.read(liveDraftProvider.notifier).pick(next.$2.id, rest);
                      }),
                      child: const Text('Save set'),
                    )
                  : last.isEmpty || onDone
                  ? null
                  : Text(
                      'Last time $last',
                      style: t.bodySmall?.tabular.copyWith(color: p.onPanelSoft),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SetTab extends StatelessWidget {
  const _SetTab({
    required this.text,
    required this.selected,
    required this.onTap,
    this.done = false,
    this.missing = false,
  });
  final String text;
  final bool selected;
  final bool done;
  final bool missing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const p = Palette.dark;
    final t = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      selected: selected,
      label: [text, if (done) 'done', if (missing) 'reps not saved'].join(', '),
      excludeSemantics: true,
      child: InkWell(
        borderRadius: Radii.small,
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 34),
          padding: const EdgeInsets.symmetric(horizontal: Space.m),
          decoration: BoxDecoration(color: selected ? p.panelRaised : null, borderRadius: Radii.small),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (done || missing) ...[
                Icon(
                  done ? LucideIcons.check : LucideIcons.circleDashed,
                  size: 16,
                  color: done ? p.energy : p.onPanelSoft,
                ),
                const SizedBox(width: Space.xs),
              ],
              Text(text, style: t.labelMedium?.copyWith(color: selected ? p.onPanel : p.onPanelSoft)),
            ],
          ),
        ),
      ),
    );
  }
}

class _Dials extends ConsumerWidget {
  const _Dials({super.key, required this.detail, required this.live});
  final SessionDetail detail;
  final LiveSet live;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = live;
    final settings = ref.watch(currentSettingsProvider);
    final draft = ref.read(liveDraftProvider.notifier);
    final bar = s.kind.hasPlates ? settings.barFor(s.kind, s.unit) : 0.0;

    void turn({double? load, int? reps}) {
      // Changing the set just done keeps it on the dials for this rest.
      final rest = detail.session.restStartedAt;
      if (rest != null) draft.pick(s.set.id, rest);
      draft.turn(s.set.id, load: load, reps: reps);
    }

    Future<void> save({double? load, int? reps}) =>
        guardedWrite(context, () => saveDials(ref, s, load: load, reps: reps));

    Future<void> type({required bool weight}) async {
      final v = await showNumberSheet(
        context,
        title: weight ? 'Weight' : 'Reps',
        unit: weight ? s.unit : 'reps',
        initial: weight ? s.load : s.reps?.toDouble(),
        decimals: weight,
      );
      if (v == null || !context.mounted) return;
      if (weight) {
        turn(load: v);
        await save(load: v);
      } else {
        turn(reps: v.round());
        await save(reps: v.round());
      }
    }

    return Row(
      children: [
        if (s.showsLoad)
          Expanded(
            flex: 3,
            child: StepDial(
              onPanel: true,
              label: 'Weight, ${s.unit}',
              value: s.load,
              stops: loadStops(s.kind, s.unit, s.plates, bar),
              start: s.kind.hasPlates ? bar : (s.unit == Units.lb ? 20 : 10),
              format: (v) => fmtNum(v, maxDecimals: 2),
              speak: (v) => speakWithUnit(v, s.unit),
              onChanged: (v) => turn(load: v),
              onSettled: (v) => save(load: v),
              onType: () => type(weight: true),
              spacing: 72,
            ),
          ),
        if (s.showsLoad && s.showsReps) const SizedBox(width: Space.m),
        if (s.showsReps)
          Expanded(
            flex: 2,
            child: StepDial(
              onPanel: true,
              label: 'Reps',
              value: s.reps?.toDouble(),
              stops: repStops,
              start: 8,
              format: (v) => v.toStringAsFixed(0),
              speak: (v) => '${v.round()} reps',
              onChanged: (v) => turn(reps: v.round()),
              onSettled: (v) => save(reps: v.round()),
              onType: () => type(weight: false),
              spacing: 48,
            ),
          ),
      ],
    );
  }
}

/// More time, the one main button, and stop: the same three places in a set
/// and a rest, so the thumb learns them.
class _Controls extends ConsumerWidget {
  const _Controls({required this.detail, required this.g, required this.live, required this.onFinish});
  final SessionDetail detail;
  final GuideState g;
  final LiveSet? live;
  final VoidCallback onFinish;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = detail.session;
    final guide = ref.read(guideProvider.notifier);
    final guided = ref.watch(currentSettingsProvider).guideOn;
    final next = nextSet(detail);
    final inSet = g.phase == GuidePhase.set;
    final inRest = !inSet && session.restStartedAt != null;

    if (session.status == SessionStatus.paused) {
      return _Main(
        label: 'Continue workout',
        icon: LucideIcons.play,
        onTap: () => guardedWrite(context, () => guide.setPaused(session.id, false)),
      );
    }
    if (next == null && !inSet) {
      return _Main(label: 'Finish workout', icon: LucideIcons.flag, onTap: onFinish);
    }

    Widget? before, after;
    if (inSet) {
      if (g.targetSec > 0) {
        before = _SideText('+15 s', 'Add 15 seconds to this set', () => guide.addTime(15));
      }
      after = _SideIcon(LucideIcons.square, 'Stop timer', () => guardedWrite(context, guide.stop));
    } else if (inRest) {
      before = _SideText(
        '+15 s',
        'Add 15 seconds to the rest',
        () => guardedWrite(context, () => guide.addRest(15)),
      );
      after = _SideIcon(LucideIcons.square, 'End rest', () => guardedWrite(context, guide.stop));
    } else if (!guided && lastDoneSet(detail) != null) {
      before = _SideText('Rest', 'Start a rest', () {
        final done = lastDoneSet(detail)!;
        final sec = restSecFor(done.$1, done.$2, next?.$1, ref.read(currentSettingsProvider));
        guardedWrite(
          context,
          () => ref.read(workoutRepoProvider).startRest(session.id, sec > 0 ? sec : 60),
        );
      });
    }

    final main = inSet
        ? _Main(
            label: 'Set done',
            icon: LucideIcons.check,
            onTap: () => guardedWrite(context, () => guide.tapSetDone(shown: live?.shown ?? noHint)),
          )
        : !guided
        ? _Main(label: 'Set done', icon: LucideIcons.check, onTap: () => _doneUnguided(context, ref))
        : inRest
        ? _Main(
            label: 'Skip rest',
            icon: LucideIcons.skipForward,
            onTap: () async {
              final done = await guardedWrite(context, guide.tapSkipRest);
              if (done ?? false) unawaited(HapticFeedback.mediumImpact());
            },
          )
        : _Main(
            label: detail.completedSets == 0 ? 'Start workout' : 'Start set',
            icon: LucideIcons.play,
            onTap: () {
              unawaited(HapticFeedback.mediumImpact());
              guardedWrite(context, guide.startSet);
            },
          );
    return Row(
      children: [
        if (before != null) ...[before, const SizedBox(width: Space.s)],
        Expanded(child: main),
        if (after != null) ...[const SizedBox(width: Space.s), after],
      ],
    );
  }

  /// Without the guide the button saves the next set, and starts a rest
  /// only when the user set a rest time.
  Future<void> _doneUnguided(BuildContext context, WidgetRef ref) async {
    final target = nextSet(detail);
    if (target == null) return;
    final repo = ref.read(workoutRepoProvider);
    final shown = live?.set.id == target.$2.id ? live!.shown : noHint;
    final rest = ref.read(currentSettingsProvider).restAfterSetSec;
    unawaited(HapticFeedback.mediumImpact());
    await guardedWrite(context, () async {
      await repo.updateSet(target.$2.id, shownValues(shown));
      await repo.setCompleted(target.$2.id, true);
      if (rest != null) await repo.startRest(detail.session.id, rest);
    });
  }
}

/// The one main training action, in lime (handbook 3.8).
class _Main extends StatelessWidget {
  const _Main({required this.label, required this.icon, required this.onTap});
  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const p = Palette.dark;
    return FilledButton.icon(
      style: FilledButton.styleFrom(
        backgroundColor: p.energy,
        foregroundColor: p.onEnergy,
        minimumSize: const Size.fromHeight(56),
        padding: const EdgeInsets.symmetric(horizontal: Space.m),
        textStyle: Theme.of(context).textTheme.titleMedium,
      ),
      onPressed: onTap,
      icon: Icon(icon, size: IconSizes.s),
      label: FittedBox(fit: BoxFit.scaleDown, child: Text(label)),
    );
  }
}

class _SideText extends StatelessWidget {
  const _SideText(this.text, this.tip, this.onTap);
  final String text;
  final String tip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const p = Palette.dark;
    return Tooltip(
      message: tip,
      excludeFromSemantics: true,
      child: TextButton(
        style: TextButton.styleFrom(
          backgroundColor: p.panelRaised,
          foregroundColor: p.onPanel,
          minimumSize: const Size(68, 56),
          padding: const EdgeInsets.symmetric(horizontal: Space.m),
          textStyle: Theme.of(context).textTheme.labelMedium?.tabular,
        ),
        onPressed: onTap,
        child: Text(text, semanticsLabel: tip),
      ),
    );
  }
}

class _SideIcon extends StatelessWidget {
  const _SideIcon(this.icon, this.tip, this.onTap);
  final IconData icon;
  final String tip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const p = Palette.dark;
    return IconButton(
      tooltip: tip,
      style: IconButton.styleFrom(
        backgroundColor: p.panelRaised,
        foregroundColor: p.onPanel,
        minimumSize: const Size.square(56),
      ),
      onPressed: onTap,
      icon: Icon(icon, size: IconSizes.s),
    );
  }
}

/// Types one exact number. Null when the user closes it.
Future<double?> showNumberSheet(
  BuildContext context, {
  required String title,
  required String unit,
  double? initial,
  bool decimals = false,
}) => showAppSheet<double>(
  context,
  (_) => _NumberSheet(title: title, unit: unit, initial: initial, decimals: decimals),
);

class _NumberSheet extends StatefulWidget {
  const _NumberSheet({required this.title, required this.unit, required this.initial, required this.decimals});
  final String title;
  final String unit;
  final double? initial;
  final bool decimals;

  @override
  State<_NumberSheet> createState() => _NumberSheetState();
}

class _NumberSheetState extends State<_NumberSheet> {
  late final _c = TextEditingController(
    text: widget.initial == null ? '' : fmtNum(widget.initial, maxDecimals: 2).replaceAll(',', ''),
  );
  String? _error;

  @override
  void initState() {
    super.initState();
    _c.selection = TextSelection(baseOffset: 0, extentOffset: _c.text.length);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _submit() {
    final v = widget.decimals ? parseDecimal(_c.text) : parseWhole(_c.text)?.toDouble();
    if (v == null || v.isNaN || v < 0 || v > 2000) {
      setState(() => _error = 'Enter a number.');
      return;
    }
    Navigator.pop(context, v);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.l, 0, Space.l, Space.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.title, style: t.titleLarge),
          const SizedBox(height: Space.l),
          TextField(
            controller: _c,
            autofocus: true,
            keyboardType: TextInputType.numberWithOptions(decimal: widget.decimals),
            textInputAction: TextInputAction.done,
            style: t.titleLarge?.tabular,
            decoration: InputDecoration(suffixText: widget.unit, errorText: _error),
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: Space.l),
          FilledButton(onPressed: _submit, child: const Text('Save')),
        ],
      ),
    );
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
