import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/charts.dart';
import '../../core/format.dart';
import '../../core/widgets.dart';
import '../../data/providers.dart';
import '../../domain/plates.dart';
import 'live_set.dart';
import 'loaded_bar.dart';
import 'rack_parts.dart';

/// The bar for the set on the dials, large, with the plates of this gym
/// (handbook 4.15). A plate that is taken is tapped off, and the bar is
/// loaded without it.
Future<void> showPlates(BuildContext context, LiveSet live) =>
    showAppSheet<void>(context, (_) => _PlateSheet(live: live));

class _PlateSheet extends ConsumerWidget {
  const _PlateSheet({required this.live});
  final LiveSet live;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme, settings = ref.watch(currentSettingsProvider);
    final unit = live.unit, bar = settings.barFor(live.kind, unit), total = live.load ?? bar;
    final load = loadBar(total, bar: bar, plates: settings.platesFor(unit));
    return SheetBody(
      title: fmtWithUnit(total, unit, maxDecimals: 2),
      children: [
        Bleed(
          child: LoadedBar(kind: live.kind, unit: unit, load: load, effort: live.effort),
        ),
        const SizedBox(height: 4),
        Text(barText(load, unit), textAlign: TextAlign.center, style: t.titleMedium),
        const SizedBox(height: 18),
        Semantics(header: true, child: Text('Plates in your gym', style: t.titleMedium)),
        Text('Tap one that is taken or missing.', style: t.bodySmall),
        MyRack(unit: unit),
        const SizedBox(height: 14),
        Semantics(header: true, child: Text('Your bar', style: t.titleMedium)),
        const SizedBox(height: 8),
        BarTabs(kind: live.kind, unit: unit),
      ],
    );
  }
}
