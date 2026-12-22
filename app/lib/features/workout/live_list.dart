import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/chalk.dart';
import '../../core/icons.dart';
import '../../core/motion.dart';
import '../../core/palette.dart';
import '../../core/theme.dart';
import '../../core/tokens.dart';
import '../../data/database.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../data/workout_repository.dart';
import '../../domain/set_hints.dart';
import 'guide_controller.dart';
import 'live_set.dart';
import 'live_stage.dart' show setLine;

/// What the ledger can ask the workout to do.
class LiveActions {
  const LiveActions({
    required this.howTo,
    required this.swap,
    required this.addSet,
    required this.skip,
    required this.goTo,
    required this.addExercise,
    required this.finish,
  });
  final void Function(SessionExerciseView) howTo, swap, addSet, skip, goTo;
  final VoidCallback addExercise, finish;
}

/// The sets of the exercise being done, then the other exercises, one line
/// each. Only one exercise is open at a time.
class LiveLedger extends ConsumerStatefulWidget {
  const LiveLedger({
    super.key,
    required this.detail,
    required this.current,
    required this.focus,
    required this.actions,
  });
  final SessionDetail detail;
  final SessionExerciseView? current;

  /// The set on the dials.
  final SetEntry? focus;
  final LiveActions actions;

  @override
  ConsumerState<LiveLedger> createState() => _LiveLedgerState();
}

class _LiveLedgerState extends ConsumerState<LiveLedger> {
  /// The warm-up moves are shown one by one.
  bool _warmOpen = false;

  @override
  Widget build(BuildContext context) {
    final cur = widget.current, a = widget.actions, d = widget.detail;
    final warm = [
      for (final e in d.exercises)
        if (e.sets.isNotEmpty && isWarmupMove(e)) e,
    ];
    final curWarm = cur != null && warm.any((e) => e.item.id == cur.item.id);
    final others = [
      for (final e in d.exercises)
        if (e.item.id != cur?.item.id && !warm.contains(e)) e,
    ];
    final done = warm.where((e) => e.item.skipped || e.completedSets == e.sets.length).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (cur != null) ...[
          _Sets(view: cur, focus: widget.focus),
          Padding(
            padding: const EdgeInsets.only(top: 2, bottom: 14),
            child: Wrap(
              spacing: 18,
              children: [
                if (cur.exercise.catalogId != null) SoftLink('How to', onTap: () => a.howTo(cur)),
                SoftLink('Swap', onTap: () => a.swap(cur)),
                if (!curWarm) SoftLink('Add a set', onTap: () => a.addSet(cur)),
                if (cur.completedSets < cur.sets.length && !cur.item.skipped)
                  SoftLink('Skip', onTap: () => a.skip(cur)),
              ],
            ),
          ),
        ],
        // The warm-up is one line, not a list of small moves.
        if (warm.length > (curWarm ? 1 : 0)) ...[
          _OtherRow(
            title: 'Warm-up',
            value: done == warm.length ? null : '$done of ${warm.length}',
            done: done == warm.length,
            onTap: () => setState(() => _warmOpen = !_warmOpen),
            open: _warmOpen,
          ),
          if (_warmOpen)
            for (final e in warm)
              if (e.item.id != cur?.item.id) _exercise(e, inset: 18),
        ],
        for (final e in others) _exercise(e),
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Wrap(
            spacing: 18,
            children: [
              SoftLink('Add an exercise', onTap: a.addExercise),
              SoftLink('Finish early', onTap: a.finish),
            ],
          ),
        ),
      ],
    );
  }

  Widget _exercise(SessionExerciseView e, {double inset = 0}) {
    final n = e.sets.length, did = e.completedSets, all = n > 0 && did == n;
    final reps = targetRangeFromNote(e.item.note);
    final sec = e.sets.isNotEmpty && e.sets.every(isTimedSet) ? e.sets.first.targetSec : null;
    final String? value;
    if (all) {
      value = null;
    } else if (e.item.skipped) {
      value = did > 0 ? '$did of $n' : 'Skipped';
    } else if (did > 0) {
      value = '$did of $n';
    } else {
      final work = e.sets.where((s) => s.setType != SetType.warmup).length;
      final count = work == 0 ? n : work;
      value = switch ((sec, reps)) {
        (final s?, _) => '$count × $s s',
        (_, (final a, final b)) => '$count × ${a == b ? a : '$a–$b'}',
        _ => '$count set${count == 1 ? '' : 's'}',
      };
    }
    return _OtherRow(
      title: e.exercise.name,
      value: value,
      done: all,
      soft: e.item.skipped,
      inset: inset,
      onTap: () => widget.actions.goTo(e),
    );
  }
}

/// The sets of one exercise: what is done, what is on the dials, and what
/// comes after it.
class _Sets extends ConsumerStatefulWidget {
  const _Sets({required this.view, required this.focus});
  final SessionExerciseView view;
  final SetEntry? focus;

  @override
  ConsumerState<_Sets> createState() => _SetsState();
}

class _SetsState extends ConsumerState<_Sets> {
  final _now = GlobalKey();

  @override
  void didUpdateWidget(_Sets old) {
    super.didUpdateWidget(old);
    if (old.focus?.id == widget.focus?.id) return;
    // The set on the dials stays in view on a small phone.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final row = _now.currentContext;
      if (row == null || !row.mounted) return;
      Scrollable.ensureVisible(
        row,
        alignment: 0.7,
        duration: motionOf(row, Motion.standard),
        curve: Motion.change,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final view = widget.view, focus = widget.focus;
    final draft = ref.watch(liveDraftProvider);
    final memory = ref.watch(liftMemoryProvider(view.item.exerciseId)).value;
    final shown = shownSets(view, memory: memory, draft: draft, settings: ref.watch(currentSettingsProvider));
    final wide = !isWarmupMove(view) && view.sets.any((s) => s.setType == SetType.warmup);
    var n = -1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, s) in view.sets.indexed)
          () {
            if (s.setType != SetType.warmup) n++;
            final now = s.id == focus?.id, timed = isTimedSet(s);
            final values = (
              load: isWarmupMove(view) ? null : shown[i].load,
              unit: shown[i].unit,
              reps: shown[i].reps,
              sec: !timed
                  ? null
                  : (draft.setId == s.id ? draft.sec : null) ??
                        (s.completed ? s.durationSec : null) ??
                        s.targetSec ??
                        s.durationSec ??
                        40,
            );
            final last = memory == null || memory.last.isEmpty || s.setType == SetType.warmup || timed
                ? null
                : memory.last[n < memory.last.length ? n : memory.last.length - 1];
            return _SetRow(
              key: now ? _now : null,
              name: isWarmupMove(view) && view.sets.length == 1 ? null : setName(view, s),
              wide: wide,
              text: setLine(values),
              now: now,
              done: s.completed,
              note: s.completed
                  ? now
                        ? 'Changing'
                        : needsReps(view, s)
                        ? 'Add reps'
                        : null
                  : now && last != null
                  ? 'Last ${setLine((load: last.load, unit: last.loadUnit, reps: last.reps, sec: null))}'
                  : null,
              onTap: s.completed ? () => ref.read(liveDraftProvider.notifier).edit(s.id) : null,
            );
          }(),
      ],
    );
  }
}

class _SetRow extends StatelessWidget {
  const _SetRow({
    super.key,
    required this.name,
    required this.wide,
    required this.text,
    required this.now,
    required this.done,
    required this.note,
    required this.onTap,
  });

  /// "Set 2". Null for a warm-up move, which has one set.
  final String? name;

  /// Room for "Warm-up" in the first column.
  final bool wide;
  final String text;
  final bool now, done;
  final String? note;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.pal, t = Theme.of(context).textTheme;
    final scale = MediaQuery.textScalerOf(context).scale(10) / 10, large = scale > 1.4;
    final strong = now ? FontWeight.w600 : FontWeight.w400;
    final row = Container(
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: p.line)),
      ),
      child: Row(
        children: [
          if (name != null) ...[
            SizedBox(
              width: (wide ? 66.0 : 52.0) * scale,
              child: Text(
                name!,
                style: t.bodyMedium!.weight(strong).copyWith(color: now ? p.ink : p.inkSoft),
                maxLines: 1,
                softWrap: false,
              ),
            ),
            const SizedBox(width: 14),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  text,
                  style: t.bodyLarge!
                      .weight(strong)
                      .sized(18, height: 1.45)
                      .tabular
                      .copyWith(color: done || now ? p.ink : p.inkSoft),
                ),
                if (large && note != null) Text(note!, style: t.bodySmall?.tabular),
              ],
            ),
          ),
          if (note != null && !large) ...[
            const SizedBox(width: 14),
            Text(note!, style: t.bodyMedium?.tabular.copyWith(color: p.inkSoft)),
          ] else if (done && note == null) ...[
            const SizedBox(width: 14),
            AppIcon(AppGlyph.check, size: 20, color: p.ink),
          ],
        ],
      ),
    );
    final label = [
      ?name,
      text,
      ?note,
      if (done) 'done. Change' else if (now) 'now',
    ].join(', ');
    if (onTap == null) return Semantics(label: label, excludeSemantics: true, child: row);
    return Pressable(onTap: onTap, label: label, scale: 1, dim: 0.55, child: row);
  }
}

class _OtherRow extends StatelessWidget {
  const _OtherRow({
    required this.title,
    required this.value,
    required this.done,
    required this.onTap,
    this.soft = false,
    this.inset = 0,
    this.open,
  });
  final String title;
  final String? value;
  final bool done, soft;
  final double inset;
  final VoidCallback onTap;

  /// Set for a line that opens and closes.
  final bool? open;

  @override
  Widget build(BuildContext context) {
    final p = context.pal, t = Theme.of(context).textTheme;
    return Semantics(
      expanded: open,
      child: Pressable(
        onTap: onTap,
        label: [title, value ?? (done ? 'done' : '')].where((s) => s.isNotEmpty).join(', '),
        scale: 1,
        dim: 0.55,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: EdgeInsets.fromLTRB(inset, 6, 0, 6),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: p.line)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(title, style: t.bodyLarge?.copyWith(color: done || soft ? p.inkSoft : p.ink)),
              ),
              const SizedBox(width: 14),
              if (done)
                AppIcon(AppGlyph.check, size: 20, color: p.inkSoft)
              else if (value != null)
                Text(value!, style: t.bodyMedium?.tabular.copyWith(color: p.inkSoft)),
            ],
          ),
        ),
      ),
    );
  }
}

/// A quiet word to tap, 14 px, 44 px high.
class SoftLink extends StatelessWidget {
  const SoftLink(this.text, {super.key, required this.onTap});
  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    label: text,
    scale: 1,
    dim: 0.55,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: minTarget),
      child: Center(
        widthFactor: 1,
        child: Text(text, style: Theme.of(context).textTheme.bodySmall!.weight(FontWeight.w600)),
      ),
    ),
  );
}
