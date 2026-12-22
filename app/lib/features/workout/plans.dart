import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/chalk.dart';
import '../../core/icons.dart';
import '../../core/palette.dart';
import '../../core/widgets.dart';
import '../../data/program_repository.dart';
import '../../data/providers.dart';
import '../../domain/answers.dart';
import '../../domain/roadmap.dart';
import '../../domain/week_plan.dart';
import 'next_up.dart';
import 'start_workout.dart';
import 'weekday_tiles.dart';

String _exercises(int n) => '$n exercise${n == 1 ? '' : 's'}';

/// What a plan day holds, and the way to do it now (from the Workout tab's
/// week).
Future<void> showDaySheet(BuildContext context, SavedProgram program, int index) => showAppSheet<void>(
  context,
  (_) => _DaySheet(programId: program.id, index: index),
);

class _DaySheet extends ConsumerWidget {
  const _DaySheet({required this.programId, required this.index});
  final String programId;
  final int index;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final program = ref.watch(programProvider(programId)).value;
    if (program == null || index >= program.plan.days.length) return const SizedBox(height: 200);
    final d = program.plan.days[index], wd = program.plan.weekdays.elementAtOrNull(index);
    final picks = ref.watch(dayPicksProvider((programId, index)));
    final live = ref.watch(liveSessionProvider).value;
    final t = Theme.of(context).textTheme;
    final router = GoRouter.of(context);
    return SheetBody(
      children: [
        Semantics(header: true, child: Text(d.name, style: t.titleLarge)),
        Text(
          d.work.isEmpty
              ? 'No exercises yet'
              : '${wd == null ? 'About' : '${weekdayNames[(wd - 1) % 7]}, about'} ${d.minutes} minutes',
          style: t.bodySmall,
        ),
        const SizedBox(height: 8),
        for (final (i, x) in picks.indexed) LineRow(title: x.item.name, value: x.value, last: i == picks.length - 1),
        const SizedBox(height: 18),
        if (d.work.isNotEmpty) ...[
          FilledButton(
            onPressed: () {
              final outer = Navigator.of(context, rootNavigator: true).context;
              Navigator.pop(context);
              startWorkout(outer, ref, programId: programId, programDay: index);
            },
            child: Text(live == null ? 'Do this one now' : 'Continue workout'),
          ),
          const SizedBox(height: 10),
        ],
        QuietButton(
          label: 'Change this day',
          expand: true,
          onTap: () {
            Navigator.pop(context);
            router.push('/workout/plan/$programId/day/$index');
          },
        ),
      ],
    );
  }
}

/// Every saved plan. One of them can be followed.
class PlansScreen extends ConsumerWidget {
  const PlansScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plans = ref.watch(programsProvider).value ?? const <SavedProgram>[];
    return AppPage(
      title: 'My plans',
      back: true,
      children: [
        const PageTitle('My plans', sub: 'Home and Workout use the one you follow.'),
        const SizedBox(height: 14),
        for (final (i, p) in plans.indexed)
          LineRow(
            title: p.name,
            sub: '${p.plan.days.length} day${p.plan.days.length == 1 ? '' : 's'} a week',
            value: p.followed ? 'Following' : null,
            strong: p.followed,
            chevron: true,
            last: i == plans.length - 1,
            onTap: () => context.push('/workout/plan/${p.id}'),
          ),
        const SizedBox(height: 24),
        QuietButton(label: 'New plan', glyph: AppGlyph.plus, expand: true, onTap: () => newPlan(context, ref)),
      ],
    );
  }
}

/// Asks how to make a plan: with the builder, or an empty one.
Future<void> newPlan(BuildContext context, WidgetRef ref) async {
  final choice = await showAppSheet<String>(
    context,
    (context) => SheetBody(
      title: 'New plan',
      children: [
        LineRow(
          title: 'Build one for my goal',
          sub: 'Pick a goal, your days, and where you train',
          chevron: true,
          onTap: () => Navigator.pop(context, 'build'),
        ),
        LineRow(
          title: 'Make my own',
          sub: 'An empty plan. You add the days and exercises',
          chevron: true,
          last: true,
          onTap: () => Navigator.pop(context, 'own'),
        ),
      ],
    ),
  );
  if (!context.mounted) return;
  if (choice == 'build') {
    await context.push('/workout/plan/new');
  } else if (choice == 'own') {
    await makeOwnPlan(context, ref);
  }
}

/// Creates an empty plan with one day and opens it.
Future<void> makeOwnPlan(BuildContext context, WidgetRef ref) async {
  final name = await promptText(context, title: 'New plan', label: 'Plan name', confirmLabel: 'Create');
  if (name == null || !context.mounted) return;
  final id = await guardedWrite(
    context,
    () => ref.read(programRepoProvider).create(ProgramPlan(days: [emptyDay(1)]), name: name),
  );
  if (id != null && context.mounted) await context.push('/workout/plan/$id');
}

/// One plan: its days, when they come, and what shows on them.
class PlanScreen extends ConsumerWidget {
  const PlanScreen({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(programProvider(id)), prog = value.value;
    final t = Theme.of(context).textTheme, p = context.pal, repo = ref.read(programRepoProvider);
    if (value.hasValue && prog == null) {
      return const AppPage(title: 'Plan', back: true, children: [PageTitle('This plan was deleted')]);
    }
    if (prog == null) return const AppPage(title: 'Plan', back: true, children: []);
    final plan = prog.plan;
    Future<void> save(ProgramPlan next) => guardedWrite(context, () => repo.save(id, next));
    return AppPage(
      title: prog.name,
      back: true,
      actions: [_PlanMenu(prog)],
      children: [
        PageTitle(prog.name, sub: _aboutWithoutName(plan.about, prog.name) ?? 'Your own plan'),
        if (!prog.followed) ...[
          const SizedBox(height: 20),
          FilledButton(
            onPressed: () => guardedWrite(context, () => repo.follow(id), success: 'You now follow ${prog.name}'),
            child: const Text('Follow this plan'),
          ),
        ],
        const SizedBox(height: 14),
        for (final (i, d) in plan.days.indexed)
          LineRow(
            when: i < plan.weekdays.length ? weekdayShort((plan.weekdays[i] - 1) % 7 + 1) : 'Day ${i + 1}',
            title: d.name,
            sub: d.work.isEmpty ? 'No exercises yet' : '${_exercises(d.work.length)}, about ${d.minutes} min',
            value: prog.followed && i == prog.nextDay ? 'Next' : null,
            strong: prog.followed && i == prog.nextDay,
            chevron: true,
            last: i == plan.days.length - 1,
            onTap: () => context.push('/workout/plan/$id/day/$i'),
          ),
        if (plan.days.length < 7) ...[
          const SizedBox(height: 14),
          Align(
            alignment: Alignment.centerLeft,
            child: QuietButton(
              label: 'Add a day',
              glyph: AppGlyph.plus,
              onTap: () async {
                final days = [...plan.days, emptyDay(plan.days.length + 1)];
                final ok = await guardedWrite(context, () async {
                  await repo.save(id, plan.copyWith(days: days));
                  return true;
                });
                if (ok == true && context.mounted) await context.push('/workout/plan/$id/day/${days.length - 1}');
              },
            ),
          ),
        ],
        SectionTitle('Training days', sub: '${plan.days.length} a week, one for each plan day.', bottom: 14),
        _TrainingDays(
          key: ValueKey((plan.weekdays.join(','), plan.days.length)),
          saved: plan.weekdays,
          needed: plan.days.length,
          onSave: (days) => save(plan.copyWith(weekdays: days)),
        ),
        const SectionTitle('Show on each day'),
        SwitchRow(
          title: 'Warm-up',
          value: plan.showWarmup,
          onChanged: (v) => save(plan.copyWith(showWarmup: v)),
        ),
        SwitchRow(
          title: 'Cool-down stretches',
          value: plan.showCooldown,
          onChanged: (v) => save(plan.copyWith(showCooldown: v)),
        ),
        SwitchRow(
          title: 'How to progress',
          value: plan.showNotes,
          last: true,
          onChanged: (v) => save(plan.copyWith(showNotes: v)),
        ),
        if (plan.showNotes && plan.progression.isNotEmpty) ...[
          const SectionTitle('How to progress'),
          Text(plan.progression, style: t.bodyLarge),
          if (plan.deload.isNotEmpty) ...[const SizedBox(height: 10), Text(plan.deload, style: t.bodyLarge)],
        ],
        const SizedBox(height: 34),
        Text(
          'General training guidance for healthy adults, not medical advice. Stop if you feel sharp pain.',
          style: t.bodySmall?.copyWith(color: p.inkSoft),
        ),
      ],
    );
  }
}

class _PlanMenu extends ConsumerWidget {
  const _PlanMenu(this.prog);
  final SavedProgram prog;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(programRepoProvider), id = prog.id;
    return PopupMenuButton<String>(
      tooltip: 'Plan options',
      icon: const Icon(LucideIcons.ellipsis),
      onSelected: (v) async {
        switch (v) {
          case 'rename':
            final name = await promptText(context, title: 'Rename plan', label: 'Plan name', initial: prog.name);
            if (name != null && context.mounted) await guardedWrite(context, () => repo.rename(id, name));
          case 'next':
            final i = await showAppSheet<int>(
              context,
              (context) => SheetBody(
                title: 'Next day to train',
                children: [
                  for (final (i, d) in prog.plan.days.indexed)
                    PickRow(
                      title: d.name,
                      on: i == prog.nextDay,
                      last: i == prog.plan.days.length - 1,
                      onTap: () => Navigator.pop(context, i),
                    ),
                ],
              ),
            );
            if (i != null && context.mounted) await guardedWrite(context, () => repo.setNextDay(id, i));
          case 'copy':
            final newId = await guardedWrite(context, () => repo.copy(id), success: 'Plan copied');
            if (newId != null && context.mounted) context.pushReplacement('/workout/plan/$newId');
          case 'stop':
            await guardedWrite(context, () => repo.stop(id), success: 'You no longer follow this plan');
          case 'delete':
            final ok = await confirmAction(
              context,
              title: 'Delete this plan?',
              body: prog.followed
                  ? 'You follow this plan. After you delete it, you follow no plan. Saved workouts do not change.'
                  : 'Saved workouts that used this plan do not change.',
              confirmLabel: 'Delete',
              destructive: true,
            );
            if (!ok || !context.mounted) return;
            context.pop();
            await repo.delete(id);
        }
      },
      itemBuilder: (_) => [
        const PopupMenuItem(value: 'rename', child: Text('Rename')),
        if (prog.followed && prog.plan.days.length > 1)
          const PopupMenuItem(value: 'next', child: Text('Choose the next day')),
        const PopupMenuItem(value: 'copy', child: Text('Copy plan')),
        if (prog.followed) const PopupMenuItem(value: 'stop', child: Text('Stop following')),
        const PopupMenuItem(value: 'delete', child: Text('Delete plan')),
      ],
    );
  }
}

/// The plan's summary without the words its name already says, so the page
/// does not read "Aesthetic · Beginner / Aesthetic · Beginner · Full gym".
String? _aboutWithoutName(String? about, String name) {
  if (about == null || about.isEmpty) return null;
  if (!about.startsWith(name)) return about.split(' · ').join(', ');
  final rest = about.substring(name.length).replaceFirst(RegExp(r'^\s*·\s*'), '').trim();
  return rest.isEmpty ? null : rest.split(' · ').join(', ');
}

/// Weekday picker. Changes are kept here until the number of days matches
/// the plan, then saved, so the plan never has fewer days than it needs.
class _TrainingDays extends StatefulWidget {
  const _TrainingDays({super.key, required this.saved, required this.needed, required this.onSave});
  final List<int> saved;
  final int needed;
  final ValueChanged<List<int>> onSave;

  @override
  State<_TrainingDays> createState() => _TrainingDaysState();
}

class _TrainingDaysState extends State<_TrainingDays> {
  late Set<int> _picked = {...widget.saved};

  @override
  Widget build(BuildContext context) {
    final diff = widget.needed - _picked.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        WeekdayTiles(
          days: _picked,
          onChanged: (v) {
            setState(() => _picked = v);
            if (v.length == widget.needed) widget.onSave(v.toList()..sort());
          },
        ),
        if (diff != 0) ...[
          const SizedBox(height: 12),
          Semantics(
            liveRegion: true,
            child: Text(
              diff > 0
                  ? 'Pick $diff more ${diff == 1 ? 'day' : 'days'}. It saves when there are ${widget.needed}.'
                  : 'Take off ${-diff} ${diff == -1 ? 'day' : 'days'}. This plan has ${widget.needed}.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
      ],
    );
  }
}

/// Build a plan: goal, experience, days, extra work, equipment, and the
/// week it makes. The answers of the plan in use come in filled.
class PlanBuilderScreen extends ConsumerStatefulWidget {
  const PlanBuilderScreen({super.key, this.goal, this.level, this.days, this.setup, this.focus = const []});

  /// Reads the answers from the page's address. An answer that is missing or
  /// not known gets its usual value.
  factory PlanBuilderScreen.from(Map<String, String> q) => PlanBuilderScreen(
    goal: RoadmapGoal.values.asNameMap()[q['goal']],
    level: RoadmapLevel.values.asNameMap()[q['level']],
    days: int.tryParse(q['days'] ?? ''),
    setup: GymSetup.values.asNameMap()[q['setup']],
    focus: [for (final f in (q['focus'] ?? '').split(',')) ?FocusArea.values.asNameMap()[f]],
  );

  final RoadmapGoal? goal;
  final RoadmapLevel? level;
  final int? days;
  final GymSetup? setup;
  final List<FocusArea> focus;

  /// The address that opens the builder with these answers.
  static String path({
    RoadmapGoal? goal,
    RoadmapLevel? level,
    int? days,
    GymSetup? setup,
    List<FocusArea> focus = const [],
  }) => Uri(
    path: '/workout/plan/new',
    queryParameters: {
      'goal': ?goal?.name,
      'level': ?level?.name,
      if (days != null) 'days': '$days',
      'setup': ?setup?.name,
      if (focus.isNotEmpty) 'focus': focus.map((f) => f.name).join(','),
    },
  ).toString();

  @override
  ConsumerState<PlanBuilderScreen> createState() => _PlanBuilderScreenState();
}

class _PlanBuilderScreenState extends ConsumerState<PlanBuilderScreen> {
  late RoadmapGoal _goal = widget.goal ?? RoadmapGoal.aesthetic;
  late RoadmapLevel _level = widget.level ?? RoadmapLevel.beginner;
  late GymSetup _setup = widget.setup ?? GymSetup.fullGym;
  late int _days = _goal.dayOptions.contains(widget.days) ? widget.days! : _goal.defaultDays(_level);
  late List<FocusArea> _focus = widget.focus.take(maxFocus).toList();
  bool _saving = false;

  Future<void> _save(ProgramPlan plan) async {
    setState(() => _saving = true);
    final id = await guardedWrite(
      context,
      () => ref.read(programRepoProvider).adopt(plan),
      success: 'You now follow this plan',
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (id != null) context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final plan = buildProgram(goal: _goal, level: _level, setup: _setup, days: _days, focus: _focus);
    return AppPage(
      title: 'New plan',
      back: true,
      bottom: FilledButton(onPressed: _saving ? null : () => _save(plan), child: const Text('Follow this plan')),
      children: [
        const PageTitle('New plan'),
        const SectionTitle('Goal', top: 26, bottom: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final g in goalOrder)
              QuietButton(
                label: goalAnswer(g).title,
                on: _goal == g,
                onTap: () => setState(() {
                  _goal = g;
                  // Keeps the chosen days unless the goal does not offer them.
                  if (!g.dayOptions.contains(_days)) _days = g.defaultDays(_level);
                }),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Balanced(least: 0.85, child: Text(_goal.summary, style: t.bodySmall)),
        const SectionTitle('Experience'),
        for (final (i, l) in RoadmapLevel.values.indexed)
          PickRow(
            title: levelAnswer(l).title,
            sub: levelAnswer(l).sub,
            on: _level == l,
            last: i == RoadmapLevel.values.length - 1,
            onTap: () => setState(() => _level = l),
          ),
        const SectionTitle('Days a week', bottom: 6),
        PillTabs<int>(
          values: _goal.dayOptions,
          selected: _days,
          label: (d) => '$d',
          onChanged: (d) => setState(() => _days = d),
        ),
        const SectionTitle('Extra work for', bottom: 6),
        FocusPicks(focus: _focus, onChanged: (f) => setState(() => _focus = f)),
        const SectionTitle('Where you train'),
        for (final (i, s) in GymSetup.values.indexed)
          PickRow(
            title: setupAnswer(s).title,
            sub: setupAnswer(s).sub ?? s.hint,
            on: _setup == s,
            last: i == GymSetup.values.length - 1,
            onTap: () => setState(() => _setup = s),
          ),
        const SectionTitle('Your week'),
        for (final (i, d) in plan.days.indexed)
          LineRow(
            when: weekdayShort((plan.weekdays[i] - 1) % 7 + 1),
            title: d.name,
            sub: d.work.map((x) => x.name).join(', '),
            value: '${d.minutes} min',
            last: i == plan.days.length - 1,
          ),
        const SizedBox(height: 20),
        Text(plan.progression, style: t.bodySmall),
      ],
    );
  }
}

/// Up to [maxFocus] parts of the body for extra work. A third pick takes
/// the place of the older one, as in setup.
class FocusPicks extends StatelessWidget {
  const FocusPicks({super.key, required this.focus, required this.onChanged});
  final List<FocusArea> focus;
  final ValueChanged<List<FocusArea>> onChanged;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final f in FocusArea.values)
            QuietButton(label: f.label, on: focus.contains(f), onTap: () => onChanged(toggleFocus(focus, f))),
        ],
      ),
      const SizedBox(height: 12),
      Text('Nothing, one, or two.', style: Theme.of(context).textTheme.bodySmall),
    ],
  );
}
