import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/chalk.dart';
import '../../../core/charts.dart';
import '../../../core/dates.dart';
import '../../../core/format.dart';
import '../../../core/palette.dart';
import '../../../core/theme.dart';
import '../../../core/tokens.dart';
import '../../../data/analytics_repository.dart';
import '../../../data/providers.dart';
import '../../../domain/findings.dart';
import '../../../domain/heart.dart';
import '../../../domain/readiness.dart';
import '../../../health/health_service.dart';
import '../analytics_screen.dart';
import '../check_in_sheet.dart';
import '../insight_data.dart';
import '../parts.dart';

/// Today: should I train hard, what this week looks like, and what changed.
class TodayView extends ConsumerWidget {
  const TodayView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = ref.watch(readinessProvider).value;
    final today = ref.watch(todayProvider);
    final checked = (ref.watch(checkInsProvider).value ?? const []).where((c) => c.day == today).lastOrNull;
    final health = ref.watch(currentSettingsProvider.select((s) => s.health));
    final connected = HealthFeature.values.any((f) => f.isRecovery && health.contains(f.name));
    final failed = ref.watch(recoveryProvider(recoveryDays)).value?.failed ?? false;
    final p = context.pal;
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (r == null) const SizedBox(height: 96) else ReadinessBlock(r),
        if (checked == null) ...[
          const SizedBox(height: 22),
          FilledButton(onPressed: () => showCheckIn(context), child: const Text('Check in')),
        ],
        if (r != null && r.signals.isNotEmpty) ...[
          const SizedBox(height: Space.xl),
          for (final s in r.signals)
            SignalRow(
              s,
              onTap: () => switch (s.kind) {
                SignalKind.feeling => showCheckIn(context, now: checked),
                SignalKind.sleep => ref.read(analyticsViewProvider.notifier).show(InsightView.sleep),
                SignalKind.load => ref.read(analyticsViewProvider.notifier).show(InsightView.training),
                _ => ref.read(analyticsViewProvider.notifier).show(InsightView.heart),
              },
            ),
        ],
        if (failed)
          Padding(
            padding: const EdgeInsets.only(top: Space.m),
            child: Text(
              '${ref.watch(healthSourceProvider).platformName} did not answer. Your own records still show.',
              style: t.bodySmall?.copyWith(color: p.warning),
            ),
          ),
        if (!connected)
          LineRow(
            title: 'Add sleep and heart rate',
            sub: 'From a watch or ring, through ${ref.watch(healthSourceProvider).platformName}',
            chevron: true,
            last: true,
            onTap: () => context.push('/me/health'),
          ),
        const HowLink('readiness'),
        const _Week(),
        const _Findings(),
      ],
    );
  }
}

/// The advice for today in one sentence, and why.
class ReadinessBlock extends StatelessWidget {
  const ReadinessBlock(this.r, {super.key});
  final Readiness r;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Headline(r.verdict.title, sub: r.advice),
  );
}

/// One signal: its value, and where it sits in the person's own normal.
class SignalRow extends StatelessWidget {
  const SignalRow(this.s, {super.key, this.onTap});
  final Signal s;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final p = context.pal;
    final care = s.state == SignalState.low, learning = s.state == SignalState.learning;
    return Pressable(
      onTap: onTap,
      label: '${s.kind.label}: ${s.value}. ${s.detail}${care ? '. Outside your normal' : ''}',
      excludeChild: true,
      scale: 1,
      dim: 0.5,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Expanded(child: Text(s.kind.label, style: t.bodyLarge)),
                const SizedBox(width: Space.m),
                Text(s.value, style: t.titleMedium?.tabular.copyWith(color: learning ? p.inkSoft : p.ink)),
              ],
            ),
            const SizedBox(height: Space.xs),
            if (s.hasBand)
              BandTrack(at: s.at!, low: s.low!, high: s.high!, min: s.min!, max: s.max!, care: care)
            else if (s.need > 0)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: FillBar(value: s.have / s.need, color: p.bar),
              ),
            const SizedBox(height: Space.xs),
            Text(s.detail, style: t.bodySmall?.copyWith(color: care ? p.warning : p.inkSoft)),
          ],
        ),
      ),
    );
  }
}

/// The last seven days in three numbers.
class _Week extends ConsumerWidget {
  const _Week();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = ref.watch(todayProvider), from = addDays(today, -6);
    final work = [
      for (final w in ref.watch(workProvider(35)).value ?? const <WorkDone>[])
        if (!w.day.isBefore(from)) w,
    ];
    final heart = ref.watch(heartProvider(7)).value;
    final minutes = heart?.minutesIn(from, today).equivalent ?? 0;
    final goal = weeklyMinutesGoal(ref.watch(currentSettingsProvider.select((s) => s.profile.ageYears)));
    final strength = {
      for (final w in work)
        if (w.isLift) w.day,
    }.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle('Last 7 days', action: HowMark('minutes'), bottom: Space.s),
        FactRow([
          Fact('${work.length}', work.length == 1 ? 'workout' : 'workouts'),
          Fact('$strength', 'strength ${strength == 1 ? 'day' : 'days'} of $weeklyStrengthDays'),
          Fact(fmtNum(minutes, maxDecimals: 0), 'active min of ${goal.round()}'),
        ]),
      ],
    );
  }
}

class _Findings extends ConsumerWidget {
  const _Findings();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = (ref.watch(findingsProvider).value ?? const <Finding>[]).take(5).toList();
    if (list.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle('What changed'),
        for (final (i, f) in list.indexed)
          LineRow(
            title: f.text,
            sub: f.basis,
            last: i == list.length - 1,
            chevron: true,
            onTap: f.view == InsightView.today ? null : () => ref.read(analyticsViewProvider.notifier).show(f.view),
          ),
      ],
    );
  }
}
