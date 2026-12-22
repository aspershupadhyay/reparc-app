import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/chalk.dart';
import '../../core/dial.dart';
import '../../core/icons.dart';
import '../../core/motion.dart';
import '../../core/palette.dart';
import '../../core/tokens.dart';
import '../../core/widgets.dart';
import '../../data/body_repository.dart';
import '../../data/providers.dart';
import '../../domain/roadmap.dart';
import '../../domain/targets.dart';

/// Parts and words shared by the Me pages.

/// One answer in a list of answers: its name, a line that explains it, and a
/// round tick.
typedef Answer = ({String title, String? sub});

/// What the user trains for, in everyday words.
Answer goalAnswer(RoadmapGoal g) => switch (g) {
  RoadmapGoal.bodybuilding => (title: 'Build muscle', sub: 'More size across the whole body'),
  RoadmapGoal.strength => (title: 'Get stronger', sub: 'Heavier squat, bench, deadlift and press'),
  RoadmapGoal.aesthetic => (title: 'Look balanced', sub: 'Shoulders, chest and back, with a lean waist'),
  RoadmapGoal.leanFit => (title: 'Get lean and fit', sub: 'Full-body strength with short cardio'),
  RoadmapGoal.calisthenics => (title: 'Master my bodyweight', sub: 'Push-ups to dips, rows to pull-ups'),
};

Answer levelAnswer(RoadmapLevel l) => switch (l) {
  RoadmapLevel.beginner => (title: 'New to it', sub: 'Less than 6 months of steady training'),
  RoadmapLevel.intermediate => (title: 'Some experience', sub: '6 months to 2 years'),
  RoadmapLevel.advanced => (title: 'Experienced', sub: 'More than 2 years'),
};

Answer foodGoalAnswer(BodyGoal g) => switch (g) {
  BodyGoal.lose => (title: 'Lose fat', sub: 'About 20% under what you burn'),
  BodyGoal.maintain => (title: 'Stay the same', sub: 'Eat what you burn'),
  BodyGoal.gain => (title: 'Build muscle', sub: 'About 10% over what you burn'),
};

Answer dietAnswer(Diet d) => switch (d) {
  Diet.nonVeg => (title: 'Everything', sub: 'Meat, fish, eggs, dairy and plants'),
  Diet.eggetarian => (title: 'Vegetarian with eggs', sub: 'No meat or fish'),
  Diet.vegetarian => (title: 'Vegetarian', sub: 'No meat, fish or eggs'),
  Diet.vegan => (title: 'Vegan', sub: 'Plants only'),
};

Answer activityAnswer(Activity a) => switch (a) {
  Activity.sedentary => (title: 'Mostly sitting', sub: 'Desk job, little walking'),
  Activity.light => (title: 'Lightly active', sub: 'Train 1–3 days a week'),
  Activity.moderate => (title: 'Active', sub: 'Train 3–5 days a week'),
  Activity.high => (title: 'Very active', sub: 'Train 6–7 days a week'),
  Activity.athlete => (title: 'Hard training and a physical job', sub: null),
};

/// A profile with some answers changed. A record field wraps an answer that
/// can be taken back, so (null,) clears it.
extension ProfileEdit on Profile {
  Profile edit({
    (Sex?,)? sex,
    int? ageYears,
    double? heightCm,
    double? weightKg,
    Activity? activity,
    BodyGoal? goal,
    Diet? diet,
    (double?,)? proteinPerKg,
  }) => Profile(
    sex: sex == null ? this.sex : sex.$1,
    ageYears: ageYears ?? this.ageYears,
    heightCm: heightCm ?? this.heightCm,
    weightKg: weightKg ?? this.weightKg,
    activity: activity ?? this.activity,
    goal: goal ?? this.goal,
    diet: diet ?? this.diet,
    proteinPerKg: proteinPerKg == null ? this.proteinPerKg : proteinPerKg.$1,
  );
}

/// A big row in a sheet of answers.
class PickRow extends StatelessWidget {
  const PickRow({super.key, required this.answer, required this.on, required this.onTap});
  final Answer answer;
  final bool on;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final p = context.pal;
    return Semantics(
      inMutuallyExclusiveGroup: true,
      child: Pressable(
        onTap: onTap,
        selected: on,
        label: [answer.title, ?answer.sub].join('. '),
        child: Container(
          constraints: const BoxConstraints(minHeight: 72),
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: p.line)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(answer.title, style: t.headlineMedium),
                    if (answer.sub != null) Text(answer.sub!, style: t.bodySmall),
                  ],
                ),
              ),
              const SizedBox(width: Space.l),
              TickMark(on: on),
            ],
          ),
        ),
      ),
    );
  }
}

/// The round tick of an answer. The tick draws itself when it comes on.
class TickMark extends StatelessWidget {
  const TickMark({super.key, required this.on});
  final bool on;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return AnimatedContainer(
      duration: motionOf(context, Motion.standard),
      width: 30,
      height: 30,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: on ? p.ink : p.ink.withValues(alpha: 0),
        border: Border.all(color: on ? p.ink : p.track, width: 2),
      ),
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: on ? 1 : 0),
        duration: motionOf(context, Motion.expanded),
        curve: Motion.glide,
        builder: (context, v, _) => v == 0
            ? const SizedBox.square(dimension: 18)
            : AppIcon(AppGlyph.check, size: 18, stroke: 3, color: p.inverse, part: v),
      ),
    );
  }
}

/// Asks one question with a few answers. A tap ticks the answer, saves it
/// with [onPick], and closes the sheet. The result is what was tapped.
Future<(T,)?> showPick<T>(
  BuildContext context, {
  required String title,
  String? note,
  required List<T> values,
  required T? selected,

  /// Nothing is chosen yet, so no answer is ticked.
  bool none = false,
  required Answer Function(T) answer,
  FutureOr<void> Function(T)? onPick,
}) => showAppSheet<(T,)>(
  context,
  (_) => _PickSheet<T>(
    title: title,
    note: note,
    values: values,
    selected: none ? null : (selected as T,),
    answer: answer,
    onPick: onPick,
  ),
);

class _PickSheet<T> extends StatefulWidget {
  const _PickSheet({
    required this.title,
    required this.note,
    required this.values,
    required this.selected,
    required this.answer,
    required this.onPick,
  });
  final String title;
  final String? note;
  final List<T> values;
  final (T,)? selected;
  final Answer Function(T) answer;
  final FutureOr<void> Function(T)? onPick;

  @override
  State<_PickSheet<T>> createState() => _PickSheetState<T>();
}

class _PickSheetState<T> extends State<_PickSheet<T>> {
  late (T,)? _on = widget.selected;
  bool _done = false;

  Future<void> _tap(T v) async {
    if (_done) return;
    unawaited(HapticFeedback.selectionClick());
    setState(() {
      _on = (v,);
      _done = true;
    });
    // Long enough to see the tick land.
    final seen = Future<void>.delayed(motionOf(context, Motion.expanded));
    await widget.onPick?.call(v);
    await seen;
    if (mounted) Navigator.pop(context, (v,));
  }

  @override
  Widget build(BuildContext context) => SheetBody(
    title: widget.title,
    children: [
      if (widget.note != null) Text(widget.note!, style: Theme.of(context).textTheme.bodySmall),
      const SizedBox(height: Space.xs),
      for (final v in widget.values) PickRow(answer: widget.answer(v), on: _on == (v,), onTap: () => _tap(v)),
    ],
  );
}

/// A row whose value is picked from a short list.
class PickLine<T> extends StatelessWidget {
  const PickLine({
    super.key,
    required this.title,
    this.sub,
    this.sheetTitle,
    this.note,
    required this.value,
    required this.items,
    this.hint,
    required this.onChanged,
    this.last = false,
  });
  final String title;
  final String? sub;

  /// The question over the answers. The row's own title when null.
  final String? sheetTitle;
  final String? note;
  final T value;
  final List<(T, String)> items;

  /// A line under an answer in the sheet.
  final String? Function(T)? hint;
  final FutureOr<void> Function(T) onChanged;
  final bool last;

  @override
  Widget build(BuildContext context) {
    // A value no longer offered shows as the first choice, not an error.
    final now = items.firstWhere((x) => x.$1 == value, orElse: () => items.first);
    return LineRow(
      title: title,
      sub: sub,
      value: now.$2,
      chevron: true,
      last: last,
      onTap: () => showPick<T>(
        context,
        title: sheetTitle ?? title,
        note: note,
        values: [for (final x in items) x.$1],
        selected: now.$1,
        answer: (v) => (title: items.firstWhere((x) => x.$1 == v).$2, sub: hint?.call(v)),
        onPick: onChanged,
      ),
    );
  }
}

/// About you: the numbers behind starting weights and food targets. It saves when it
/// closes, so a turn of a dial is one change and not twenty.
Future<void> showAbout(BuildContext context, WidgetRef ref) async {
  final before = ref.read(currentSettingsProvider).profile;
  var draft = before;
  await showAppSheet<void>(context, (_) => _AboutSheet(profile: before, onChanged: (p) => draft = p));
  if (!context.mounted || identical(draft, before)) return;
  final kg = draft.weightKg;
  final weighed = kg != null && kg != before.weightKg;
  await guardedWrite(context, () async {
    // A new weight is also today's entry in the weight history.
    if (weighed) {
      final unit = ref.read(currentSettingsProvider).loadUnit;
      await ref.read(bodyRepoProvider).addWeight((fromKg(kg, unit) * 10).round() / 10, unit);
    }
    await ref.read(settingsRepoProvider).setProfile(draft);
  });
}

class _AboutSheet extends ConsumerStatefulWidget {
  const _AboutSheet({required this.profile, required this.onChanged});
  final Profile profile;
  final ValueChanged<Profile> onChanged;

  @override
  ConsumerState<_AboutSheet> createState() => _AboutSheetState();
}

class _AboutSheetState extends ConsumerState<_AboutSheet> {
  late Profile _p = widget.profile;
  late final String _unit = ref.read(currentSettingsProvider).loadUnit;
  late final _ages = stopsBetween(16, 90, 1), _heights = stopsBetween(130, 215, 1);
  late final _weights = _unit == 'lb' ? stopsBetween(77, 440, 1) : stopsBetween(35, 200, 0.5);

  /// Keeps an answer while a dial still turns. The dial draws itself.
  void _keep(Profile p) => widget.onChanged(_p = p);

  void _set(Profile p) => setState(() => _keep(p));

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final unit = _unit, lb = unit == 'lb';
    String half(double v) => v == v.roundToDouble() ? v.round().toString() : v.toStringAsFixed(1);
    final weight = _p.weightKg == null ? null : (fromKg(_p.weightKg!, unit) * 10).round() / 10;
    Widget dial(
      String label,
      double? value,
      List<double> stops,
      double start,
      String Function(double) format,
      ValueChanged<double> on, {
      double round = 1,
    }) => StepDial(
      label: label,
      value: value,
      stops: stops,
      start: start,
      format: format,
      speak: format,
      round: round,
      spacing: 76,
      min: stops.first,
      max: stops.last,
      onChanged: on,
      onSettled: (_) => setState(() {}),
    );
    return SheetBody(
      title: 'About you',
      children: [
        const SizedBox(height: 6),
        dial('Age', _p.ageYears?.toDouble(), _ages, 30, half, (v) => _keep(_p.edit(ageYears: v.round()))),
        const SizedBox(height: Space.gutter),
        dial('Height, cm', _p.heightCm, _heights, 170, half, (v) => _keep(_p.edit(heightCm: v))),
        const SizedBox(height: Space.gutter),
        dial(
          'Weight, $unit',
          weight,
          _weights,
          lb ? 160 : 72,
          half,
          (v) => _keep(_p.edit(weightKg: toKg(v, unit))),
          round: 0.1,
        ),
        const SizedBox(height: Space.xl),
        Text('For the energy estimate', style: t.titleMedium),
        const SizedBox(height: 10),
        PillTabs<String>(
          values: const ['female', 'male', ''],
          selected: _p.sex?.name ?? '',
          label: (v) => switch (v) {
            'female' => 'Female',
            'male' => 'Male',
            _ => 'Not set',
          },
          onChanged: (v) => _set(_p.edit(sex: (Sex.values.asNameMap()[v],))),
        ),
      ],
    );
  }
}

/// Food goal, diet, and activity: one row each, on Me and on Body and goals.
class FoodGoalLine extends ConsumerWidget {
  const FoodGoalLine({super.key, required this.profile});
  final Profile profile;

  @override
  Widget build(BuildContext context, WidgetRef ref) => _ProfileLine<BodyGoal>(
    title: 'Goal',
    sheet: 'Food goal',
    values: BodyGoal.values,
    now: profile.goal,
    answer: foodGoalAnswer,
    change: (p, v) => p.edit(goal: v),
  );
}

class DietLine extends ConsumerWidget {
  const DietLine({super.key, required this.profile});
  final Profile profile;

  @override
  Widget build(BuildContext context, WidgetRef ref) => _ProfileLine<Diet>(
    title: 'Diet',
    values: Diet.values,
    now: profile.diet,
    answer: dietAnswer,
    change: (p, v) => p.edit(diet: v),
  );
}

class ActivityLine extends ConsumerWidget {
  const ActivityLine({super.key, required this.profile});
  final Profile profile;

  @override
  Widget build(BuildContext context, WidgetRef ref) => _ProfileLine<Activity>(
    title: 'Activity',
    values: Activity.values,
    now: profile.activity,
    answer: activityAnswer,
    change: (p, v) => p.edit(activity: v),
  );
}

class _ProfileLine<T extends Object> extends ConsumerWidget {
  const _ProfileLine({
    super.key,
    required this.title,
    this.sheet,
    required this.values,
    required this.now,
    required this.answer,
    required this.change,
  });
  final String title;
  final String? sheet;
  final List<T> values;
  final T? now;
  final Answer Function(T) answer;
  final Profile Function(Profile, T) change;

  @override
  Widget build(BuildContext context, WidgetRef ref) => LineRow(
    title: title,
    value: now == null ? 'Not set' : answer(now!).title,
    chevron: true,
    onTap: () => showPick<T>(
      context,
      title: sheet ?? title,
      values: values,
      none: now == null,
      selected: now,
      answer: answer,
      // The profile is read at the tap, so an answer never undoes another.
      onPick: (v) => guardedWrite(
        context,
        () => ref.read(settingsRepoProvider).setProfile(change(ref.read(currentSettingsProvider).profile, v)),
      ),
    ),
  );
}
