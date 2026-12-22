import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/chalk.dart';
import '../../../core/charts.dart';
import '../../../core/dates.dart';
import '../../../core/format.dart';
import '../../../core/palette.dart';
import '../../../core/tokens.dart';
import '../../../core/widgets.dart';
import '../../../data/analytics_repository.dart';
import '../../../data/providers.dart';
import '../../../data/workout_repository.dart';
import '../../../domain/analytics.dart';
import '../../../domain/lifts.dart';
import '../../../domain/load.dart';
import '../../../domain/targets.dart';
import '../../../domain/volume.dart';
import '../../exercises/catalog/model.dart';
import '../../exercises/library/library.dart';
import '../../exercises/body3d/clay_body.dart';
import '../../exercises/muscle_map.dart';
import '../../exercises/rig/anatomy.dart';
import '../../workout/effort_sheet.dart';
import '../insight_data.dart';
import '../parts.dart';

/// Training: is it working, is it balanced, and is it too much.
class TrainingView extends ConsumerStatefulWidget {
  const TrainingView({super.key});

  @override
  ConsumerState<TrainingView> createState() => _TrainingViewState();
}

class _TrainingViewState extends ConsumerState<TrainingView> {
  String? _lift;

  @override
  Widget build(BuildContext context) {
    final today = ref.watch(todayProvider), unit = ref.watch(currentSettingsProvider.select((s) => s.loadUnit));
    final span = ref.watch(analyticsSpanProvider), soft = context.pal.inkSoft;
    final all = ref.watch(historyProvider);
    if (all.value case final h? when h.isEmpty) {
      return NothingYet(
        title: 'Nothing to show yet',
        body: 'Two workouts with the same lift draw the first line.',
        action: 'Open Workout',
        onAction: () => context.go('/workout'),
      );
    }
    return AsyncBody(
      value: ref.watch(progressProvider((addDays(today, -(span.days - 1)), today))),
      builder: (s) {
        final lifts = liftLines(s.sets, unit: unit).take(8).toList(), top = topLift(lifts);
        final chosen = lifts.where((l) => l.exerciseId == _lift).firstOrNull ?? top ?? lifts.firstOrNull;
        final title = top != null
            ? '${top.name} is up ${fmtNum(top.change, maxDecimals: top.isWeight ? 1 : 0)} ${top.unit}'
            : lifts.any((l) => l.trend != null)
            ? 'Your lifts are holding steady'
            : '${_count(s.sessions.length, 'workout')} in ${span.days} days';
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Headline(title),
            if (chosen != null) ...[
              _LiftChart(chosen, today: today),
              const SizedBox(height: 10),
              TextTabs<LiftLine>(
                values: lifts,
                selected: chosen,
                label: (l) => l.name,
                bottom: 0,
                bleed: sideFor(MediaQuery.sizeOf(context).width),
                onChanged: (l) => setState(() => _lift = l.exerciseId),
              ),
            ] else
              Padding(
                padding: const EdgeInsets.only(top: Space.s),
                child: Text(
                  span == Span.quarter
                      ? 'Log the same exercise on two days to see its line.'
                      : 'Pick a longer range to see your lifts.',
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: soft),
                ),
              ),
            const RangeTabs(),
            if (s.sets.isNotEmpty) _Muscles(s),
            const _Volume(),
            _Load(unit: unit),
            _Adherence(s),
            _Marks(all.value ?? const []),
          ],
        );
      },
    );
  }
}

String _count(int n, String one) => '$n $one${n == 1 ? '' : 's'}';

class _LiftChart extends StatelessWidget {
  const _LiftChart(this.l, {required this.today});
  final LiftLine l;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final c = l.change;
    return ReadChart(
      points: [for (final e in l.byDay.entries) ChartPoint(e.key, e.value)],
      kind: ChartKind.line,
      format: (v) => fmtNum(v, maxDecimals: l.isWeight ? 1 : 0),
      day: dayWords(today),
      value: fmtNum(l.latest, maxDecimals: l.isWeight ? 1 : 0),
      unit: l.unit,
      caption: l.measure.label,
      action: const HowMark('strength'),
      semanticLabel:
          '${l.name}, ${l.measure.label.toLowerCase()}: ${fmtNum(l.latest)} ${l.unit}. '
          '${c == null ? 'No clear change yet' : '${c > 0 ? 'Up' : 'Down'} ${fmtNum(c.abs(), maxDecimals: 1)} ${l.unit}'}',
    );
  }
}

/// Twelve weeks of training load, with the usual range of the last month.
class _Load extends ConsumerWidget {
  const _Load({required this.unit});
  final String unit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = ref.watch(todayProvider), work = ref.watch(workProvider(84)).value ?? const <WorkDone>[];
    if (work.isEmpty) return const SizedBox.shrink();
    final items = [for (final w in work) w.asLoad];
    final c = compareLoad(items, today);
    final weeks = [for (var i = 11; i >= 0; i--) loadWeek(items, addDays(today, -7 * i))];
    final unrated = [
      for (final w in work.reversed)
        if (w.effort == null && !w.day.isBefore(addDays(today, -6))) w,
    ];
    final usual = c.usual;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle('Training load', sub: 'Minutes times how hard it felt', action: HowMark('load')),
        ReadChart(
          kind: ChartKind.bars,
          points: [
            for (final w in weeks)
              ChartPoint(
                addDays(w.from, 6),
                w.rated == 0 && w.items > 0 ? null : w.total,
                note: w.items > w.rated ? '${w.rated} of ${w.items} answered' : _count(w.items, 'workout'),
              ),
          ],
          format: (v) => fmtNum(v, maxDecimals: 0),
          day: weekWords(today),
          value: c.week.rated == 0 && c.week.items > 0 ? null : fmtNum(c.week.total, maxDecimals: 0),
          caption: usual == null
              ? 'Last 7 days'
              : 'Last 7 days. Your usual week is ${fmtNum(usual.low, maxDecimals: 0)} to ${fmtNum(usual.high, maxDecimals: 0)}',
          band: usual == null ? null : (low: usual.low, high: usual.high),
          bandLabel: 'Your usual week',
        ),
        for (final w in unrated.take(3))
          LineRow(
            title: 'How hard was ${w.name}?',
            sub: fmtDayShort(w.day),
            value: 'Answer',
            onTap: () async {
              final v = await showEffortSheet(context);
              if (v == null || !context.mounted) return;
              await guardedWrite(context, () async {
                w.isLift
                    ? await ref.read(workoutRepoProvider).setSessionEffort(w.id, v)
                    : await ref.read(activityRepoProvider).setEffort(w.id, v);
              });
            },
          ),
      ],
    );
  }
}

/// Sets a week for each body area, beside the body they train.
class _Muscles extends ConsumerWidget {
  const _Muscles(this.s);
  final ProgressSummary s;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lib = ref.watch(libraryProvider).value;
    final female = ref.watch(currentSettingsProvider.select((s) => s.profile.sex == Sex.female));
    final weeks = math.max(1.0, s.dayCount / 7);
    final total = fractionalSets<Muscle>(s.sets, musclesOf: (r) => musclesForCatalogId(r.exercise.catalogId, lib));
    if (total.isEmpty) return const SizedBox.shrink();
    final by = {for (final e in total.entries) e.key: e.value / weeks};
    // An area is as well trained as its most trained muscle; adding them up
    // would count one set of rows three times.
    double area(BodyArea a) => maxOf([for (final m in areaMuscles[a]!) by[m] ?? 0]);
    final most = maxOf([for (final a in BodyArea.values) area(a)], 12);
    final large = MediaQuery.textScalerOf(context).scale(10) > 14;
    void open(BodyArea a) => showAppSheet<void>(context, (_) => _AreaSheet(area: a, byMuscle: by));
    final meters = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final a in BodyArea.values)
          MeterRow(
            label: a.label,
            value: area(a) / most,
            text: fmtNum(area(a), maxDecimals: 0),
            labelWidth: 74,
            textWidth: 22,
            onTap: () => open(a),
            semanticLabel: '${a.label}, ${fmtNum(area(a), maxDecimals: 0)} sets a week',
          ),
      ],
    );
    final body = SizedBox(
      height: 330,
      child: ClayBody(
        female: female,
        ch: 1.9,
        lit: {for (final e in by.entries) e.key: math.min(1, e.value / 14)},
        label: 'Your sets a week on the body',
        onPick: (m) => open(m.area),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle(
          'Sets a week, by muscle',
          sub: 'A set counts for each area it really works.',
          action: HowMark('volume'),
          bottom: Space.s,
        ),
        if (large) ...[
          body,
          meters,
        ] else
          LayoutBuilder(
            builder: (context, box) {
              final w = (box.maxWidth + Space.gutter) * 0.43;
              return Row(
                children: [
                  SizedBox(
                    width: w - Space.gutter,
                    height: 330,
                    child: OverflowBox(alignment: Alignment.centerRight, minWidth: w, maxWidth: w, child: body),
                  ),
                  Expanded(child: meters),
                ],
              );
            },
          ),
      ],
    );
  }
}

/// One body area up close: each of its muscles against the range that suits
/// most people, and the way to its exercises.
class _AreaSheet extends StatelessWidget {
  const _AreaSheet({required this.area, required this.byMuscle});
  final BodyArea area;
  final Map<Muscle, double> byMuscle;

  @override
  Widget build(BuildContext context) {
    const top = 25.0;
    return SheetBody(
      title: area.label,
      children: [
        Text(
          'Sets a week. The darker part, 10 to 20, suits most people who want to grow.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: Space.s),
        for (final m in areaMuscles[area]!)
          () {
            final v = byMuscle[m] ?? 0;
            return MeterRow(
              label: m.label,
              value: v / top,
              text: fmtNum(v, maxDecimals: v < 10 ? 1 : 0),
              band: (low: growthSetsLow / top, high: growthSetsHigh / top),
              labelWidth: 118,
              semanticLabel:
                  '${m.label}, ${fmtNum(v)} sets a week, ${switch (setsBand(v)) {
                    SetsBand.none => 'not trained',
                    SetsBand.low => 'under the usual range',
                    SetsBand.good => 'in the usual range',
                    SetsBand.high => 'over the usual range',
                  }}',
            );
          }(),
        const SizedBox(height: 18),
        FilledButton(
          onPressed: () {
            final router = GoRouter.of(context);
            Navigator.pop(context);
            router.push('/workout/area/${area.name}');
          },
          child: const Text('See its exercises'),
        ),
      ],
    );
  }
}

/// Weight lifted in each of the last 12 calendar weeks.
class _Volume extends ConsumerWidget {
  const _Volume();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = ref.watch(todayProvider), unit = ref.watch(currentSettingsProvider.select((s) => s.loadUnit));
    final monday = addDays(today, 1 - today.weekday), from = addDays(monday, -77);
    final s = ref.watch(progressProvider((from, today))).value;
    if (s == null) return const SizedBox.shrink();
    final kg = List.filled(12, 0.0), count = List.filled(12, 0);
    int weekOf(DateTime d) => (d.difference(from).inHours / 24).round() ~/ 7;
    for (final r in workingSets(s.sets)) {
      final v = volumeOf([r]);
      if (v.counted > 0) kg[weekOf(s.sessionDay(r.session))] += v.inUnit(unit);
    }
    for (final x in s.sessions) {
      count[weekOf(s.sessionDay(x.session))]++;
    }
    if (kg.every((v) => v == 0)) return const SizedBox.shrink();
    final before = kg[10];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle('Weight lifted each week'),
        ReadChart(
          kind: ChartKind.bars,
          points: [
            for (var i = 0; i < 12; i++)
              ChartPoint(addDays(from, 7 * i), kg[i] == 0 ? null : kg[i], note: _count(count[i], 'workout')),
          ],
          format: (v) => fmtNum(v, maxDecimals: 0),
          day: (d) => d == monday ? 'This week' : fmtDayMonth(d),
          value: fmtNum(kg[11], maxDecimals: 0),
          unit: unit,
          caption: before == 0
              ? 'This week so far'
              : 'This week so far. Last week ${fmtNum(before, maxDecimals: 0)} $unit',
        ),
      ],
    );
  }
}

/// Every workout as a chalk mark.
class _Marks extends StatelessWidget {
  const _Marks(this.all);
  final List<SessionSummary> all;

  @override
  Widget build(BuildContext context) {
    if (all.isEmpty) return const SizedBox.shrink();
    DateTime day(SessionSummary s) => localDayOfInstant(s.session.startedAt, s.session.utcOffsetMinutes);
    final first = all.map(day).reduce((a, b) => b.isBefore(a) ? b : a),
        last = all.map(day).reduce((a, b) => b.isAfter(a) ? b : a);
    return Pressable(
      onTap: () => context.push('/analytics/sources/workouts?from=${dayKey(first)}&to=${dayKey(last)}'),
      label: '${_count(all.length, 'workout')} since ${fmtDayMonth(first)}. Open the list',
      excludeChild: true,
      scale: 1,
      dim: 0.55,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionTitle('${_count(all.length, 'workout')} since ${fmtDayMonth(first)}'),
          const SizedBox(height: Space.s),
          // Past two hundred the marks say no more; the number does.
          Tally(math.min(all.length, 200)),
        ],
      ),
    );
  }
}

/// Planned days against finished workouts, while a plan is followed.
class _Adherence extends ConsumerWidget {
  const _Adherence(this.s);
  final ProgressSummary s;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final program = ref.watch(activeProgramProvider).value;
    if (program == null) return const SizedBox.shrink();
    final since = dayOf(program.row.createdAt.toLocal());
    final planned = plannedDays(from: s.fromDay, to: s.toDay, weekdays: program.plan.weekdays, since: since);
    final done = s.sessions.where((x) => x.session.programId == program.id).length;
    if (planned == 0) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle('Your plan', bottom: 10),
        BigNumber(
          value: '$done',
          unit: 'of $planned',
          caption: 'planned workouts done, ${program.name}',
        ),
        const SizedBox(height: Space.m),
        FillBar(value: done / planned),
      ],
    );
  }
}
