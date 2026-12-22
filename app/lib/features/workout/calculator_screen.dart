import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/chalk.dart';
import '../../core/charts.dart';
import '../../core/dial.dart';
import '../../core/format.dart';
import '../../core/palette.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/providers.dart';
import '../../domain/plates.dart';
import '../../domain/strength.dart';
import '../analytics/parts.dart' show HowMark;
import 'loaded_bar.dart';
import 'rack_parts.dart';

/// Turn the dial to a weight and see the plates for it.
class PlateCalculatorScreen extends ConsumerStatefulWidget {
  const PlateCalculatorScreen({super.key});

  @override
  ConsumerState<PlateCalculatorScreen> createState() => _PlateCalculatorScreenState();
}

class _PlateCalculatorScreenState extends ConsumerState<PlateCalculatorScreen> {
  double? _total;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme, s = ref.watch(currentSettingsProvider), unit = s.loadUnit;
    final bar = s.barFor(LoadKind.barbell, unit), lb = unit == 'lb', step = defaultStep(unit), top = lb ? 660.0 : 300.0;
    final total = [_total ?? (lb ? 135.0 : 60.0), bar].reduce((a, b) => a > b ? a : b);
    final load = loadBar(total, bar: bar, plates: s.platesFor(unit));
    return AppPage(
      title: 'Plate calculator',
      back: true,
      children: [
        const PageTitle('Plate calculator'),
        const SizedBox(height: 22),
        Bleed(
          child: LoadedBar(kind: LoadKind.barbell, unit: unit, load: load, height: 168),
        ),
        const SizedBox(height: 8),
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 24),
          child: Semantics(
            liveRegion: true,
            child: Text(barText(load, unit), style: t.titleMedium?.tabular, textAlign: TextAlign.center),
          ),
        ),
        const SizedBox(height: 14),
        StepDial(
          key: ValueKey((unit, bar)),
          label: 'Total, $unit',
          value: total,
          start: total,
          stops: [for (var v = bar; v <= top; v += step) v],
          min: bar,
          max: lb ? 1100 : 500,
          round: 0.25,
          format: plateText,
          speak: (v) => '${plateText(v)} $unit',
          onChanged: (v) => setState(() => _total = v),
          onSettled: (v) => setState(() => _total = v),
        ),
        const SectionTitle('Bar', bottom: 6),
        BarTabs(kind: LoadKind.barbell, unit: unit),
        const SectionTitle('Plates in your gym', sub: 'Tap one to take it off the rack.'),
        const SizedBox(height: 10),
        MyRack(unit: unit),
        const SectionTitle('Find a weight'),
        LineRow(
          title: 'From a set you did',
          sub: 'Your estimated max, and the weight for any reps',
          chevron: true,
          last: true,
          onTap: () => context.push('/workout/calculator/max'),
        ),
      ],
    );
  }
}

/// From one hard set: the estimated max for one rep, and the weight for any
/// number of reps (domain/strength.dart).
class MaxCalculatorScreen extends ConsumerStatefulWidget {
  const MaxCalculatorScreen({super.key});

  @override
  ConsumerState<MaxCalculatorScreen> createState() => _MaxCalculatorScreenState();
}

class _MaxCalculatorScreenState extends ConsumerState<MaxCalculatorScreen> {
  double? _load;
  int _reps = 8, _left = 0;

  static const _table = [1, 2, 3, 5, 6, 8, 10, 12, 15];

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme, unit = ref.watch(currentSettingsProvider).loadUnit, lb = unit == 'lb';
    final step = defaultStep(unit), load = _load ?? (lb ? 135.0 : 60.0);
    final max = estimateOneRepMax(load, _reps, rir: _left)!;
    String weight(int reps) => '${plateText(roundDownToStep(loadForReps(max, reps), step))} $unit';
    return AppPage(
      title: 'From a set you did',
      back: true,
      children: [
        const PageTitle('From a set you did', sub: 'Use a hard set from the last week or two.'),
        const SizedBox(height: 22),
        Row(
          children: [
            Expanded(
              flex: 3,
              child: StepDial(
                label: 'Weight, $unit',
                value: load,
                start: load,
                stops: [for (var v = step; v <= (lb ? 660 : 300); v += step) v],
                min: 0.25,
                max: lb ? 1100 : 500,
                round: 0.25,
                format: plateText,
                speak: (v) => '${plateText(v)} $unit',
                onChanged: (v) => setState(() => _load = v),
                onSettled: (v) => setState(() => _load = v),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 2,
              child: StepDial(
                label: 'Reps',
                value: _reps.toDouble(),
                start: 8,
                stops: [for (var i = 1; i <= 20; i++) i.toDouble()],
                round: 1,
                spacing: 60,
                format: (v) => '${v.round()}',
                speak: (v) => '${v.round()} reps',
                onChanged: (v) => setState(() => _reps = v.round()),
                onSettled: (v) => setState(() => _reps = v.round()),
              ),
            ),
          ],
        ),
        const SizedBox(height: 22),
        Text('How many more could you have done?', style: t.titleSmall),
        const SizedBox(height: 10),
        PillTabs<int>(
          values: const [0, 1, 2, 3, 4],
          selected: _left,
          label: (v) => v == 0 ? 'None' : '$v',
          onChanged: (v) => setState(() => _left = v),
        ),
        const SizedBox(height: 34),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: BigNumber(
                value: fmtNum(max),
                unit: unit,
                caption: estimateIsReliable(_reps + _left)
                    ? 'Estimated max for one rep'
                    : 'Estimated max for one rep. Over 10 reps it is a rough guess',
              ),
            ),
            Transform.translate(offset: const Offset(12, 0), child: const HowMark('strength')),
          ],
        ),
        const SectionTitle('The most you could lift', sub: 'To train, stop one to three reps before that.'),
        for (final (i, r) in _table.indexed)
          LineRow(
            title: r == 1 ? 'Once' : '$r times',
            sub: '${(loadForReps(max, r) / max * 100).round()}% of your max',
            value: weight(r),
            last: i == _table.length - 1,
          ),
        const SizedBox(height: 20),
        Text(
          'Rounded down to the next ${plateText(step)} $unit.',
          style: t.bodySmall?.copyWith(color: context.pal.inkSoft),
        ),
      ],
    );
  }
}
