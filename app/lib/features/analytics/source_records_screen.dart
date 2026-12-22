import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/chalk.dart';
import '../../core/dates.dart';
import '../../core/format.dart';
import '../../core/widgets.dart';
import '../../domain/analytics.dart';
import '../../data/database.dart';
import '../../data/meal_repository.dart';
import '../../data/models.dart';
import '../../data/providers.dart';

/// The saved records behind an Analytics summary (handbook 6.3).
class SourceRecordsScreen extends ConsumerWidget {
  const SourceRecordsScreen({super.key, required this.kind, required this.from, required this.to});
  final String kind;
  final String from;
  final String to;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final progress = ref.watch(progressProvider((parseDayKey(from), parseDayKey(to))));
    final workouts = kind == 'workouts';
    final showEnergy = ref.watch(currentSettingsProvider).showEnergy;
    return AppPage(
      title: workouts ? 'Workouts' : 'Food log',
      back: true,
      children: [
        AsyncBody(
          value: progress,
          builder: (p) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PageTitle(
                workouts ? 'Workouts' : 'Food log',
                sub: '${fmtDayLong(p.fromDay)} to ${fmtDayLong(p.toDay)}',
              ),
              if (workouts) ..._workouts(context, p) else ..._meals(context, p, showEnergy),
            ],
          ),
        ),
      ],
    );
  }

  List<Widget> _workouts(BuildContext context, ProgressSummary p) => [
    if (p.sessions.isEmpty) Text('No workout was saved in this range.', style: Theme.of(context).textTheme.bodyLarge),
    for (final (i, s) in p.sessions.indexed)
      LineRow(
        title: s.session.name,
        sub: '${fmtDayShort(p.sessionDay(s.session))} · ${s.completedSets} sets',
        value: s.session.status == SessionStatus.finished ? null : s.session.status.label,
        chevron: true,
        last: i == p.sessions.length - 1,
        onTap: () => context.go('/workout/session/${s.session.id}'),
      ),
  ];

  List<Widget> _meals(BuildContext context, ProgressSummary p, bool showEnergy) {
    final byDay = <String, List<MealEntry>>{};
    for (final m in p.meals) {
      (byDay[m.day] ??= []).add(m);
    }
    final days = byDay.keys.toList()..sort((a, b) => b.compareTo(a));
    return [
      if (days.isEmpty) Text('No food was logged in this range.', style: Theme.of(context).textTheme.bodyLarge),
      for (final d in days) ...[
        SectionTitle(
          fmtDayLong(parseDayKey(d)),
          action: TextButton(onPressed: () => context.go('/meal?day=$d'), child: const Text('Open')),
        ),
        for (final (i, m) in byDay[d]!.indexed)
          LineRow(
            title: m.name,
            sub: [
              fmtWithUnit(m.amount, m.amountUnit, maxDecimals: 2),
              if (m.isEstimate) 'estimate',
              if (m.status != MealStatus.eaten) 'planned, not counted',
              m.source,
            ].join(' · '),
            value: !showEnergy
                ? null
                : m.input.eaten.energyKcal == null
                ? missingText
                : '${fmtNum(m.input.eaten.energyKcal, maxDecimals: 0)} kcal',
            last: i == byDay[d]!.length - 1,
          ),
      ],
    ];
  }
}
