import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/chalk.dart';
import '../../core/charts.dart';
import '../../core/dial.dart';
import '../../core/icons.dart';
import '../../core/palette.dart';
import '../../core/widgets.dart';
import '../../domain/answers.dart';
import '../../domain/height.dart';
import '../../domain/roadmap.dart';
import '../../domain/targets.dart';
import '../../domain/week_plan.dart';
import '../exercises/body3d/clay_body.dart';
import '../exercises/catalog/model.dart';
import '../exercises/muscle_map.dart';
import '../home/week_bar.dart';
import '../workout/weekday_tiles.dart';
import 'motion.dart';
import 'setup.dart';

/// One page of setup: a big question, a short line under it when it helps,
/// and the ways to answer.
class Question extends StatelessWidget {
  const Question({super.key, required this.title, this.sub, required this.child});
  final String title;
  final String? sub;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final side = sideFor(MediaQuery.sizeOf(context).width);
    return EdgeFade(
      top: 0,
      bottom: 24,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(side, 14, side, 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Align(
                alignment: Alignment.centerLeft,
                child: Balanced(child: Text(title, style: t.displaySmall)),
              ),
            ),
            if (sub != null) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: Balanced(
                  least: 0.86,
                  child: Text(sub!, style: t.bodyLarge?.copyWith(color: context.pal.inkSoft)),
                ),
              ),
            ],
            child,
          ],
        ),
      ),
    );
  }
}

/// A list of answers where one can be on.
class Picks<T> extends StatelessWidget {
  const Picks({
    super.key,
    required this.values,
    required this.answer,
    required this.on,
    required this.onPick,
    this.from = 0,
  });
  final List<T> values;
  final Answer Function(T) answer;
  final T? on;
  final ValueChanged<T> onPick;

  /// Rows above this list, so its rows arrive after them.
  final int from;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SizedBox(height: 14),
      for (final (i, v) in values.indexed)
        Arrive.row(
          from + i,
          child: PickRow(
            title: answer(v).title,
            sub: answer(v).sub,
            on: v == on,
            onTap: () {
              HapticFeedback.selectionClick();
              onPick(v);
            },
          ),
        ),
    ],
  );
}

/// A second heading inside a question.
class _Also extends StatelessWidget {
  const _Also(this.title);
  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 34),
    child: Semantics(header: true, child: Text(title, style: Theme.of(context).textTheme.titleLarge)),
  );
}

/// The seven questions. [changed] redraws the page; [answered] says that one
/// answer was enough, so the next question can come by itself.
Widget questionAt(
  int i,
  SetupAnswers a, {
  required VoidCallback changed,
  required VoidCallback answered,
}) => switch (i) {
  0 => Question(
    title: 'What are you training for?',
    child: Picks(
      values: goalOrder,
      answer: goalAnswer,
      on: a.goal,
      onPick: (v) {
        a.goal = v;
        changed();
        answered();
      },
    ),
  ),
  1 => Question(
    title: 'How long have you trained?',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Picks(
          values: RoadmapLevel.values,
          answer: levelAnswer,
          on: a.level,
          onPick: (v) {
            a.level = v;
            changed();
            if (a.kit != null) answered();
          },
        ),
        const _Also('What can you use?'),
        Picks(
          values: GymSetup.values,
          answer: setupAnswer,
          on: a.kit,
          from: 3,
          onPick: (v) {
            a.kit = v;
            changed();
            if (a.level != null) answered();
          },
        ),
      ],
    ),
  ),
  2 => Question(
    title: 'Which days suit you?',
    sub: 'Pick two to six. You can train on other days too.',
    child: _Days(a, changed),
  ),
  3 => Question(
    title: 'Anything to give extra work?',
    sub: 'Tap the body or a word. Pick up to two, or none.',
    child: _Focus(a, changed),
  ),
  4 => Question(
    title: 'A little about you',
    sub: 'For your food targets. You can skip any of it.',
    child: _About(a, changed),
  ),
  5 => Question(
    title: 'What should food do for you?',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Picks(
          values: BodyGoal.values,
          answer: foodGoalAnswer,
          on: a.food,
          onPick: (v) {
            a.food = v;
            changed();
          },
        ),
        const _Also('What do you eat?'),
        Picks(
          values: Diet.values,
          answer: dietAnswer,
          on: a.diet,
          from: 3,
          onPick: (v) {
            a.diet = v;
            changed();
          },
        ),
      ],
    ),
  ),
  _ => Question(
    title: 'How active are your days?',
    sub: 'Count work, walking and training.',
    child: Picks(
      values: Activity.values,
      answer: activityAnswer,
      on: a.activity,
      onPick: (v) {
        a.activity = v;
        changed();
      },
    ),
  ),
};

/// True when question [i] has the answer the plan needs.
bool answeredAt(int i, SetupAnswers a) => switch (i) {
  0 => a.goal != null,
  1 => a.level != null && a.kit != null,
  2 => a.daysOk,
  5 => a.food != null && a.diet != null,
  6 => a.activity != null,
  _ => true,
};

/// "Upper A, Lower A and Push". A name never breaks over two lines.
String _list(Iterable<String> names) {
  final w = [for (final n in names) n.replaceAll(' ', '\u00A0')];
  return w.length < 2 ? w.join() : '${w.sublist(0, w.length - 1).join(', ')} and ${w.last}';
}

class _Days extends StatelessWidget {
  const _Days(this.a, this.changed);
  final SetupAnswers a;
  final VoidCallback changed;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final soft = t.bodyLarge?.copyWith(color: context.pal.inkSoft);
    final days = a.days.toList()..sort(), n = days.length, most = a.mostDays;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 26),
        Arrive.row(
          0,
          child: WeekdayTiles(
            days: a.days,
            onChanged: (d) {
              a.picked = d;
              changed();
            },
          ),
        ),
        const SizedBox(height: 22),
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 92),
          child: Semantics(
            liveRegion: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: n < 2
                  ? [Text('Two days is the least that works.', style: soft)]
                  : n > 6
                  ? [Text('Leave at least one day to rest.', style: soft)]
                  : [
                      Text('$n days a week', style: t.titleLarge),
                      const SizedBox(height: 4),
                      Text(
                        n > most
                            ? 'This plan fills $most days, so the last ${n - most == 1 ? 'one stays' : '${n - most} stay'} free.'
                            : '${_list(dayNames(a.goal ?? RoadmapGoal.bodybuilding, a.level ?? RoadmapLevel.beginner, n))}.',
                        style: soft,
                      ),
                    ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Bleed(
          by: sideFor(MediaQuery.sizeOf(context).width),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: maxColumn),
              child: WeekBar([for (final d in days) WeekPlate(weekdayShort(d), done: false)]),
            ),
          ),
        ),
      ],
    );
  }
}

class _Focus extends StatefulWidget {
  const _Focus(this.a, this.changed);
  final SetupAnswers a;
  final VoidCallback changed;

  @override
  State<_Focus> createState() => _FocusState();
}

class _FocusState extends State<_Focus> {
  double _yaw = -0.45;

  void _toggle(FocusArea f) {
    HapticFeedback.selectionClick();
    widget.a.toggle(f);
    if (widget.a.focus.contains(f)) {
      _yaw = f == FocusArea.back || f == FocusArea.glutes ? math.pi - 0.45 : -0.45;
    }
    widget.changed();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context), side = sideFor(size.width);
    final a = widget.a;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Bleed(
          by: side,
          child: SizedBox(
            height: math.max(260, size.height - 462 - math.max(12, MediaQuery.paddingOf(context).top)),
            child: Stack(
              children: [
                Positioned.fill(
                  child: ClayBody(
                    female: a.sex == Sex.female,
                    shape: a.sex == null ? 0.5 : null,
                    label: 'Tap the areas you want to work on',
                    yaw: _yaw,
                    cy: 0.9,
                    ch: 1.92,
                    lit: {
                      for (final f in a.focus)
                        for (final m in areaMuscles[BodyArea.values.byName(f.name)]!) m: 1,
                    },
                    onPick: (m) => _toggle(FocusArea.values.byName(m.area.name)),
                  ),
                ),
                Positioned(
                  right: side,
                  bottom: 0,
                  child: PillButton(
                    label: 'Turn',
                    glyph: AppGlyph.turn,
                    onTap: () => setState(() => _yaw += math.pi),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final f in FocusArea.values)
              QuietButton(label: f.label, on: a.focus.contains(f), onTap: () => _toggle(f)),
          ],
        ),
      ],
    );
  }
}

class _About extends StatefulWidget {
  const _About(this.a, this.changed);
  final SetupAnswers a;
  final VoidCallback changed;

  @override
  State<_About> createState() => _AboutState();
}

class _AboutState extends State<_About> {
  late final _lb = widget.a.unit == 'lb';
  late final _ages = stopsBetween(16, 90, 1);
  late final _heights = _lb ? stopsBetween(51, 85, 1) : stopsBetween(130, 215, 1);
  late final _weights = _lb ? stopsBetween(77, 440, 1) : stopsBetween(35, 200, 0.5);

  static String _num(double v) => v == v.roundToDouble() ? '${v.round()}' : v.toStringAsFixed(1);

  StepDial _dial(
    String label,
    double? value,
    List<double> stops,
    double start,
    ValueChanged<double> on, {
    double round = 1,
    double spacing = 70,
    String Function(double)? format,
    String Function(double)? speak,
    double? Function(String)? parse,
  }) => StepDial(
    label: label,
    value: value,
    stops: stops,
    start: start,
    min: stops.first,
    max: stops.last,
    round: round,
    spacing: spacing,
    format: format ?? _num,
    speak: speak ?? _num,
    parse: parse,
    onChanged: on,
    onSettled: on,
  );

  @override
  Widget build(BuildContext context) {
    final a = widget.a, t = Theme.of(context).textTheme;
    final size = MediaQuery.sizeOf(context), side = sideFor(size.width);
    final dials = [
      _dial('Age', a.age?.toDouble(), _ages, 30, (v) => a.age = v.round()),
      _lb
          ? _dial(
              'Height, ft',
              a.heightCm == null ? null : inchesOf(a.heightCm!).toDouble(),
              _heights,
              67,
              (v) => a.heightCm = cmOf(v),
              format: feetText,
              speak: feetSpoken,
              parse: parseFeet,
              spacing: 84,
            )
          : _dial('Height, cm', a.heightCm, _heights, 170, (v) => a.heightCm = v),
      _dial('Weight, ${a.unit}', a.weight, _weights, _lb ? 160 : 72, (v) => a.weight = v, round: 0.1),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 8),
        LayoutBuilder(
          builder: (context, box) => SizedBox(
            height: (size.height * 0.46).clamp(300.0, 400.0),
            child: Row(
              children: [
                // Bleeds to the edge of the screen on the left.
                SizedBox(
                  width: box.maxWidth * 0.42,
                  child: OverflowBox(
                    alignment: Alignment.centerRight,
                    minWidth: box.maxWidth * 0.42 + side,
                    maxWidth: box.maxWidth * 0.42 + side,
                    child: ClayBody(
                      female: a.sex == Sex.female,
                      shape: a.sex == null ? 0.5 : null,
                      label: 'The body on your muscle map',
                      yaw: -0.4,
                      cy: 0.89,
                      ch: 1.9,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (final (i, d) in dials.indexed) ...[if (i > 0) const SizedBox(height: 18), d],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        PillTabs<String>(
          values: const ['female', 'male', ''],
          selected: a.sex?.name ?? '',
          label: (v) => switch (v) {
            'female' => 'Female',
            'male' => 'Male',
            _ => 'Rather not say',
          },
          onChanged: (v) {
            a.sex = Sex.values.asNameMap()[v];
            widget.changed();
          },
        ),
        const SizedBox(height: 12),
        Text(
          'Used for the energy estimate and the body on your muscle map. Without it you still get a protein target.',
          style: t.bodySmall,
        ),
      ],
    );
  }
}
