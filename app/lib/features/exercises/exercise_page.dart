import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/chalk.dart';
import '../../core/charts.dart';
import '../../core/dates.dart';
import '../../core/format.dart';
import '../../core/icons.dart';
import '../../core/palette.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/database.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../data/workout_repository.dart';
import '../../domain/analytics.dart';
import '../../domain/lifts.dart';
import '../../domain/plates.dart';
import '../../domain/roadmap.dart' show userRef;
import '../../domain/targets.dart';
import '../analytics/insight_data.dart' show todayProvider;
import '../analytics/parts.dart';
import '../workout/exercise_form.dart';
import '../workout/next_up.dart';
import '../workout/pick_bar.dart';
import 'body3d/clay_body.dart';
import 'catalog/model.dart';
import 'library/library.dart';
import 'library/photo_motion.dart';
import 'library/use_move.dart';
import 'lit.dart';

/// Everything about one exercise: how the person has done on it, what to do
/// next time, how to do it, the muscles it works, and every set.
class ExercisePage extends ConsumerWidget {
  /// A built-in or library exercise, by the id a plan and a saved exercise
  /// use for it.
  const ExercisePage({super.key, required String this.catalogId, this.fromWorkout = false}) : rowId = null;

  /// A saved exercise, by its row. It can be the person's own.
  const ExercisePage.saved({super.key, required String this.rowId}) : catalogId = null, fromWorkout = false;

  final String? catalogId, rowId;

  /// Opened above a live workout, where nothing can be started.
  final bool fromWorkout;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lib = ref.watch(libraryProvider);
    final row = rowId != null
        ? ref.watch(exerciseProvider(rowId!)).value
        : ref.watch(catalogExerciseProvider(catalogId!)).value;
    final id = catalogId ?? row?.catalogId, move = id == null ? null : lib.value?.byCatalogId[id];
    final t = Theme.of(context).textTheme, p = context.pal;
    if (move == null && row == null) {
      final waiting = lib.isLoading || (rowId != null && ref.watch(exerciseProvider(rowId!)).isLoading);
      return AppPage(
        title: 'Exercise',
        back: true,
        children: [if (!waiting) const PageTitle('Exercise not found')],
      );
    }
    final own = move == null, name = own ? exerciseTitle(row!) : move.name;
    final sets = row == null ? const <SetRecord>[] : ref.watch(exerciseHistoryProvider(row.id)).value;
    final pick = ref.watch(exercisePickProvider(move?.catalogId ?? userRef(row!.id)));
    final coach = move?.coached, steps = coach?.steps ?? move?.library?.steps ?? const <String>[];
    final live = ref.watch(liveSessionProvider).value;
    final lit = litFor([move?.catalogId], lib.value);
    return AppPage(
      title: name,
      back: true,
      actions: [if (own) _OwnMenu(row!)],
      children: [
        PageTitle(name, sub: _about(move, row)),
        if (sets != null && sets.isNotEmpty) _Record(sets: sets, name: name),
        const SectionTitle('Next time'),
        if (pick.kind != LoadKind.none && pick.load != null) ...[
          const SizedBox(height: 12),
          Bleed(child: PickBar(pick, height: 150)),
          const SizedBox(height: 6),
        ] else
          const SizedBox(height: 6),
        _Next(pick),
        if (!fromWorkout) ...[
          const SizedBox(height: 14),
          Align(
            alignment: Alignment.centerLeft,
            child: QuietButton(
              label: live == null ? 'Start a workout with this' : 'Add to this workout',
              glyph: live == null ? AppGlyph.play : AppGlyph.plus,
              onTap: () => _use(context, ref, move, row, live?.id),
            ),
          ),
        ],
        if (steps.isNotEmpty) ...[
          const SectionTitle('How to do it'),
          if (move?.photos case final photos?) ...[
            const SizedBox(height: 12),
            PhotoMotion(photos: photos, name: name),
          ],
          const SizedBox(height: 8),
          StepList(steps),
          if (coach != null) ...[
            const SizedBox(height: 14),
            Align(
              alignment: Alignment.centerLeft,
              child: QuietButton(label: 'More coaching', onTap: () => showCoaching(context, coach)),
            ),
          ],
        ],
        if (row?.note case final note? when own) ...[
          const SectionTitle('Note'),
          Text(note, style: t.bodyLarge),
        ],
        if (lit.isNotEmpty) ...[
          const SectionTitle('Muscles'),
          Bleed(
            child: SizedBox(
              height: 340,
              child: ClayBody(
                female: ref.watch(currentSettingsProvider).profile.sex == Sex.female,
                label: 'Muscles it works: ${move!.muscles}',
                lit: lit,
                yaw: yawFor(move.target),
              ),
            ),
          ),
        ],
        if (sets != null && sets.isNotEmpty) _EverySet(sets),
        const SizedBox(height: 34),
        Text(
          [
            'General guidance for healthy adults, not medical advice. Stop if you feel sharp pain.',
            if (move?.photos != null) 'Photos: Free Exercise DB, public domain.',
          ].join(' '),
          style: t.bodySmall?.copyWith(color: p.inkSoft),
        ),
      ],
    );
  }

  static String? _about(Move? move, Exercise? row) {
    final kit = move?.equipment ?? row?.equipment, muscles = move?.muscles ?? row?.targetMuscles;
    final parts = [
      if (kit != null && kit.trim().isNotEmpty) kit.trim(),
      if (muscles != null && muscles.trim().isNotEmpty) _capital(_joined(muscles)),
    ];
    return parts.isEmpty ? null : '${parts.join('. ')}.';
  }

  static String _capital(String s) => s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';

  /// "chest, triceps" to "chest and triceps".
  static String _joined(String list) {
    final l = [for (final x in list.split(',')) x.trim().toLowerCase()];
    return l.length < 2 ? l.first : '${l.take(l.length - 1).join(', ')} and ${l.last}';
  }

  Future<void> _use(BuildContext context, WidgetRef ref, Move? move, Exercise? row, String? liveId) => move == null
      ? useExercise(context, ref, exerciseId: row!.id, liveId: liveId)
      : useMove(
          context,
          ref,
          catalogId: move.catalogId,
          name: move.name,
          equipment: move.equipment,
          muscles: move.muscles,
          liveId: liveId,
        );
}

/// The strength line, and three facts about it.
class _Record extends ConsumerWidget {
  const _Record({required this.sets, required this.name});
  final List<SetRecord> sets;
  final String name;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(currentSettingsProvider), today = ref.watch(todayProvider);
    final line = liftLines(sets, unit: settings.loadUnit, minDays: 1).firstOrNull;
    final last = localDayOfInstant(sets.first.session.startedAt, sets.first.session.utcOffsetMinutes);
    final days = daysBetween(last, today), sessions = {for (final r in sets) r.session.id}.length;
    final facts = [
      ?_heaviest(),
      Fact('$sessions', sessions == 1 ? 'Workout' : 'Workouts', small: true),
      Fact(
        days <= 0 ? 'Today' : '$days',
        days <= 0 ? 'Last done' : (days == 1 ? 'Day since' : 'Days since'),
        small: true,
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (line != null)
          if (line.byDay.length > 1)
            ReadChart(
              kind: ChartKind.line,
              top: 26,
              points: [for (final e in line.byDay.entries) ChartPoint(e.key, e.value)],
              format: (v) => fmtNum(line.isWeight ? (v * 2).roundToDouble() / 2 : v),
              day: (d) => d == today ? 'Today' : fmtDayMonth(d),
              value: fmtNum(line.isWeight ? (line.latest * 2).roundToDouble() / 2 : line.latest),
              unit: line.unit,
              caption: _caption(line),
              action: line.measure == LiftMeasure.oneRep ? const HowMark('strength') : null,
              semanticLabel: '$name over time. ${line.measure.label}: ${fmtNum(line.latest)} ${line.unit}.',
            )
          else ...[
            const SizedBox(height: 26),
            BigNumber(
              value: fmtNum(line.isWeight ? (line.latest * 2).roundToDouble() / 2 : line.latest),
              unit: line.unit,
              caption: line.measure.label,
            ),
          ],
        const SizedBox(height: 18),
        FactRow(facts),
      ],
    );
  }

  static String _caption(LiftLine line) {
    final since = fmtDayMonth(line.byDay.keys.first), c = line.change;
    if (c == null) return '${line.measure.label}, no clear change since $since';
    final n = fmtNum((c.abs() * 2).roundToDouble() / 2);
    return '${line.measure.label}, ${c > 0 ? 'up' : 'down'} $n ${line.unit} since $since';
  }

  Fact? _heaviest() {
    final top = heaviestLoads(sets).firstOrNull?.source.set;
    if (top?.load case final load? when load > 0) {
      return Fact(
        plateText(load),
        top!.reps == null ? 'Heaviest' : 'Heaviest, for ${top.reps}',
        unit: top.loadUnit,
        small: true,
      );
    }
    final reps = [for (final r in workingSets(sets)) ?r.set.reps];
    if (reps.isEmpty) return null;
    return Fact('${reps.reduce((a, b) => a > b ? a : b)}', 'Most reps', small: true);
  }
}

/// "62.5 kg × 8. Each side 20 + 1.25." and where it comes from.
class _Next extends ConsumerWidget {
  const _Next(this.pick);
  final DayPick pick;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme, p = context.pal;
    final bar = barLoadOf(ref, pick);
    final value = pick.load == null || pick.reps == null ? pick.value : '${pick.value} × ${pick.reps}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (value.isNotEmpty)
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: value,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                if (bar != null)
                  TextSpan(
                    // An empty bar's weight is the value itself.
                    text: bar.perSide.isEmpty && bar.missing == 0
                        ? '. The empty bar.'
                        : '. ${barText(bar, pick.unit)}.',
                    style: TextStyle(color: p.inkSoft),
                  ),
              ],
            ),
            style: t.bodyLarge?.tabular,
          ),
        const SizedBox(height: 2),
        Text(pick.why, style: t.bodySmall),
      ],
    );
  }
}

/// The latest workouts with this exercise. Each opens that workout.
class _EverySet extends StatefulWidget {
  const _EverySet(this.sets);
  final List<SetRecord> sets;

  @override
  State<_EverySet> createState() => _EverySetState();
}

class _EverySetState extends State<_EverySet> {
  int _show = 8;

  @override
  Widget build(BuildContext context) {
    // Newest first, as they come.
    final by = <String, List<SetRecord>>{};
    for (final r in widget.sets) {
      if (r.set.setType != SetType.warmup) (by[r.session.id] ??= []).add(r);
    }
    if (by.isEmpty) return const SizedBox.shrink();
    final shown = by.values.take(_show).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle('Every set'),
        for (final (i, l) in shown.indexed)
          LineRow(
            when: fmtDayMonth(localDayOfInstant(l.first.session.startedAt, l.first.session.utcOffsetMinutes)),
            whenWidth: 60,
            title: _load(l),
            value: l.map(_done).join(', '),
            last: i == shown.length - 1,
            onTap: () => context.push('/workout/session/${l.first.session.id}'),
          ),
        if (by.length > _show) ...[
          const SizedBox(height: 14),
          QuietButton(label: 'Show older', expand: true, onTap: () => setState(() => _show += 20)),
        ],
      ],
    );
  }

  static String _load(List<SetRecord> l) {
    SetRecord? top;
    for (final r in l) {
      if ((r.set.load ?? 0) > (top?.set.load ?? 0)) top = r;
    }
    return top == null ? 'No weight' : '${plateText(top.set.load!)} ${top.set.loadUnit ?? ''}'.trim();
  }

  static String _done(SetRecord r) => switch ((r.set.reps, r.set.durationSec)) {
    (final n?, _) => '$n',
    (_, final s?) => s < 60 ? '$s s' : fmtClock(Duration(seconds: s)),
    _ => missingText,
  };
}

class _OwnMenu extends ConsumerWidget {
  const _OwnMenu(this.exercise);
  final Exercise exercise;

  @override
  Widget build(BuildContext context, WidgetRef ref) => PopupMenuButton<String>(
    tooltip: 'Exercise options',
    icon: const Icon(LucideIcons.ellipsis),
    onSelected: (v) async {
      if (v == 'edit') {
        await showExerciseForm(context, existing: exercise);
        return;
      }
      final ok = await confirmAction(
        context,
        title: 'Remove this exercise?',
        body: 'Saved workouts keep it and its sets. You will not see it when you look for exercises.',
        confirmLabel: 'Remove',
      );
      if (!ok || !context.mounted) return;
      final done = await guardedWrite(context, () async {
        await ref.read(workoutRepoProvider).archiveExercise(exercise.id);
        return true;
      });
      if (done == true && context.mounted) context.pop();
    },
    itemBuilder: (_) => const [
      PopupMenuItem(value: 'edit', child: Text('Edit')),
      PopupMenuItem(value: 'remove', child: Text('Remove')),
    ],
  );
}

/// How to do an exercise, from the live workout: its muscles and steps.
Future<void> showHowTo(BuildContext context, {required String name, required String? catalogId}) =>
    showAppSheet<void>(context, (_) => _HowTo(name: name, catalogId: catalogId));

class _HowTo extends ConsumerWidget {
  const _HowTo({required this.name, required this.catalogId});
  final String name;
  final String? catalogId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme, lib = ref.watch(libraryProvider).value;
    final move = lib?.byCatalogId[catalogId], coach = move?.coached;
    final steps = coach?.steps ?? move?.library?.steps ?? const <String>[];
    return SheetBody(
      children: [
        Semantics(header: true, child: Text(name, style: t.titleLarge)),
        if (move != null) ...[
          Text(ExercisePage._capital(ExercisePage._joined(move.muscles)), style: t.bodySmall),
          Bleed(
            child: SizedBox(
              height: 270,
              child: ClayBody(
                female: ref.watch(currentSettingsProvider).profile.sex == Sex.female,
                label: 'Muscles it works: ${move.muscles}',
                lit: litFor([catalogId], lib),
                yaw: yawFor(move.target),
              ),
            ),
          ),
          StepList(steps),
          if (coach != null) ..._coaching(context, coach),
        ] else
          Text('You made this exercise, so it has no guide.', style: t.bodySmall),
      ],
    );
  }
}

/// The rest of a coached guide: setting up, breathing, cues, what to avoid,
/// and how to make it easier or harder.
Future<void> showCoaching(BuildContext context, ExerciseDef e) => showAppSheet<void>(
  context,
  (context) => SheetBody(title: e.name, children: [..._coaching(context, e)]),
);

List<Widget> _coaching(BuildContext context, ExerciseDef e) {
  final t = Theme.of(context).textTheme;
  Widget part(String title, List<String> lines) => Padding(
    padding: const EdgeInsets.only(top: 20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(header: true, child: Text(title, style: t.titleMedium)),
        const SizedBox(height: 4),
        for (final l in lines)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(l, style: t.bodyLarge?.copyWith(color: context.pal.inkSoft)),
          ),
      ],
    ),
  );
  return [
    part('Set up', e.setup),
    part('Breathing', [e.breathing]),
    part('Think about', e.cues),
    part('Avoid', e.mistakes),
    part('Easier', [e.easier]),
    part('Harder', [e.harder]),
    part('A good amount', [e.dose, e.tempo]),
  ];
}
