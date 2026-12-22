import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/icons.dart';
import '../../core/chalk.dart';
import '../../core/format.dart';
import '../../core/palette.dart';
import '../../core/tokens.dart';
import '../../core/widgets.dart';
import '../../data/database.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../data/settings_repository.dart';
import '../../data/workout_repository.dart';
import 'exercise_form.dart';
import 'exercise_picker.dart';
import 'guide_controller.dart' show isTimedSet;
import 'live_set.dart' show setName;
import 'live_stage.dart' show setLine;

/// The exercises and sets of a saved workout, to correct them (handbook 4.2,
/// step 8). Each set is one line. Tap it to change it.
class SessionExerciseList extends ConsumerWidget {
  const SessionExerciseList({super.key, required this.detail});
  final SessionDetail detail;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (i, v) in detail.exercises.indexed)
        Padding(
          padding: EdgeInsets.only(top: i == 0 ? 0 : 34),
          child: _Exercise(
            key: ValueKey(v.item.id),
            view: v,
            index: i,
            count: detail.exercises.length,
            sessionId: detail.session.id,
          ),
        ),
      if (detail.exercises.isEmpty) Text('No exercises in this workout.', style: Theme.of(context).textTheme.bodySmall),
      const SizedBox(height: 34),
      QuietButton(
        label: 'Add an exercise',
        glyph: AppGlyph.plus,
        expand: true,
        onTap: () async {
          final id = await pickExercise(context);
          if (id == null || !context.mounted) return;
          await guardedWrite(context, () => ref.read(workoutRepoProvider).addExerciseWithSets(detail.session.id, id));
        },
      ),
    ],
  );
}

enum _Do { up, down, swap, replace, skip, edit, remove }

class _Exercise extends ConsumerWidget {
  const _Exercise({
    super.key,
    required this.view,
    required this.index,
    required this.count,
    required this.sessionId,
  });

  final SessionExerciseView view;
  final int index, count;
  final String sessionId;

  Future<void> _act(BuildContext context, WidgetRef ref, _Do a) async {
    final repo = ref.read(workoutRepoProvider);
    switch (a) {
      case _Do.up:
        await guardedWrite(context, () => repo.moveSessionExercise(sessionId, index, index - 1));
      case _Do.down:
        await guardedWrite(context, () => repo.moveSessionExercise(sessionId, index, index + 1));
      case _Do.swap || _Do.replace:
        final id = a == _Do.swap
            ? await swapExercise(context, ref, view.exercise.catalogId)
            : await pickExercise(context, title: 'Replace exercise');
        if (id == null || !context.mounted) return;
        final old = view.item.exerciseId;
        await guardedWrite(context, () => repo.replaceSessionExercise(view.item.id, id));
        if (!context.mounted) return;
        showMessage(
          context,
          'Exercise replaced. Sets kept.',
          actionLabel: 'Undo',
          onAction: () => repo.replaceSessionExercise(view.item.id, old),
        );
      case _Do.skip:
        await guardedWrite(context, () => repo.setSkipped(view.item.id, !view.item.skipped));
      case _Do.edit:
        await showExerciseForm(context, existing: view.exercise);
      case _Do.remove:
        final removed = await guardedWrite(context, () => repo.removeSessionExercise(view.item.id));
        if (removed == null || !context.mounted) return;
        showMessage(
          context,
          '${view.exercise.name} removed.',
          actionLabel: 'Undo',
          onAction: () => repo.restoreSessionExercise(removed),
        );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme, p = context.pal;
    final skipped = view.item.skipped, settings = ref.watch(currentSettingsProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(header: true, child: Text(exerciseTitle(view.exercise), style: t.titleLarge)),
                  if (skipped) Text('Skipped', style: t.bodySmall),
                ],
              ),
            ),
            PopupMenuButton<_Do>(
              tooltip: 'Options for ${view.exercise.name}',
              onSelected: (a) => _act(context, ref, a),
              itemBuilder: (_) => [
                if (index > 0) const PopupMenuItem(value: _Do.up, child: Text('Move up')),
                if (index < count - 1) const PopupMenuItem(value: _Do.down, child: Text('Move down')),
                if (view.exercise.catalogId != null)
                  const PopupMenuItem(value: _Do.swap, child: Text('Swap for a similar move')),
                const PopupMenuItem(value: _Do.replace, child: Text('Replace exercise')),
                PopupMenuItem(value: _Do.skip, child: Text(skipped ? 'Do not skip' : 'Skip exercise')),
                const PopupMenuItem(value: _Do.edit, child: Text('Edit exercise details')),
                const PopupMenuItem(value: _Do.remove, child: Text('Remove from workout')),
              ],
              // In line with the ticks under it.
              child: const SizedBox(
                width: 48,
                height: 48,
                child: Align(alignment: Alignment.centerRight, child: Icon(LucideIcons.ellipsis, size: 24)),
              ),
            ),
          ],
        ),
        if (!skipped) ...[
          for (final s in view.sets)
            LineRow(
              when: setName(view, s),
              whenWidth: 72,
              title: setLine((
                load: s.load,
                unit: s.loadUnit ?? settings.loadUnit,
                reps: s.reps,
                sec: isTimedSet(s) ? s.durationSec : null,
              )),
              value: s.completed ? null : 'Not done',
              trail: s.completed ? AppIcon(AppGlyph.check, size: 20, color: p.ink) : null,
              semanticLabel: [
                setName(view, s),
                setLine((load: s.load, unit: s.loadUnit ?? settings.loadUnit, reps: s.reps, sec: s.durationSec)),
                s.completed ? 'Done' : 'Not done',
                'Change',
              ].join('. '),
              onTap: () => showSetSheet(context, s, title: setName(view, s), settings: settings),
            ),
          LineRow(
            title: 'Add a set',
            lead: AppIcon(AppGlyph.plus, size: 20, color: p.ink),
            last: true,
            onTap: () => guardedWrite(context, () => ref.read(workoutRepoProvider).addSetLike(view.item.id)),
          ),
        ],
      ],
    );
  }
}

/// Parses "m:ss", "h:mm:ss", or plain seconds. Null for empty, -1 if invalid.
int? parseDuration(String text) {
  final t = text.trim();
  if (t.isEmpty) return null;
  final parts = t.split(':');
  if (parts.length > 3) return -1;
  var total = 0;
  for (final p in parts) {
    final n = int.tryParse(p);
    if (n == null || n < 0) return -1;
    total = total * 60 + n;
  }
  return total;
}

/// Changes every value of a set, or deletes it.
Future<void> showSetSheet(BuildContext context, SetEntry set, {required String title, required AppSettings settings}) =>
    showAppSheet<void>(context, (_) => _SetSheet(set: set, title: title, settings: settings));

class _SetSheet extends ConsumerStatefulWidget {
  const _SetSheet({required this.set, required this.title, required this.settings});
  final SetEntry set;
  final String title;
  final AppSettings settings;

  @override
  ConsumerState<_SetSheet> createState() => _SetSheetState();
}

class _SetSheetState extends ConsumerState<_SetSheet> {
  late final SetEntry _s = widget.set;
  late SetType _type = _s.setType;
  late bool _done = _s.completed;
  late String _loadUnit = _s.loadUnit ?? widget.settings.loadUnit;
  late String _distUnit = _s.distanceUnit ?? widget.settings.distanceUnit;
  late final _load = TextEditingController(text: _n(_s.load, 2));
  late final _reps = TextEditingController(text: _s.reps?.toString() ?? '');
  late final _time = TextEditingController(text: _clock(_s.durationSec));
  late final _dist = TextEditingController(text: _n(_s.distance, 3));
  late final _rest = TextEditingController(text: _clock(_s.restSec));
  late final _note = TextEditingController(text: _s.note ?? '');

  /// The values few sets have stay folded until asked for.
  late bool _more = _s.distance != null || (_s.note ?? '').isNotEmpty;
  final _errors = <TextEditingController, String>{};

  static String _n(double? v, int decimals) => v == null ? '' : fmtNum(v, maxDecimals: decimals).replaceAll(',', '');
  static String _clock(int? s) => s == null ? '' : fmtClock(Duration(seconds: s));

  @override
  void dispose() {
    for (final c in [_load, _reps, _time, _dist, _rest, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final load = parseDecimal(_load.text), dist = parseDecimal(_dist.text), reps = parseWhole(_reps.text);
    final time = parseDuration(_time.text), rest = parseDuration(_rest.text);
    bool bad(double? v) => v != null && (v.isNaN || v < 0);
    setState(() {
      _errors
        ..clear()
        ..addAll({
          if (bad(load)) _load: 'Enter a number',
          if (reps != null && reps < 0) _reps: 'Enter a whole number',
          if (time == -1) _time: 'Use m:ss',
          if (bad(dist)) _dist: 'Enter a number',
          if (rest == -1) _rest: 'Use m:ss',
        });
      if (_errors.containsKey(_dist) || _errors.containsKey(_rest)) _more = true;
    });
    if (_errors.isNotEmpty) return;
    final note = _note.text.trim(), repo = ref.read(workoutRepoProvider);
    final ok = await guardedWrite(context, () async {
      await repo.updateSet(
        _s.id,
        SetEntriesCompanion(
          setType: Value(_type),
          load: Value(load),
          loadUnit: Value(load == null ? null : _loadUnit),
          reps: Value(reps),
          durationSec: Value(time),
          distance: Value(dist),
          distanceUnit: Value(dist == null ? null : _distUnit),
          restSec: Value(rest),
          note: Value(note.isEmpty ? null : note),
        ),
      );
      if (_done != _s.completed) await repo.setCompleted(_s.id, _done);
      return true;
    });
    if (ok == true && mounted) Navigator.pop(context);
  }

  Future<void> _delete() async {
    final repo = ref.read(workoutRepoProvider), messenger = ScaffoldMessenger.of(context);
    final removed = await guardedWrite(context, () => repo.deleteSet(_s.id));
    if (!mounted) return;
    Navigator.pop(context);
    if (removed != null) {
      messenger.showSnackBar(messageBar('Set deleted.', actionLabel: 'Undo', onAction: () => repo.restoreSet(removed)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    const gap = SizedBox(height: Space.m);
    Widget field(TextEditingController c, String label, {bool clock = false, bool whole = false}) => TextField(
      controller: c,
      keyboardType: clock
          ? TextInputType.datetime
          : whole
          ? TextInputType.number
          : const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(labelText: label, errorText: _errors[c]),
    );
    Widget pair(Widget a, Widget b) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: a),
        const SizedBox(width: Space.m),
        Expanded(child: b),
      ],
    );
    Widget unit(String value, List<String> all, ValueChanged<String> onChanged) => InputDecorator(
      decoration: const InputDecoration(
        labelText: 'Unit',
        contentPadding: EdgeInsets.symmetric(horizontal: Space.l),
      ),
      child: DropdownButton<String>(
        value: value,
        isExpanded: true,
        style: t.bodyLarge,
        icon: pickerIcon(context),
        underline: const SizedBox.shrink(),
        borderRadius: Radii.medium,
        items: [for (final u in all) DropdownMenuItem(value: u, child: Text(u))],
        onChanged: (v) => setState(() => onChanged(v!)),
      ),
    );
    return SheetBody(
      title: widget.title,
      children: [
        const SizedBox(height: Space.s),
        pair(field(_load, 'Weight'), unit(_loadUnit, Units.loadUnits, (v) => _loadUnit = v)),
        gap,
        pair(field(_reps, 'Reps', whole: true), field(_time, 'Time (m:ss)', clock: true)),
        gap,
        PillTabs<SetType>(
          values: SetType.values,
          selected: _type,
          label: (x) => x.label,
          onChanged: (x) => setState(() => _type = x),
        ),
        const SizedBox(height: Space.xs),
        SwitchRow(title: 'Done', value: _done, onChanged: (v) => setState(() => _done = v)),
        if (!_more)
          LineRow(
            title: 'Distance, rest and note',
            chevron: true,
            last: true,
            onTap: () => setState(() => _more = true),
          )
        else ...[
          const SizedBox(height: 18),
          pair(field(_dist, 'Distance'), unit(_distUnit, Units.distanceUnits, (v) => _distUnit = v)),
          gap,
          field(_rest, 'Rest after (m:ss)', clock: true),
          gap,
          TextField(
            controller: _note,
            minLines: 1,
            maxLines: 3,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Note'),
          ),
        ],
        const SizedBox(height: 22),
        FilledButton(onPressed: _save, child: const Text('Save set')),
        const SizedBox(height: 10),
        QuietButton(label: 'Delete set', expand: true, onTap: _delete),
      ],
    );
  }
}
