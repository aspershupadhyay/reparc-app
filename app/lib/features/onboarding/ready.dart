import 'package:flutter/material.dart';

import '../../core/chalk.dart';
import '../../core/charts.dart';
import '../../core/format.dart';
import '../../core/palette.dart';
import '../../domain/answers.dart';
import '../../domain/body_trend.dart';
import '../../domain/nutrition.dart';
import '../../domain/roadmap.dart';
import '../../domain/targets.dart';
import '../../domain/week_plan.dart';
import '../analytics/parts.dart';
import 'bars.dart';
import 'motion.dart';

/// The end of setup: the bar goes up, and the plan and the targets come in
/// under it.
class ReadyPage extends StatelessWidget {
  const ReadyPage({super.key, required this.plan, required this.targets, required this.onDone, this.note});
  final ProgramPlan plan;
  final List<Target> targets;

  /// Set when a safety limit changed a target, or took it away.
  final SafetyNote? note;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme, p = context.pal;
    final pad = MediaQuery.paddingOf(context);
    final side = sideFor(MediaQuery.sizeOf(context).width);
    String? of(Nutrient n) => switch (targets.where((x) => x.nutrient == n).firstOrNull) {
      final x? => fmtNum(x.amount, maxDecimals: 0),
      null => null,
    };
    final facts = [
      if (of(Nutrient.energy) case final v?) Fact(v, 'kcal a day'),
      if (of(Nutrient.protein) case final v?) Fact(v, 'g protein'),
      if (of(Nutrient.fiber) case final v?) Fact(v, 'g fibre'),
    ];
    final parts = <Widget>[
      Padding(
        padding: const EdgeInsets.only(top: 20),
        child: PageTitle(
          'Your plan is ready',
          sub: '${goalAnswer(plan.goal!).title}, ${plan.days.length} days a week.',
        ),
      ),
      Padding(
        padding: const EdgeInsets.only(top: 18),
        child: Column(
          children: [
            for (final (i, d) in plan.days.indexed)
              LineRow(
                when: weekdayShort(plan.weekdays[i]),
                title: d.name,
                value: '${d.minutes} min',
                last: i == plan.days.length - 1,
              ),
          ],
        ),
      ),
      if (facts.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 24), child: FactRow(facts)),
      Padding(
        padding: const EdgeInsets.only(top: 22),
        child: Text(
          [?note?.text, 'You can change all of this in Me.'].join(' '),
          style: t.bodySmall?.copyWith(color: p.inkSoft),
        ),
      ),
    ];
    return Column(
      children: [
        Expanded(
          child: EdgeFade(
            top: 0,
            bottom: 24,
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(side, pad.top > 24 ? pad.top + 20 : 44, side, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Bleed(
                    by: side,
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: maxColumn),
                        child: const LiftBar(),
                      ),
                    ),
                  ),
                  for (final (k, w) in parts.indexed)
                    Arrive(
                      delay: Duration(milliseconds: 760 + 90 * k),
                      time: const Duration(milliseconds: 520),
                      dy: 22,
                      child: w,
                    ),
                ],
              ),
            ),
          ),
        ),
        SetupFooter(
          child: FilledButton(onPressed: onDone, child: const Text('Go to Home')),
        ),
      ],
    );
  }
}

/// The main button of a setup page, at the bottom of the screen.
class SetupFooter extends StatelessWidget {
  const SetupFooter({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final low = MediaQuery.paddingOf(context).bottom, side = sideFor(MediaQuery.sizeOf(context).width);
    return Padding(
      padding: EdgeInsets.fromLTRB(side, 0, side, low > 28 ? low : 28),
      child: SizedBox(width: double.infinity, child: child),
    );
  }
}
