import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/chalk.dart';
import '../../core/charts.dart';
import '../../core/format.dart';
import '../../core/palette.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/database.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../data/workout_repository.dart';
import '../../domain/analytics.dart';
import '../../domain/lifts.dart';
import '../../domain/load.dart';
import '../../domain/plates.dart';
import '../../domain/targets.dart';
import '../analytics/parts.dart';
import '../exercises/body3d/clay_body.dart';
import '../exercises/library/library.dart';
import '../exercises/lit.dart';
import 'effort_sheet.dart';
import 'exercise_form.dart';
import 'plan_view.dart' show exerciseRoute;
import 'session_editor.dart';

/// Every finished set of one workout, as records.
List<SetRecord> recordsOf(SessionDetail d) => [
  for (final e in d.exercises)
    for (final s in e.sets)
      if (s.completed) SetRecord(s, e.exercise, d.session),
];

/// The exercises of a finished workout that hold a new best.
final newBestsProvider = Provider.autoDispose.family<Set<String>, String>((ref, id) {
  final d = ref.watch(sessionProvider(id)).value;
  if (d == null) return const {};
  return {
    for (final e in d.exercises)
      if (isNewBest(ref.watch(exerciseHistoryProvider(e.exercise.id)).value ?? const [], id)) e.exercise.id,
  };
});

/// "62.5 × 10,  62.5 × 9" or "12,  10,  8".
///
/// Warm-up sets are left out, unless there is nothing else.
String setsText(Iterable<SetEntry> sets) => [
  for (final s
      in sets.any((s) => s.completed && s.setType != SetType.warmup)
          ? sets.where((s) => s.setType != SetType.warmup)
          : sets)
    if (s.completed)
      switch ((s.load, s.reps, s.durationSec)) {
        (final l?, final r?, _) when l > 0 => '${plateText(l)} × $r',
        (_, final r?, _) => '$r',
        (_, _, final d?) => d < 60 ? '$d s' : fmtClock(Duration(seconds: d)),
        (final l?, _, _) => plateText(l),
        _ => missingText,
      },
].join(',  ');

/// A finished workout: how long, how much, the muscles, and every set.
class SessionDetailScreen extends ConsumerWidget {
  const SessionDetailScreen({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(sessionProvider(id)), d = value.value;
    if (d == null) {
      return AppPage(
        title: 'Workout',
        back: true,
        children: [if (value.hasValue) const PageTitle('This workout was deleted')],
      );
    }
    final s = d.session, settings = ref.watch(currentSettingsProvider), t = Theme.of(context).textTheme;
    final local = s.startedAt.toUtc().add(Duration(minutes: s.utcOffsetMinutes));
    final sets = recordsOf(d), work = workingSets(sets), volume = volumeOf(sets);
    final duration = SessionSummary(s, 0, 0).duration;
    final reps = work.fold(0, (a, r) => a + (r.set.reps ?? 0));
    final best = ref.watch(newBestsProvider(id));
    final done = [
      for (final e in d.exercises)
        if (e.completedSets > 0) e,
    ];
    final lit = litFor([for (final r in work) r.exercise.catalogId], ref.watch(libraryProvider).value);
    return AppPage(
      title: s.name,
      back: true,
      actions: [_Menu(d)],
      children: [
        PageTitle(s.name, sub: fmtDate(local)),
        if (s.status.isLive) ...[
          const SizedBox(height: 20),
          FilledButton(onPressed: () => context.push('/live/$id'), child: const Text('Continue workout')),
        ],
        const SizedBox(height: 24),
        FactRow([
          if (duration != null) Fact('${duration.inMinutes}', 'Minutes'),
          Fact('${work.length}', 'Sets'),
          if (volume.counted > 0)
            Fact(fmtNum(volume.inUnit(settings.loadUnit), maxDecimals: 0), '${settings.loadUnit} lifted')
          else if (reps > 0)
            Fact('$reps', 'Reps'),
        ]),
        if (lit.isNotEmpty) ...[
          const SizedBox(height: 14),
          Bleed(
            child: SizedBox(
              height: 320,
              child: ClayBody(
                female: settings.profile.sex == Sex.female,
                label:
                    'Muscles worked: ${[for (final m in lit.entries)
                      if (m.value == 1) m.key.label].join(', ')}',
                lit: lit,
                yaw: -0.5,
              ),
            ),
          ),
        ],
        const SizedBox(height: 20),
        if (done.isEmpty)
          Text('No sets were done in this workout.', style: t.bodySmall)
        else
          for (final (i, e) in done.indexed)
            LineRow(
              title: exerciseTitle(e.exercise),
              sub: setsText(e.sets),
              semanticLabel: [
                exerciseTitle(e.exercise),
                setsText(e.sets),
                if (best.contains(e.exercise.id)) 'New best',
              ].join('. '),
              trail: best.contains(e.exercise.id)
                  ? Text('New best', style: t.bodySmall?.weight(FontWeight.w700).copyWith(color: context.pal.ink))
                  : null,
              last: i == done.length - 1,
              onTap: () => context.push(exerciseRoute(e.exercise.catalogId ?? 'user:${e.exercise.id}')),
            ),
        if (!s.status.isLive) ...[
          const SectionTitle('How hard it felt'),
          LineRow(
            title: s.effort == null ? 'Not rated yet' : effortWords[s.effort!.clamp(0, 10)],
            sub: 'Used for your training load.',
            value: s.effort == null ? 'Rate it' : '${s.effort} of 10',
            strong: s.effort == null,
            last: true,
            onTap: () async {
              final v = await showEffortSheet(context, now: s.effort);
              if (v != null && context.mounted) {
                await guardedWrite(context, () => ref.read(workoutRepoProvider).setSessionEffort(id, v));
              }
            },
          ),
        ],
        if (s.note case final note? when note.trim().isNotEmpty) ...[
          const SectionTitle('Note', bottom: 6),
          Text(note.trim(), style: t.bodyLarge),
        ],
      ],
    );
  }
}

class _Menu extends ConsumerWidget {
  const _Menu(this.d);
  final SessionDetail d;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(workoutRepoProvider), s = d.session;
    return PopupMenuButton<String>(
      tooltip: 'Workout options',
      icon: const Icon(LucideIcons.ellipsis),
      onSelected: (v) async {
        switch (v) {
          case 'edit':
            await context.push('/workout/session/${s.id}/edit');
          case 'rename':
            final name = await promptText(context, title: 'Rename workout', label: 'Name', initial: s.name);
            if (name != null && context.mounted) await guardedWrite(context, () => repo.renameSession(s.id, name));
          case 'delete':
            final ok = await confirmAction(
              context,
              title: 'Delete this workout?',
              body: 'This deletes the workout and all its sets from this phone. You cannot undo this.',
              confirmLabel: 'Delete',
              destructive: true,
            );
            if (!ok || !context.mounted) return;
            final done = await guardedWrite(context, () async {
              await repo.deleteSession(s.id);
              return true;
            });
            if (done == true && context.mounted) {
              showMessage(context, 'Workout deleted');
              context.canPop() ? context.pop() : context.go('/workout');
            }
        }
      },
      itemBuilder: (_) => [
        if (!s.status.isLive) const PopupMenuItem(value: 'edit', child: Text('Edit sets and note')),
        const PopupMenuItem(value: 'rename', child: Text('Rename')),
        const PopupMenuItem(value: 'delete', child: Text('Delete workout')),
      ],
    );
  }
}

/// Corrects a saved workout (handbook 4.2, step 8).
class SessionEditScreen extends ConsumerWidget {
  const SessionEditScreen({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(sessionProvider(id)), d = value.value;
    return AppPage(
      title: 'Edit workout',
      back: true,
      children: d == null
          ? [if (value.hasValue) const PageTitle('This workout was deleted')]
          : [
              PageTitle('Edit workout', sub: d.session.name),
              const SizedBox(height: 14),
              SessionExerciseList(detail: d, live: false),
              const SectionTitle('Note', bottom: 12),
              _NoteField(sessionId: id, initial: d.session.note),
            ],
    );
  }
}

class _NoteField extends ConsumerStatefulWidget {
  const _NoteField({required this.sessionId, required this.initial});
  final String sessionId;
  final String? initial;

  @override
  ConsumerState<_NoteField> createState() => _NoteFieldState();
}

class _NoteFieldState extends ConsumerState<_NoteField> {
  late final _c = TextEditingController(text: widget.initial ?? '');

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
    controller: _c,
    minLines: 2,
    maxLines: 6,
    textCapitalization: TextCapitalization.sentences,
    decoration: const InputDecoration(hintText: 'Add a note about this workout'),
    onChanged: (v) => ref.read(workoutRepoProvider).setSessionNote(widget.sessionId, v),
  );
}
