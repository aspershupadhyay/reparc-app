import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../ai/ai_controller.dart';
import '../../app/look_reveal.dart';
import '../../core/chalk.dart';
import '../../core/charts.dart';
import '../../core/distribution.dart';
import '../../core/format.dart';
import '../../core/motion.dart';
import '../../core/palette.dart';
import '../../core/theme.dart';
import '../../core/tokens.dart';
import '../../core/widgets.dart';
import '../../data/body_repository.dart';
import '../../data/models.dart';
import '../../data/program_repository.dart';
import '../../data/providers.dart';
import '../../data/settings_repository.dart';
import '../../domain/answers.dart';
import '../../domain/nutrition.dart';
import '../../domain/plates.dart';
import '../../domain/roadmap.dart';
import '../../domain/targets.dart';
import '../../health/health_service.dart';
import '../../updates/update_controller.dart';
import '../exercises/body3d/clay_body.dart';
import '../workout/plans.dart';
import '../workout/plate_coin.dart';
import 'me_parts.dart';

const _dayShort = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _dayLong = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

/// Me tab: the user's body, plan, gym, and food, then the app's settings.
/// Every setting shows what it is now; the row never repeats what it does.
class MeScreen extends ConsumerWidget {
  const MeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(currentSettingsProvider);
    final repo = ref.read(settingsRepoProvider);
    final ai = ref.watch(aiControllerProvider);
    final version = ref.watch(installedVersionProvider).value;
    return AppPage(
      title: 'Me',
      // The body starts a little under the bar.
      top: -6,
      children: [
        _You(profile: s.profile, unit: s.loadUnit, onChange: () => showAbout(context, ref)),
        const SectionTitle('Your plan', top: 14),
        _Plan(program: ref.watch(activeProgramProvider)),
        const SectionTitle('Your gym', sub: 'Weights are worked out from this bar and these plates.', bottom: 12),
        _Gym(settings: s),
        const SectionTitle('Food'),
        _Food(settings: s),
        const SectionTitle('Look', bottom: 6),
        Builder(
          builder: (context) => PillTabs<String>(
            values: const ['system', 'light', 'dark'],
            selected: s.themeMode,
            label: (m) => switch (m) {
              'light' => 'Light',
              'dark' => 'Dark',
              _ => 'Auto',
            },
            onChanged: (m) {
              if (m == s.themeMode) return;
              Future<void> change() => repo.setThemeMode(m);
              final reveal = LookReveal.maybeOf(context);
              reveal == null ? change() : reveal.run(context, change);
            },
          ),
        ),
        const SectionTitle('Units', bottom: 6),
        Row(
          children: [
            Expanded(
              child: Semantics(
                container: true,
                label: 'Weight',
                child: PillTabs<String>(
                  values: Units.loadUnits,
                  selected: s.loadUnit,
                  label: (u) => u,
                  onChanged: repo.setLoadUnit,
                ),
              ),
            ),
            const SizedBox(width: Space.m),
            Expanded(
              child: Semantics(
                container: true,
                label: 'Distance',
                child: PillTabs<String>(
                  values: Units.distanceUnits,
                  selected: s.distanceUnit,
                  label: (u) => u,
                  onChanged: repo.setDistanceUnit,
                ),
              ),
            ),
          ],
        ),
        const SectionTitle('During a workout'),
        ..._training(context, s, repo),
        const SectionTitle('Connections'),
        LineRow(
          title: 'Health',
          value: _healthState(s),
          chevron: true,
          onTap: () => context.push('/me/health'),
        ),
        LineRow(
          title: 'AI connections',
          value: ai.anyOn ? 'On' : 'Off',
          chevron: true,
          last: true,
          onTap: () => context.push('/me/ai'),
        ),
        const SectionTitle('Your data', sub: 'Everything is kept on this phone.'),
        LineRow(
          title: 'Back up and restore',
          value: s.lastBackupAt == null ? null : 'Last ${fmtDayMonth(s.lastBackupAt!.toLocal())}',
          chevron: true,
          onTap: () => context.push('/me/backup'),
        ),
        LineRow(title: 'Export or delete', chevron: true, onTap: () => context.push('/me/data')),
        LineRow(title: 'Privacy', chevron: true, onTap: () => context.push('/me/privacy')),
        // Google Play delivers updates to the Play build (handbook 17.10).
        if (playBuild)
          LineRow(title: 'Version', sub: 'Updates come from Google Play', value: version ?? missingText, last: true)
        else
          LineRow(
            title: 'App updates',
            value: version,
            chevron: true,
            last: true,
            onTap: () => context.push('/me/updates'),
          ),
        const SectionTitle('About'),
        LineRow(
          title: 'Licences',
          chevron: true,
          onTap: () => showLicensePage(
            context: context,
            applicationName: 'RepArc',
            applicationLegalese: '© 2026 RepArc. All rights reserved.',
          ),
        ),
        LineRow(
          title: 'Support',
          sub: 'github.com/aspershupadhyay/reparc',
          chevron: true,
          last: true,
          onTap: () => launchUrl(
            Uri.parse('https://github.com/aspershupadhyay/reparc'),
            mode: LaunchMode.externalApplication,
          ),
        ),
      ],
    );
  }

  static String _healthState(AppSettings s) {
    final n = HealthFeature.values.where((f) => s.health.contains(f.name)).length;
    return n == 0 ? 'Off' : '$n of ${HealthFeature.values.length} on';
  }

  List<Widget> _training(BuildContext context, AppSettings s, SettingsRepository repo) => [
    SwitchRow(
      title: 'Coach mode',
      sub: 'Timers and a voice run your workout',
      value: s.guideOn,
      onChanged: repo.setGuideOn,
    ),
    if (s.guideOn) ...[
      SwitchRow(
        title: 'Voice',
        sub: 'Calls out sets and rest',
        value: s.voice != 'off',
        onChanged: (v) => repo.setVoice(v ? 'charlie' : 'off'),
      ),
      SwitchRow(title: 'Start the next set when rest ends', value: s.autoStartSets, onChanged: repo.setAutoStartSets),
      LineRow(title: 'Times and voice', chevron: true, last: true, onTap: () => context.push('/me/training')),
    ] else
      PickLine<int?>(
        title: 'Rest timer',
        sub: 'Starts when a set is done',
        value: s.restAfterSetSec,
        items: const [(null, 'Off'), (60, '60 s'), (90, '90 s'), (120, '2 min'), (180, '3 min')],
        onChanged: repo.setRestAfterSet,
        last: true,
      ),
  ];
}

/// The body that stands for the user on every muscle map, and the three
/// numbers their weights and targets come from.
class _You extends StatelessWidget {
  const _You({required this.profile, required this.unit, required this.onChange});
  final Profile profile;
  final String unit;
  final VoidCallback onChange;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final p = context.pal;
    final kg = profile.weightKg;
    final facts = [
      (kg == null ? null : fmtNum(fromKg(kg, unit)), unit),
      (profile.heightCm == null ? null : fmtNum(profile.heightCm), 'cm'),
      (profile.ageYears?.toString(), 'years old'),
    ];
    return Bleed(
      child: LayoutBuilder(
        builder: (context, box) => Stack(
          children: [
            Positioned.fill(
              left: box.maxWidth * 0.24,
              child: ClayBody(
                female: profile.sex == Sex.female,
                label: 'Your body map. Drag to turn',
                yaw: -0.45,
                cy: 0.885,
                ch: 1.92,
              ),
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 430),
              child: Padding(
                padding: const EdgeInsets.only(left: Space.gutter, top: 78),
                child: Align(
                  alignment: Alignment.topLeft,
                  heightFactor: 1,
                  child: Pressable(
                    onTap: onChange,
                    label:
                        'Change your details. ${[for (final (v, u) in facts) v == null ? '$u not set' : '$v $u'].join(', ')}',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final (v, u) in facts) ...[
                          if (v == null)
                            Text('Not set', style: t.bodyLarge?.copyWith(color: p.inkSoft))
                          else
                            Text(v, style: t.displayLarge?.tabular),
                          SizedBox(height: v == null ? 0 : 3),
                          Text(u, style: t.bodySmall),
                          const SizedBox(height: 20.5),
                        ],
                        ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 44),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            widthFactor: 1,
                            heightFactor: 1,
                            child: Text('Change', style: t.labelMedium),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The plan's answers. A new goal, level, or number of days needs other
/// workouts, so those open the plan builder. The plan in use stays saved.
class _Plan extends ConsumerWidget {
  const _Plan({required this.program});
  final AsyncValue<SavedProgram?> program;

  static const _note = 'Another answer opens the plan builder. The plan you follow now stays saved.';

  /// Opens the builder with the answers of [from], and the new one.
  static void _build(
    BuildContext context,
    ProgramPlan? from, {
    RoadmapGoal? goal,
    RoadmapLevel? level,
    int? days,
    List<FocusArea>? focus,
  }) => context.go(
    PlanBuilderScreen.path(
      goal: goal ?? from?.goal,
      level: level ?? from?.level,
      days: days ?? from?.days.length,
      setup: from?.setup,
      focus: focus ?? from?.focus ?? const [],
    ),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Nothing until the plan is known: a row that says "none" for a moment
    // would be wrong.
    if (!program.hasValue) return const SizedBox(height: 56 * 3);
    final saved = program.value, plan = saved?.plan;

    Future<void> goal() async {
      final got = await showPick<RoadmapGoal>(
        context,
        title: 'What you train for',
        note: plan == null ? null : _note,
        values: const [
          RoadmapGoal.bodybuilding,
          RoadmapGoal.strength,
          RoadmapGoal.aesthetic,
          RoadmapGoal.leanFit,
          RoadmapGoal.calisthenics,
        ],
        none: plan?.goal == null,
        selected: plan?.goal,
        answer: goalAnswer,
      );
      if (got == null || got.$1 == plan?.goal || !context.mounted) return;
      _build(context, plan, goal: got.$1);
    }

    if (saved == null || plan == null) {
      return LineRow(title: 'Goal', value: 'No plan yet', chevron: true, last: true, onTap: goal);
    }

    Future<void> level() async {
      final got = await showPick<RoadmapLevel>(
        context,
        title: 'Experience',
        note: _note,
        values: RoadmapLevel.values,
        none: plan.level == null,
        selected: plan.level,
        answer: levelAnswer,
      );
      if (got == null || got.$1 == plan.level || !context.mounted) return;
      _build(context, plan, level: got.$1);
    }

    Future<void> days() async {
      final got = await showAppSheet<List<int>>(context, (_) => _DaysSheet(plan: plan));
      if (got == null || !context.mounted) return;
      if (got.length != plan.days.length) {
        return _build(context, plan, days: got.length);
      }
      await guardedWrite(context, () => ref.read(programRepoProvider).save(saved.id, plan.copyWith(weekdays: got)));
    }

    Future<void> focus() async {
      final got = await showAppSheet<List<FocusArea>>(context, (_) => _FocusSheet(focus: plan.focus));
      if (got == null || !context.mounted || setEquals(got.toSet(), plan.focus.toSet())) return;
      _build(context, plan, focus: got);
    }

    final sorted = [...plan.weekdays]..sort();
    return Column(
      children: [
        LineRow(
          title: 'Goal',
          value: plan.goal == null ? saved.name : goalAnswer(plan.goal!).title,
          chevron: true,
          onTap: goal,
        ),
        if (plan.days.isNotEmpty)
          LineRow(
            title: 'Training days',
            value: sorted.isEmpty
                ? '${plan.days.length} a week'
                : [for (final d in sorted) _dayShort[d - 1]].join(', '),
            chevron: true,
            onTap: days,
          ),
        LineRow(
          title: 'Experience',
          value: plan.level == null ? 'Not set' : levelAnswer(plan.level!).title,
          chevron: true,
          last: plan.goal == null,
          onTap: level,
        ),
        // A plan of the user's own has no goal to build the extra work into.
        if (plan.goal != null)
          LineRow(
            title: 'Extra work for',
            value: plan.focus.isEmpty ? 'Nothing extra' : plan.focus.map((f) => f.label).join(', '),
            chevron: true,
            last: true,
            onTap: focus,
          ),
      ],
    );
  }
}

/// The parts of the body that get extra work.
class _FocusSheet extends StatefulWidget {
  const _FocusSheet({required this.focus});
  final List<FocusArea> focus;

  @override
  State<_FocusSheet> createState() => _FocusSheetState();
}

class _FocusSheetState extends State<_FocusSheet> {
  late List<FocusArea> _on = widget.focus;

  @override
  Widget build(BuildContext context) {
    final same = setEquals(_on.toSet(), widget.focus.toSet());
    return SheetBody(
      title: 'Extra work for',
      children: [
        Text(_Plan._note, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: Space.l),
        FocusPicks(focus: _on, onChanged: (f) => setState(() => _on = f)),
        const SizedBox(height: Space.xl),
        FilledButton(onPressed: same ? null : () => Navigator.pop(context, _on), child: const Text('See the plan')),
      ],
    );
  }
}

/// Seven days to switch on and off. The same number of days moves the
/// plan's workouts; another number needs another plan.
class _DaysSheet extends StatefulWidget {
  const _DaysSheet({required this.plan});
  final ProgramPlan plan;

  @override
  State<_DaysSheet> createState() => _DaysSheetState();
}

class _DaysSheetState extends State<_DaysSheet> {
  late final Set<int> _on = {...widget.plan.weekdays};

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final p = context.pal;
    final n = _on.length, have = widget.plan.days.length;
    final offered = widget.plan.goal?.dayOptions ?? const [2, 3, 4, 5, 6];
    final (head, text) = switch (n) {
      _ when n == have => (
        '$n days a week',
        '${{for (final d in widget.plan.days) d.name}.join(', ')}.',
      ),
      < 2 => (null, 'Two days is the least that works.'),
      > 6 => (null, 'Leave at least one day to rest.'),
      _ when !offered.contains(n) => (
        null,
        'A plan for this goal has ${offered.first} to ${offered.last} days a week.',
      ),
      _ => ('$n days a week', 'Your plan has $have workouts a week, so $n days needs a new plan.'),
    };
    return SheetBody(
      title: 'Training days',
      children: [
        const SizedBox(height: 4),
        Row(
          children: [
            for (var d = 1; d <= 7; d++) ...[
              if (d > 1) const SizedBox(width: 6),
              Expanded(
                child: Pressable(
                  label: _dayLong[d - 1],
                  toggled: _on.contains(d),
                  scale: 0.93,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() => _on.contains(d) ? _on.remove(d) : _on.add(d));
                  },
                  child: AspectRatio(
                    aspectRatio: 1 / 1.5,
                    child: AnimatedContainer(
                      duration: motionOf(context, Motion.chart),
                      curve: Motion.glide,
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      decoration: BoxDecoration(
                        color: _on.contains(d) ? p.ink : p.ink.withValues(alpha: 0),
                        border: Border.all(color: _on.contains(d) ? p.ink : p.track, width: 2),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          _dayShort[d - 1],
                          style: t.titleMedium?.copyWith(color: _on.contains(d) ? p.inverse : p.ink),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 22),
        // The same height for one line and for a heading with a line, so the
        // button stays where the finger is.
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 76),
          child: Semantics(
            liveRegion: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (head != null) ...[Text(head, style: t.titleLarge), const SizedBox(height: 4)],
                Text(text, style: t.bodyLarge?.copyWith(color: p.inkSoft)),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        FilledButton(
          onPressed: head == null ? null : () => Navigator.pop(context, _on.toList()..sort()),
          child: Text(n == have || head == null ? 'Save' : 'Build a $n day plan'),
        ),
      ],
    );
  }
}

/// The bar and the plates every weight in the app is worked out from.
class _Gym extends ConsumerWidget {
  const _Gym({required this.settings});
  final AppSettings settings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(settingsRepoProvider), unit = settings.loadUnit;
    final have = settings.platesFor(unit).toSet(), off = settings.platesOff[unit] ?? const <double>{};
    // The usual bars. Any other bar is set on the plate sheet, and shows
    // here once it is in use.
    final bar = settings.barFor(LoadKind.barbell, unit), usual = barChoices[unit]!.take(3);
    final bars = [...usual, if (!usual.contains(bar)) bar];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PillTabs<double>(
          values: bars,
          selected: bar,
          label: (b) => '${fmtNum(b)} $unit bar',
          onChanged: (b) => repo.setBar(LoadKind.barbell, unit, b),
        ),
        const SizedBox(height: 10),
        PlateRack(
          unit: unit,
          have: have,
          onToggle: (w) {
            final on = have.contains(w);
            if (on && have.length == 1) return showMessage(context, 'Keep at least one pair of plates');
            HapticFeedback.lightImpact();
            guardedWrite(context, () => repo.setPlatesOff(unit, on ? {...off, w} : ({...off}..remove(w))));
          },
        ),
      ],
    );
  }
}

class _Food extends ConsumerWidget {
  const _Food({required this.settings});
  final AppSettings settings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = settings, p = s.profile, repo = ref.read(settingsRepoProvider);
    return Column(
      children: [
        FoodGoalLine(profile: p),
        DietLine(profile: p),
        ActivityLine(profile: p),
        LineRow(
          title: 'Daily target',
          value: targetText(p, energy: s.showEnergy) ?? 'Needs your weight',
          chevron: true,
          onTap: () => context.push('/me/body'),
        ),
        SwitchRow(
          title: 'Show calories',
          sub: 'Off hides them on every screen',
          value: s.showEnergy,
          onChanged: repo.setShowEnergy,
          last: true,
        ),
      ],
    );
  }
}

/// "3,010 kcal, 140 g protein". Null when the app knows too little.
String? targetText(Profile p, {required bool energy}) {
  final t = {for (final x in dailyTargets(p)) x.nutrient: x.amount};
  final kcal = t[Nutrient.energy], protein = t[Nutrient.protein];
  final parts = [
    if (energy && kcal != null) '${fmtNum(kcal, maxDecimals: 0)} kcal',
    if (protein != null) '${fmtNum(protein, maxDecimals: 0)} g protein',
  ];
  return parts.isEmpty ? null : parts.join(', ');
}
