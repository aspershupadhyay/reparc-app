import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/chalk.dart';
import '../../core/dial.dart';
import '../../core/icons.dart';
import '../../core/motion.dart';
import '../../core/tokens.dart';
import '../../core/widgets.dart';
import '../../data/providers.dart';
import '../../domain/roadmap.dart';
import '../exercises/library/library.dart';
import 'exercise_picker.dart';
import 'start_workout.dart';

/// One plan day: warm-up, exercises with targets, cool-down. Every part can
/// be changed. Start opens a live workout with these exercises.
class PlanDayScreen extends ConsumerWidget {
  const PlanDayScreen({super.key, required this.programId, required this.day});
  final String programId;
  final int day;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final prog = ref.watch(programProvider(programId)).value;
    if (prog == null || day >= prog.plan.days.length) {
      return const AppPage(title: 'Plan day', back: true, children: []);
    }
    final plan = prog.plan, d = plan.days[day];
    final repo = ref.read(programRepoProvider);
    final live = ref.watch(liveSessionProvider).value;

    Future<void> saveDay(PlanDay next) {
      final days = [...plan.days]..[day] = next;
      return guardedWrite(context, () => repo.save(programId, plan.copyWith(days: days)));
    }

    // Reads the day again, so a change made after the removal stays.
    Future<void> putBack(PlanItem item, int index) => guardedWrite(context, () async {
      final now = (await repo.watch(programId).first)?.plan;
      if (now == null || day >= now.days.length) return;
      final items = [...now.days[day].items];
      items.insert(index.clamp(0, items.length), item);
      await repo.save(programId, now.copyWith(days: [...now.days]..[day] = now.days[day].copyWith(items: items)));
    });

    Future<void> editItem(int index) async {
      final result = await showAppSheet<_ItemEdit>(
        context,
        (_) => _ItemSheet(item: d.items[index], first: index == 0, last: index == d.items.length - 1),
      );
      if (result == null || !context.mounted) return;
      final items = [...d.items];
      if (result.remove) {
        final removed = items.removeAt(index);
        await saveDay(d.copyWith(items: items));
        if (context.mounted) {
          showMessage(
            context,
            '${removed.name} removed',
            actionLabel: 'Undo',
            onAction: () => putBack(removed, index),
          );
        }
        return;
      }
      if (result.moveBy != 0) {
        final to = index + result.moveBy;
        if (to < 0 || to >= items.length) return;
        final it = items.removeAt(index);
        items.insert(to, it);
      } else {
        items[index] = result.item!;
      }
      await saveDay(d.copyWith(items: items));
    }

    Future<void> addExercise() async {
      final rowId = await pickExercise(context);
      if (rowId == null || !context.mounted) return;
      final row = await ref.read(workoutRepoProvider).exercise(rowId);
      if (row == null || !context.mounted) return;
      final items = [...d.items];
      final at = items.lastIndexWhere((i) => i.kind != ItemKind.cooldown) + 1;
      items.insert(
        at,
        PlanItem(
          kind: ItemKind.accessory,
          exerciseId: row.catalogId ?? userRef(row.id),
          name: row.name,
          sets: 3,
          repsLow: 10,
          repsHigh: 12,
          restSec: 90,
          rir: 2,
        ),
      );
      await saveDay(d.copyWith(items: items));
    }

    List<Widget> rows(bool Function(PlanItem) test) {
      final of = [
        for (final (i, it) in d.items.indexed)
          if (test(it)) (i, it),
      ];
      return [
        for (final (n, (i, it)) in of.indexed)
          LineRow(
            title: it.name,
            sub: it.kind == ItemKind.warmup ? it.note : (it.kind == ItemKind.main ? 'Main lift' : null),
            value: it.target,
            last: n == of.length - 1,
            semanticLabel: '${it.name}. ${it.kind.label}. ${it.details}. Change',
            onTap: () => editItem(i),
          ),
      ];
    }

    final rampUp = d.work.where((i) => i.rampUp).firstOrNull;
    return AppPage(
      title: d.name,
      back: true,
      actions: [
        PopupMenuButton<String>(
          tooltip: 'Day options',
          icon: const Icon(LucideIcons.ellipsis),
          onSelected: (v) async {
            switch (v) {
              case 'rename':
                final name = await promptText(context, title: 'Rename day', label: 'Day name', initial: d.name);
                if (name != null) await saveDay(d.copyWith(name: name));
              case 'earlier' || 'later':
                final to = v == 'earlier' ? day - 1 : day + 1;
                final days = [...plan.days]..removeAt(day);
                days.insert(to, d);
                await guardedWrite(context, () => repo.save(programId, plan.copyWith(days: days)));
                if (context.mounted) context.pushReplacement('/workout/plan/$programId/day/$to');
              case 'remove':
                final ok = await confirmAction(
                  context,
                  title: 'Remove ${d.name}?',
                  body: 'Saved workouts from this day do not change.',
                  confirmLabel: 'Remove',
                  destructive: true,
                );
                if (!ok || !context.mounted) return;
                final days = [...plan.days]..removeAt(day);
                context.pop();
                await repo.save(programId, plan.copyWith(days: days));
                // The same day stays next. After the last one comes the first.
                final next = prog.nextDay > day ? prog.nextDay - 1 : prog.nextDay;
                if (next != prog.row.nextDay) await repo.setNextDay(programId, next % days.length);
            }
          },
          itemBuilder: (_) => [
            const PopupMenuItem(value: 'rename', child: Text('Rename day')),
            if (day > 0) const PopupMenuItem(value: 'earlier', child: Text('Move day earlier')),
            if (day < plan.days.length - 1) const PopupMenuItem(value: 'later', child: Text('Move day later')),
            if (plan.days.length > 1) const PopupMenuItem(value: 'remove', child: Text('Remove day')),
          ],
        ),
      ],
      bottom: d.work.isEmpty && live == null
          ? null
          : FilledButton(
              onPressed: () => live == null
                  ? startWorkout(context, ref, programId: programId, programDay: day)
                  : context.push('/live/${live.id}'),
              child: Text(live == null ? 'Start workout' : 'Continue workout'),
            ),
      children: [
        PageTitle(
          d.name,
          sub: d.work.isEmpty
              ? 'Add exercises in the order you train them.'
              : [
                  if (d.focus.isNotEmpty) d.focus,
                  '${d.workSets} sets',
                  'about ${d.minutes} minutes',
                ].join(', '),
        ),
        const SizedBox(height: 14),
        ...rows((i) => i.kind != ItemKind.warmup && i.kind != ItemKind.cooldown),
        const SizedBox(height: 14),
        Align(
          alignment: Alignment.centerLeft,
          child: QuietButton(label: 'Add exercise', glyph: AppGlyph.plus, onTap: addExercise),
        ),
        if (plan.showWarmup && d.warmup.isNotEmpty)
          _Folded(
            title: 'Warm-up',
            sub: [
              'About ${d.warmupMinutes} minutes.',
              if (rampUp != null)
                '${rampUp.name} then starts with lighter sets: ${rampUpText(plan.level)} of your working weight.',
            ].join(' '),
            children: rows((i) => i.kind == ItemKind.warmup),
          ),
        if (plan.showCooldown && d.cooldown.isNotEmpty)
          _Folded(
            title: 'Cool-down',
            sub: '${d.cooldown.length} stretches. They are not logged.',
            children: rows((i) => i.kind == ItemKind.cooldown),
          ),
        if (d.work.isNotEmpty) ...[
          const SizedBox(height: 30),
          Text('Tap an exercise to change its sets, reps and rest, or to swap it.', style: t.bodySmall),
        ],
      ],
    );
  }
}

/// A part of the day that is folded to its heading until it is tapped, so
/// the main work is on the first screen.
class _Folded extends StatefulWidget {
  const _Folded({required this.title, required this.sub, required this.children});
  final String title, sub;
  final List<Widget> children;

  @override
  State<_Folded> createState() => _FoldedState();
}

class _FoldedState extends State<_Folded> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          expanded: _open,
          child: Pressable(
            onTap: () => setState(() => _open = !_open),
            dim: 0.55,
            scale: 1,
            child: Row(
              children: [
                Expanded(child: SectionTitle(widget.title, sub: widget.sub)),
                const SizedBox(width: 14),
                Padding(
                  padding: const EdgeInsets.only(top: Space.section),
                  child: AnimatedRotation(
                    turns: _open ? 0.5 : 0,
                    duration: motionOf(context, Motion.page),
                    curve: Motion.glide,
                    child: const AppIcon(AppGlyph.down, size: 20),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (_open) Appear(dy: 8, child: Column(children: widget.children)),
      ],
    );
  }
}

class _ItemEdit {
  const _ItemEdit.save(PlanItem this.item) : remove = false, moveBy = 0;
  const _ItemEdit.remove() : item = null, remove = true, moveBy = 0;
  const _ItemEdit.move(this.moveBy) : item = null, remove = false;
  final PlanItem? item;
  final bool remove;
  final int moveBy;
}

class _ItemSheet extends ConsumerStatefulWidget {
  const _ItemSheet({required this.item, required this.first, required this.last});
  final PlanItem item;
  final bool first, last;

  @override
  ConsumerState<_ItemSheet> createState() => _ItemSheetState();
}

class _ItemSheetState extends ConsumerState<_ItemSheet> {
  late PlanItem _it = widget.item;

  Widget _dial(
    String label,
    int? value,
    List<int> stops,
    ValueChanged<int> onChanged, {
    int? start,
    String Function(int)? text,
    String unit = '',
  }) => Expanded(
    child: StepDial(
      label: label,
      value: value?.toDouble(),
      stops: [for (final s in stops) s.toDouble()],
      start: (start ?? stops.first).toDouble(),
      round: 1,
      spacing: 60,
      format: (v) => text == null ? '${v.round()}' : text(v.round()),
      speak: (v) => '${v.round()} $unit'.trim(),
      onChanged: (v) => onChanged(v.round()),
      onSettled: (v) => onChanged(v.round()),
    ),
  );

  Future<void> _swap() async {
    final to = await _swapItem(context, ref, _it);
    if (to != null && mounted) setState(() => _it = _it.copyWith(exerciseId: to.$1, name: to.$2));
  }

  static List<int> _range(int a, int b, [int step = 1]) => [for (var i = a; i <= b; i += step) i];

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final work = _it.kind != ItemKind.warmup && _it.kind != ItemKind.cooldown;
    final low = _it.repsLow, high = _it.repsHigh ?? low;
    return SheetBody(
      children: [
        Semantics(header: true, child: Text(_it.name, style: t.titleLarge)),
        Text(_it.kind.label, style: t.bodySmall),
        const SizedBox(height: 18),
        Row(
          children: [
            _dial('Sets', _it.sets, _range(1, 10), (v) => setState(() => _it = _it.copyWith(sets: v))),
            const SizedBox(width: 12),
            if (_it.seconds != null)
              _dial(
                'Seconds',
                _it.seconds,
                [..._range(10, 120, 5), ..._range(150, 600, 30), ..._range(660, 3600, 60)],
                (v) => setState(() => _it = _it.copyWith(seconds: v)),
                unit: 'seconds',
              )
            else if (work)
              _dial(
                'Rest',
                _it.restSec,
                _range(15, 300, 15),
                (v) => setState(() => _it = _it.copyWith(restSec: v)),
                start: 90,
                text: (s) => '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}',
                unit: 'seconds',
              )
            else
              const Expanded(child: SizedBox()),
          ],
        ),
        if (_it.seconds == null) ...[
          const SizedBox(height: 18),
          Row(
            children: [
              _dial('Fewest reps', low, _range(1, 50), (v) {
                setState(() => _it = _it.copyWith(repsLow: v, repsHigh: high == null || high < v ? v : high));
              }, start: 8),
              const SizedBox(width: 12),
              _dial('Most reps', high, _range(1, 50), (v) {
                setState(() => _it = _it.copyWith(repsHigh: v, repsLow: low == null || low > v ? v : low));
              }, start: 12),
            ],
          ),
        ],
        if (work && _it.seconds == null) ...[
          const SizedBox(height: 22),
          Text('Reps left when you stop a set', style: t.titleSmall),
          const SizedBox(height: 10),
          PillTabs<int>(
            values: const [0, 1, 2, 3, 4],
            selected: _it.rir,
            label: (v) => '$v',
            onChanged: (v) => setState(() => _it = _it.copyWith(rir: v)),
          ),
        ],
        const SizedBox(height: 10),
        LineRow(title: 'Swap exercise', chevron: true, last: true, onTap: _swap),
        const SizedBox(height: 14),
        FilledButton(onPressed: () => Navigator.pop(context, _ItemEdit.save(_it)), child: const Text('Save')),
        const SizedBox(height: 10),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            if (!widget.first)
              QuietButton(label: 'Move up', onTap: () => Navigator.pop(context, const _ItemEdit.move(-1))),
            if (!widget.last)
              QuietButton(label: 'Move down', onTap: () => Navigator.pop(context, const _ItemEdit.move(1))),
            QuietButton(label: 'Remove', onTap: () => Navigator.pop(context, const _ItemEdit.remove())),
          ],
        ),
      ],
    );
  }
}

/// Close stand-ins first, then the whole library.
Future<(String, String)?> _swapItem(BuildContext context, WidgetRef ref, PlanItem item) async {
  final alts = [
    for (final (id, name) in alternativesFor(item))
      if (id != item.exerciseId) (id, name),
  ];
  final lib = await ref.read(libraryProvider.future);
  if (!context.mounted) return null;
  final picked = alts.isEmpty
      ? 'search'
      : await showAppSheet<Object>(
          context,
          (context) => SheetBody(
            title: 'Swap ${item.name[0].toLowerCase()}${item.name.substring(1)}',
            children: [
              for (final a in alts)
                LineRow(
                  title: a.$2,
                  sub: lib.byCatalogId[a.$1]?.equipKind.label,
                  onTap: () => Navigator.pop(context, a),
                ),
              LineRow(
                title: 'Search all exercises',
                chevron: true,
                last: true,
                onTap: () => Navigator.pop(context, 'search'),
              ),
            ],
          ),
        );
  if (picked is (String, String)) return picked;
  if (picked == null || !context.mounted) return null;
  final m = await pickMove(context);
  return m == null ? null : (m.catalogId, m.name);
}
