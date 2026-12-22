import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../ai/ai_controller.dart';
import '../../core/chalk.dart';
import '../../core/charts.dart';
import '../../core/dates.dart';
import '../../core/format.dart';
import '../../core/icons.dart';
import '../../core/palette.dart';
import '../../core/spark.dart';
import '../../core/theme.dart';
import '../../core/tokens.dart';
import '../../data/meal_repository.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../data/workout_repository.dart' show SessionSummary;
import '../../domain/nutrition.dart';
import '../../domain/plates.dart';
import '../../domain/streak.dart';
import '../../domain/week_plan.dart';
import '../../health/health_service.dart';
import '../../health/live_steps.dart';
import '../../updates/update_controller.dart';
import '../analytics/insight_data.dart';
import '../me/body_screen.dart';
import '../meal/dish.dart';
import '../meal/dish_foods.dart';
import '../workout/next_up.dart';
import '../workout/session_clock.dart';
import '../workout/start_workout.dart';
import 'week_bar.dart';

/// Workouts saved while Home was out of sight: their plates slide on when it
/// comes back.
final freshWorkoutProvider = NotifierProvider<FreshWorkout, String?>(FreshWorkout.new);

class FreshWorkout extends Notifier<String?> {
  @override
  String? build() => null;
  void saved(String sessionId) => state = sessionId;
  void seen() => state = null;
}

/// Setup opens over Home once, so Home is there when it slides away.
final setupOpenProvider = NotifierProvider<SetupOpen, bool>(SetupOpen.new);

class SetupOpen extends Notifier<bool> {
  @override
  bool build() => false;

  Future<void> open(BuildContext context) async {
    if (state) return;
    state = true;
    await context.push('/welcome');
    if (ref.mounted) state = false;
  }
}

/// Home answers three questions, in this order (handbook 3.2):
/// 1. How is my week going? A bar with a plate for each workout.
/// 2. What do I do now? One main button.
/// 3. How are food, steps, and weight today? Three lines that open more.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.pal, t = Theme.of(context).textTheme;
    final today = ref.watch(todayProvider);
    final settings = ref.watch(currentSettingsProvider);
    final program = ref.watch(activeProgramProvider).value;
    final live = ref.watch(liveSessionProvider).value;

    // A new user goes to setup first, not to an empty Home (owner request,
    // 2026-11-09). Only when nothing is logged yet, so an update never sends
    // an existing user there. Skip in setup counts as done.
    final history = ref.watch(historyProvider);
    if (ref.watch(settingsProvider).hasValue &&
        !settings.onboarded &&
        history.hasValue &&
        history.value!.isEmpty &&
        program == null &&
        live == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) ref.read(setupOpenProvider.notifier).open(context);
      });
    }

    final week = ref.watch(weekPlanProvider);
    final planned = week.planned;
    final streak = weeklyStreak(
      [for (final h in history.value ?? const <SessionSummary>[]) h.session.startedAt.toLocal()],
      today: today,
      target: streakTarget(planned == 0 ? null : (program?.plan.weekdays.length ?? planned)),
    );
    final fresh = ref.watch(freshWorkoutProvider);
    final slots = week.slots;

    return AppPage(
      title: 'Home',
      top: -14,
      children: [
        Text(fmtDate(today), style: t.bodyMedium?.copyWith(color: p.inkSoft)),
        const SizedBox(height: 14),
        Bleed(
          child: WeekBar([
            for (final s in slots)
              WeekPlate(
                s.weekday == null ? '' : (s.weekday == today.weekday ? 'Today' : weekdayShort(s.weekday!)),
                done: s.done,
                now: s.weekday == today.weekday,
                fresh: s.sessionId != null && s.sessionId == fresh,
              ),
            // Without a plan: what is done, and room for one more.
            if (planned == 0) const WeekPlate('', done: false),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(0, 14, 0, 18),
          child: _Under(done: week.done, planned: planned, weeks: streak),
        ),
        const _Next(),
        const _Notice(),
        const SizedBox(height: 30),
        const _FoodStat(),
        const _StepStat(),
        const _WeightStat(),
      ],
    );
  }
}

/// "2 of 4 this week" and the weeks in a row, as chalk marks.
class _Under extends StatelessWidget {
  const _Under({required this.done, required this.planned, required this.weeks});
  final int done, planned, weeks;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme, p = context.pal;
    final small = MediaQuery.sizeOf(context).width < 366 || MediaQuery.textScalerOf(context).scale(1) > 1.3;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 30),
      child: Row(
        children: [
          Expanded(
            child: Text(
              planned > 0 && done <= planned
                  ? '$done of $planned this week'
                  : '$done workout${done == 1 ? '' : 's'} this week',
              style: t.titleMedium,
            ),
          ),
          if (weeks > 1) ...[
            Text('$weeks weeks in a row', style: t.bodySmall),
            if (!small) ...[
              const SizedBox(width: 10),
              ExcludeSemantics(child: Tally(weeks.clamp(0, 15), height: 22, color: p.ink)),
            ],
          ],
        ],
      ),
    );
  }
}

/// The next workout and the one main button.
class _Next extends ConsumerWidget {
  const _Next();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme, p = context.pal;
    final live = ref.watch(liveSessionProvider).value;
    final program = ref.watch(activeProgramProvider).value;
    final week = ref.watch(weekPlanProvider);
    final day = program == null || week.next == null ? null : program.plan.days[week.next!];
    final soft = t.bodyLarge?.copyWith(color: p.inkSoft);

    if (live != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(live.name, style: t.displaySmall),
          const SizedBox(height: 6),
          Row(
            children: [
              Text(live.status == SessionStatus.paused ? 'Paused at ' : 'Running for ', style: soft),
              SessionClock(sessionId: live.id, style: soft!.tabular),
            ],
          ),
          const SizedBox(height: 20),
          FilledButton(onPressed: () => context.push('/live/${live.id}'), child: const Text('Continue workout')),
        ],
      );
    }
    if (day == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('No plan yet', style: t.displaySmall),
          const SizedBox(height: 6),
          Text('Choose one, or start empty and add exercises as you go.', style: soft),
          const SizedBox(height: 20),
          FilledButton(onPressed: () => startWorkout(context, ref), child: const Text('Start workout')),
          const SizedBox(height: 10),
          QuietButton(label: 'Choose a plan', expand: true, onTap: () => context.push('/workout/plan/new')),
        ],
      );
    }
    final main = mainPick(ref.watch(dayPicksProvider((program!.id, week.next!))));
    final when = week.when ?? 'Next in your plan';
    final lift = main == null
        ? ''
        : ' ${main.item.name} first${main.load == null ? '' : ', ${plateText(main.load!)}\u00a0${main.unit}'}.';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(week.finished ? 'The week is done' : day.name, style: t.displaySmall),
        const SizedBox(height: 6),
        Text(
          week.finished
              ? '${day.name} comes ${when[0].toLowerCase()}${when.substring(1)}.'
              : '$when, ${day.minutes} min.$lift',
          style: soft,
        ),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: () => startWorkout(context, ref, programId: program.id, programDay: week.next),
          child: Text(week.today && !week.finished ? 'Start workout' : 'Start it now'),
        ),
      ],
    );
  }
}

/// One line for one thing that needs the user: a new version, a plan to
/// review, or where the records are kept. Never more than one at a time.
class _Notice extends ConsumerWidget {
  const _Notice();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(currentSettingsProvider);
    final update = ref.watch(availableUpdateProvider);
    final plans = ref.watch(pendingProposalsProvider).value ?? const [];
    final repo = ref.read(settingsRepoProvider);
    final (String text, String sub, VoidCallback open, VoidCallback? hide)? line;
    if (update != null && settings.updatesDismissed != update.version) {
      line = (
        'Version ${update.version} is out',
        'See what changed',
        () => context.push('/me/updates'),
        () => unawaited(repo.setUpdatesDismissed(update.version)),
      );
    } else if (plans.isNotEmpty) {
      final f = plans.first;
      line = (
        plans.length == 1
            ? '${f.client} sent a ${f.kind == ProposalKind.workoutPlan ? 'workout' : 'meal'} plan'
            : '${plans.length} plans to review',
        'Nothing changes until you say yes',
        () => context.push(plans.length == 1 ? '/me/ai/proposal/${f.id}' : '/me/ai'),
        null,
      );
    } else if (ref.watch(settingsProvider).hasValue &&
        !settings.storageNoticeSeen &&
        (ref.watch(historyProvider).value?.isNotEmpty ?? false)) {
      line = (
        'Your records are on this phone only',
        'Make a backup',
        () => context.push('/me/backup'),
        () => unawaited(repo.setStorageNoticeSeen()),
      );
    } else {
      line = null;
    }
    if (line == null) return const SizedBox.shrink();
    final p = context.pal, t = Theme.of(context).textTheme;
    final (text, sub, open, hide) = line;
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: DecoratedBox(
        decoration: BoxDecoration(color: p.surfaceAlt, borderRadius: Radii.medium),
        child: Row(
          children: [
            Expanded(
              child: Pressable(
                onTap: open,
                dim: 0.6,
                scale: 1,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(text, style: t.titleSmall),
                      Text(sub, style: t.bodySmall),
                    ],
                  ),
                ),
              ),
            ),
            if (hide != null)
              IconButton(
                tooltip: 'Hide',
                onPressed: hide,
                icon: AppIcon(AppGlyph.close, size: 20, color: p.inkSoft),
              )
            else
              Padding(
                padding: const EdgeInsets.only(right: 14),
                child: AppIcon(AppGlyph.next, size: 20, color: p.inkSoft),
              ),
          ],
        ),
      ),
    );
  }
}

/// A picture, a number, and one line under it. The whole line opens more.
class _Stat extends StatelessWidget {
  const _Stat({
    required this.picture,
    required this.line,
    required this.onTap,
    this.number,
    this.unit,
    this.title,
    this.last = false,
  });
  final Widget picture;
  final String? number, unit;

  /// Shown in place of the number while there is none.
  final String? title;
  final String line;
  final VoidCallback onTap;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final p = context.pal, t = Theme.of(context).textTheme;
    return Pressable(
      onTap: onTap,
      scale: 1,
      dim: 0.6,
      child: Container(
        constraints: const BoxConstraints(minHeight: 92),
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: last
            ? null
            : BoxDecoration(
                border: Border(bottom: BorderSide(color: p.line)),
              ),
        child: Row(
          children: [
            picture,
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (number == null)
                    Text(title!, style: t.titleMedium)
                  else
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(text: '$number ', style: t.headlineSmall?.tabular),
                          TextSpan(
                            text: unit,
                            style: t.bodyLarge?.weight(FontWeight.w500).copyWith(color: p.inkSoft),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 3),
                  Text(line, style: t.bodySmall),
                  const SizedBox(height: 3),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Today's plate, and what is left of the day's target.
class _FoodStat extends ConsumerWidget {
  const _FoodStat();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(currentSettingsProvider);
    final day = dayKey(ref.watch(todayProvider));
    final entries = ref.watch(mealDayProvider(day)).value ?? const [];
    final totals = totalsOf(entries.map((e) => e.input));
    final targets = {for (final x in settings.targets) x.nutrient: x.amount};
    final kcal = totals.of(Nutrient.energy).value, protein = totals.of(Nutrient.protein).value;
    final kcalGoal = settings.showEnergy ? targets[Nutrient.energy] : null, proteinGoal = targets[Nutrient.protein];
    final eaten = entries.where((e) => e.status == MealStatus.eaten).length;
    String n(double? v) => fmtNum(v ?? 0, maxDecimals: 0);

    final fill = kcalGoal != null
        ? (kcal ?? 0) / kcalGoal
        : (proteinGoal != null && proteinGoal > 0 ? (protein ?? 0) / proteinGoal : 0.0);
    final picture = DishPicture(foods: dishFoods(entries), fill: fill);
    void open() => context.go('/meal');

    if (kcalGoal != null) {
      final left = kcalGoal - (kcal ?? 0);
      return _Stat(
        picture: picture,
        number: n(left.abs()),
        unit: 'kcal ${left < 0 ? 'over' : 'left'}',
        line: proteinGoal == null ? _foods(eaten) : 'Protein ${n(protein)} of ${n(proteinGoal)} g',
        onTap: open,
      );
    }
    return _Stat(
      picture: picture,
      number: n(protein),
      unit: proteinGoal == null ? 'g protein' : 'of ${n(proteinGoal)} g protein',
      line: _foods(eaten),
      onTap: open,
    );
  }

  static String _foods(int n) => n == 0 ? 'Nothing logged yet' : '$n food${n == 1 ? '' : 's'} today';
}

/// Steps from the phone's health store. Missing days are left out of the
/// average; they are never zero.
class _StepStat extends ConsumerWidget {
  const _StepStat();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final on = ref.watch(currentSettingsProvider.select((s) => s.health.contains(HealthFeature.steps.name)));
    if (!on) {
      return _Stat(
        picture: const Spark.none(),
        title: 'Steps',
        line: 'Turn on Health to see them',
        onTap: () => context.push('/me/health'),
      );
    }
    // Steps count up live while the phone's sensor runs (Live steps).
    final live = ref.watch(liveStepsProvider);
    final stored = ref.watch(weekStepsProvider).value ?? const <double>[];
    final now = live.steps;
    final days = [...stored.take(stored.isEmpty ? 0 : stored.length - 1), ?(now?.toDouble() ?? stored.lastOrNull)];
    if (days.isEmpty) {
      return _Stat(
        picture: const Spark.none(),
        title: 'Steps',
        line: 'No steps yet today',
        onTap: () => context.push('/trend/steps'),
      );
    }
    final mean = days.reduce((a, b) => a + b) / days.length;
    return _Stat(
      picture: Spark.bars(days),
      number: fmtNum(days.last, maxDecimals: 0),
      unit: 'steps',
      line: live.held ? 'Paused while you are in a vehicle' : '${fmtNum(mean, maxDecimals: 0)} a day this week',
      onTap: () => context.push('/trend/steps'),
    );
  }
}

/// The last seven days with steps, oldest first. Today is always the last.
final weekStepsProvider = FutureProvider.autoDispose<List<double>>((ref) async {
  final today = ref.watch(todayProvider);
  try {
    final m = await ref.watch(healthSourceProvider).dailySteps(addDays(today, -6), today);
    if (m.isEmpty) return const [];
    return [
      for (var i = 6; i > 0; i--) ?m[dayKey(addDays(today, -i))]?.toDouble(),
      (m[dayKey(today)] ?? 0).toDouble(),
    ];
  } catch (_) {
    return const [];
  }
});

class _WeightStat extends ConsumerWidget {
  const _WeightStat();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unit = ref.watch(currentSettingsProvider.select((s) => s.loadUnit));
    final kg = ref.watch(weightByDayProvider(90)).value ?? const <DateTime, double>{};
    final from = addDays(ref.watch(todayProvider), -29);
    double own(double v) => unit == Units.lb ? v / 0.45359237 : v;
    if (kg.isEmpty) {
      return _Stat(
        picture: const Spark.none(),
        title: 'Body weight',
        line: 'Not logged yet',
        last: true,
        onTap: () => showWeightSheet(context, ref),
      );
    }
    final all = [for (final v in kg.values) own(v)];
    final month = [
      for (final e in kg.entries)
        if (!e.key.isBefore(from)) own(e.value),
    ];
    final change = month.length > 1 ? month.last - month.first : 0.0;
    final lastDays = all.length > 14 ? all.sublist(all.length - 14) : all;
    // Each point is the mean of the readings beside it, so one odd morning
    // does not look like a change.
    final smooth = [
      for (var i = 0; i < lastDays.length; i++)
        () {
          final near = lastDays.sublist(i < 2 ? 0 : i - 2, (i + 3).clamp(0, lastDays.length));
          return near.reduce((a, b) => a + b) / near.length;
        }(),
    ];
    return _Stat(
      picture: all.length > 1 ? Spark.line(smooth) : const Spark.none(),
      number: fmtNum(all.last, maxDecimals: 1),
      unit: unit,
      line: all.length < 2 || month.length < 2
          ? 'Log it weekly to see a line'
          : change.abs() < (unit == Units.lb ? 0.6 : 0.3)
          ? 'Steady for 30 days'
          : '${change > 0 ? 'Up' : 'Down'} ${fmtNum(change.abs(), maxDecimals: 1)} $unit in 30 days',
      last: true,
      onTap: () => showWeightSheet(context, ref),
    );
  }
}
