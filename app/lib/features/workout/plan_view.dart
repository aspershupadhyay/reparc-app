import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../activity/activity_widgets.dart';
import '../../activity/track_screen.dart';
import '../../core/chalk.dart';
import '../../core/charts.dart';
import '../../core/icons.dart';
import '../../core/motion.dart';
import '../../core/palette.dart';
import '../../core/theme.dart';
import '../../core/tokens.dart';
import '../../data/models.dart';
import '../../data/program_repository.dart';
import '../../data/providers.dart';
import '../../data/workout_repository.dart';
import '../../domain/answers.dart';
import '../../domain/plates.dart';
import '../../domain/roadmap.dart';
import '../../domain/targets.dart';
import '../../domain/track.dart';
import '../../domain/week_plan.dart';
import '../analytics/insight_data.dart' show todayProvider;
import '../exercises/body3d/clay_body.dart';
import '../exercises/library/library.dart';
import '../exercises/lit.dart';
import 'next_up.dart';
import 'pick_bar.dart';
import 'plans.dart';
import 'session_clock.dart';
import 'start_workout.dart';

/// The page of an exercise that a plan names.
String exerciseRoute(String exerciseId) => switch (userRefId(exerciseId)) {
  final own? => '/workout/exercise/$own',
  null when exerciseId.startsWith(libraryPrefix) => '/workout/move/${exerciseId.substring(libraryPrefix.length)}',
  null => '/workout/guide/$exerciseId',
};

/// Plan view: the next workout with its main lift on the bar, the week, and
/// the other ways to train (handbook 4.1).
class PlanView extends ConsumerWidget {
  const PlanView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final programs = ref.watch(programsProvider);
    if (!programs.hasValue) return const SizedBox(height: 300);
    final program = ref.watch(activeProgramProvider).value;
    final run = ref.watch(liveActivityProvider).value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (run != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 20),
            child: LiveActivityCard(activity: run),
          ),
        if (program == null || program.plan.days.isEmpty) const _NoPlan() else ...[_Next(program), _Week(program)],
        const SectionTitle('Also here'),
        const SizedBox(height: 8),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final k in ActivityKind.values)
              QuietButton(label: k.label, onTap: () => startActivity(context, ref, k)),
            QuietButton(label: 'Plate calculator', onTap: () => context.push('/workout/calculator')),
            if (programs.value!.isNotEmpty) QuietButton(label: 'My plans', onTap: () => context.push('/workout/plans')),
            if (program != null) QuietButton(label: 'Empty workout', onTap: () => startWorkout(context, ref)),
          ],
        ),
      ],
    );
  }
}

/// The next day: its name, when, the main lift, and the one main button.
class _Next extends ConsumerWidget {
  const _Next(this.program);
  final SavedProgram program;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme, p = context.pal, soft = t.bodyLarge?.copyWith(color: p.inkSoft);
    final week = ref.watch(weekPlanProvider), live = ref.watch(liveSessionProvider).value;
    final index = week.next ?? 0, day = program.plan.days[index];
    final picks = ref.watch(dayPicksProvider((program.id, index))), main = mainPick(picks);
    final minutes = 'about ${day.minutes} minutes';
    final when = week.when;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(header: true, child: Text(day.name, style: t.displaySmall)),
        const SizedBox(height: 6),
        if (live != null)
          Row(
            children: [
              Text(live.status == SessionStatus.paused ? 'Paused at ' : 'Running for ', style: soft),
              SessionClock(sessionId: live.id, style: soft!.tabular),
            ],
          )
        else if (day.work.isEmpty)
          Text('This day has no exercises yet.', style: soft)
        else
          Text(when == null ? '${minutes[0].toUpperCase()}${minutes.substring(1)}' : '$when, $minutes', style: soft),
        if (main != null) _MainLift(main, day: day) else const SizedBox(height: 20),
        if (live != null)
          FilledButton(onPressed: () => context.push('/live/${live.id}'), child: const Text('Continue workout'))
        else if (day.work.isEmpty)
          FilledButton(
            onPressed: () => context.push('/workout/plan/${program.id}/day/$index'),
            child: const Text('Add exercises'),
          )
        else
          FilledButton(
            onPressed: () => startWorkout(context, ref, programId: program.id, programDay: index),
            child: const Text('Start workout'),
          ),
        const SizedBox(height: 14),
        for (final (i, x) in picks.where((x) => x != main).indexed)
          LineRow(
            title: x.item.name,
            value: x.value,
            last: i == picks.length - 2,
            onTap: () => context.push(exerciseRoute(x.item.exerciseId)),
          ),
      ],
    );
  }
}

/// The lift that leads the day, drawn as what to put on the bar.
class _MainLift extends ConsumerWidget {
  const _MainLift(this.pick, {required this.day});
  final DayPick pick;
  final PlanDay day;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final female = ref.watch(currentSettingsProvider.select((s) => s.profile.sex == Sex.female));
    final value = switch (pick) {
      DayPick(:final load?) => (plateText(load), pick.unit),
      DayPick(:final reps?) => ('$reps', 'reps'),
      DayPick(item: PlanItem(:final seconds?)) => ('$seconds', 'sec'),
      _ => null,
    };
    final large = MediaQuery.textScalerOf(context).scale(10) > 14;
    final name = Semantics(header: true, child: Text(pick.item.name, style: t.titleLarge));
    final number = value == null
        ? null
        : Text.rich(
            TextSpan(
              text: '${value.$1} ',
              children: [
                TextSpan(
                  text: value.$2,
                  style: t.bodyLarge?.weight(FontWeight.w500).copyWith(letterSpacing: 0),
                ),
              ],
            ),
            style: t.headlineSmall?.tabular,
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (pick.kind == LoadKind.none)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Bleed(
              child: SizedBox(
                height: 300,
                child: ClayBody(
                  female: female,
                  label: 'Muscles in this workout',
                  yaw: -0.5,
                  cy: 0.91,
                  ch: 1.92,
                  lit: litFor([for (final i in day.work) i.exerciseId], ref.watch(libraryProvider).value),
                ),
              ),
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.only(top: 14, bottom: 4),
            child: Pressable(
              onTap: () => context.push(exerciseRoute(pick.item.exerciseId)),
              label: '${pick.item.name}, ${pick.value}',
              scale: 0.985,
              child: Bleed(child: PickBar(pick)),
            ),
          ),
        if (large) ...[
          name,
          ?number,
        ] else
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(child: name),
              if (number != null) ...[const SizedBox(width: 12), number],
            ],
          ),
        const SizedBox(height: 4),
        Text(pick.why, style: t.bodySmall),
        const SizedBox(height: 18),
      ],
    );
  }
}

/// This week: what is done, what is today, and what is still to come.
class _Week extends ConsumerWidget {
  const _Week(this.program);
  final SavedProgram program;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final week = ref.watch(weekPlanProvider), today = ref.watch(todayProvider);
    final done = {for (final h in ref.watch(historyProvider).value ?? const <SessionSummary>[]) h.session.id: h};
    // Every day is done: the slots are already next week's, so the title is
    // too.
    final ahead = week.when?.startsWith('Next ') ?? false;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(ahead && week.done == 0 ? 'Next week' : 'This week'),
        for (final (i, s) in week.slots.indexed)
          () {
            final h = done[s.sessionId], day = s.planDay == null ? null : program.plan.days[s.planDay!];
            final now = s.weekday == today.weekday && !(ahead && !s.done);
            final n = day?.work.length ?? 0, min = h?.duration?.inMinutes;
            return LineRow(
              when: s.weekday == null ? 'Day ${i + 1}' : (now ? 'Today' : weekdayShort(s.weekday!)),
              title: h?.session.name ?? day?.name ?? '',
              value: s.done ? (min == null ? null : '$min min') : '$n exercise${n == 1 ? '' : 's'}',
              trail: s.done ? const _Tick() : null,
              strong: now,
              last: i == week.slots.length - 1,
              semanticLabel: s.done ? '${h?.session.name}, done${min == null ? '' : ', $min minutes'}' : null,
              onTap: () =>
                  s.done ? context.push('/workout/session/${s.sessionId}') : showDaySheet(context, program, s.planDay!),
            );
          }(),
      ],
    );
  }
}

/// The check on a finished day. It draws itself the first time it is seen.
class _Tick extends StatelessWidget {
  const _Tick();

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: motionOf(context, const Duration(milliseconds: 420)),
    curve: Motion.glide,
    builder: (_, v, _) => AppIcon(AppGlyph.check, size: 20, part: v),
  );
}

/// No plan is followed: pick a goal, or train without one.
class _NoPlan extends ConsumerWidget {
  const _NoPlan();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme, p = context.pal, live = ref.watch(liveSessionProvider).value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(header: true, child: Text('No plan yet', style: t.displaySmall)),
        const SizedBox(height: 6),
        Text('Start empty, or pick a goal below for a full week.', style: t.bodyLarge?.copyWith(color: p.inkSoft)),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: () => live == null ? startWorkout(context, ref) : context.push('/live/${live.id}'),
          child: Text(live == null ? 'Start workout' : 'Continue workout'),
        ),
        const SizedBox(height: 14),
        for (final g in goalOrder)
          LineRow(
            title: goalAnswer(g).title,
            sub: g.summary,
            chevron: true,
            onTap: () => context.push('/workout/plan/new?goal=${g.name}'),
          ),
        LineRow(
          title: 'Make my own',
          sub: 'An empty plan. You add the days and exercises.',
          chevron: true,
          last: true,
          onTap: () => makeOwnPlan(context, ref),
        ),
      ],
    );
  }
}
