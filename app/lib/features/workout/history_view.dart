import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../activity/activity_format.dart';
import '../../core/chalk.dart';
import '../../core/dates.dart';
import '../../core/format.dart';
import '../../core/palette.dart';
import '../../data/database.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../domain/week_plan.dart';
import '../analytics/insight_data.dart' show todayProvider;
import 'next_up.dart';
import 'start_workout.dart';

/// One finished workout, run, walk, or ride.
class DoneItem {
  const DoneItem({
    required this.day,
    required this.at,
    required this.name,
    required this.route,
    this.minutes,
    this.kg,
    this.metres,
    this.open = false,
  });
  final DateTime day, at;
  final String name, route;
  final int? minutes;

  /// Load times reps, in kilograms. Null when no set has both.
  final double? kg;

  /// How far a run, walk, or ride went.
  final double? metres;

  /// Never finished by the person.
  final bool open;
}

/// One calendar week, newest first.
class DoneWeek {
  const DoneWeek(this.monday, this.items);
  final DateTime monday;
  final List<DoneItem> items;

  double get kg => items.fold(0, (a, i) => a + (i.kg ?? 0));
  double get metres => items.fold(0, (a, i) => a + (i.metres ?? 0));
}

DateTime mondayOf(DateTime d) => addDays(d, 1 - d.weekday);

/// Groups finished work into weeks, newest first.
List<DoneWeek> doneWeeks(Iterable<DoneItem> items) {
  final sorted = [...items]..sort((a, b) => b.at.compareTo(a.at));
  final out = <DoneWeek>[];
  for (final i in sorted) {
    final m = mondayOf(i.day);
    if (out.isEmpty || out.last.monday != m) out.add(DoneWeek(m, []));
    out.last.items.add(i);
  }
  return out;
}

int? _whole(Duration? d) => d == null ? null : (d.inSeconds / 60).round().clamp(1, 1 << 20);

final doneWeeksProvider = Provider.autoDispose<List<DoneWeek>?>((ref) {
  final lifts = ref.watch(historyProvider), moves = ref.watch(activityHistoryProvider);
  if (!lifts.hasValue || !moves.hasValue) return null;
  return doneWeeks([
    for (final h in lifts.value!)
      DoneItem(
        day: localDayOfInstant(h.session.startedAt, h.session.utcOffsetMinutes),
        at: h.session.startedAt,
        name: h.session.name,
        route: '/workout/session/${h.session.id}',
        minutes: _whole(h.duration),
        kg: h.volume?.kg,
        open: h.session.status == SessionStatus.incomplete,
      ),
    for (final GpsActivity a in moves.value!)
      DoneItem(
        day: localDayOfInstant(a.startedAt, a.utcOffsetMinutes),
        at: a.startedAt,
        name: a.name,
        route: '/workout/activity/${a.id}',
        minutes: _whole(a.movingSec == null ? null : Duration(seconds: a.movingSec!)),
        metres: a.distanceM,
      ),
  ]);
});

/// Every finished workout, a week at a time.
class HistoryView extends ConsumerStatefulWidget {
  const HistoryView({super.key});

  @override
  ConsumerState<HistoryView> createState() => _HistoryViewState();
}

class _HistoryViewState extends ConsumerState<HistoryView> {
  int _show = 4;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme, p = context.pal;
    final weeks = ref.watch(doneWeeksProvider);
    if (weeks == null) return const SizedBox(height: 200);
    if (weeks.isEmpty) return const _Empty();
    final today = ref.watch(todayProvider), unit = ref.watch(currentSettingsProvider.select((s) => s.loadUnit));
    final far = ref.watch(currentSettingsProvider.select((s) => s.distanceUnit));
    String distance(double m) {
      final (n, u) = distanceParts(m, far);
      return '$n $u';
    }

    final now = mondayOf(today);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, w) in weeks.take(_show).indexed) ...[
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : 34, bottom: 6),
            child: Semantics(
              header: true,
              child: Text(switch (daysBetween(w.monday, now)) {
                0 => 'This week',
                7 => 'Last week',
                _ => '${fmtDayMonth(w.monday)} to ${fmtDayMonth(addDays(w.monday, 6))}',
              }, style: t.titleLarge),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(
              [
                '${w.items.length} workout${w.items.length == 1 ? '' : 's'}',
                if (w.kg > 0) '${fmtNum(unit == 'lb' ? w.kg / 0.45359237 : w.kg, maxDecimals: 0)} $unit lifted',
                if (w.metres >= 10) distance(w.metres),
              ].join(', '),
              style: t.bodySmall?.copyWith(color: p.inkSoft),
            ),
          ),
          for (final (j, d) in w.items.indexed)
            LineRow(
              when: d.day == today ? 'Today' : weekdayShort(d.day.weekday),
              title: d.name,
              value: d.open
                  ? 'Not finished'
                  : d.metres != null
                  ? distance(d.metres!)
                  : (d.minutes == null ? null : '${d.minutes} min'),
              last: j == w.items.length - 1,
              onTap: () => context.push(d.route),
            ),
        ],
        if (weeks.length > _show) ...[
          const SizedBox(height: 24),
          QuietButton(label: 'Show older', expand: true, onTap: () => setState(() => _show += 8)),
        ],
      ],
    );
  }
}

class _Empty extends ConsumerWidget {
  const _Empty();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme, p = context.pal;
    final program = ref.watch(activeProgramProvider).value, next = ref.watch(weekPlanProvider).next;
    final live = ref.watch(liveSessionProvider).value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('No workouts yet', style: t.displaySmall),
        Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 22),
          child: Text(
            'Your first one shows here, with every set.',
            style: t.bodyLarge?.copyWith(color: p.inkSoft),
          ),
        ),
        FilledButton(
          onPressed: () => live != null
              ? context.push('/live/${live.id}')
              : startWorkout(context, ref, programId: next == null ? null : program?.id, programDay: next),
          child: Text(
            live != null
                ? 'Continue workout'
                : program == null || next == null
                ? 'Start workout'
                : 'Start ${program.plan.days[next].name}',
          ),
        ),
      ],
    );
  }
}
