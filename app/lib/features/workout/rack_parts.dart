import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/widgets.dart';
import '../../data/providers.dart';
import '../../domain/plates.dart';
import 'plate_coin.dart';

/// The person's own rack. Tap a plate the gym does not have, or one someone
/// has taken, and every weight is worked out without it.
class MyRack extends ConsumerWidget {
  const MyRack({super.key, required this.unit});
  final String unit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final off = ref.watch(currentSettingsProvider).platesOff[unit] ?? const <double>{}, all = plateSets[unit]!;
    return PlateRack(
      unit: unit,
      have: {...all}.difference(off),
      onToggle: (w) {
        final put = off.contains(w);
        if (!put && all.length - off.length <= 1) {
          showMessage(context, 'Keep at least one pair of plates');
          return;
        }
        guardedWrite(
          context,
          () => ref.read(settingsRepoProvider).setPlatesOff(unit, put ? ({...off}..remove(w)) : {...off, w}),
        );
      },
    );
  }
}

/// The bar the person lifts with.
class BarTabs extends ConsumerWidget {
  const BarTabs({super.key, required this.kind, required this.unit});
  final LoadKind kind;
  final String unit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bar = ref.watch(currentSettingsProvider).barFor(kind, unit);
    return PillTabs<double>(
      values: {bar, ...barChoices[unit]!}.toList()..sort((a, b) => b.compareTo(a)),
      selected: bar,
      label: (b) => '${plateText(b)} $unit',
      onChanged: (b) => guardedWrite(context, () => ref.read(settingsRepoProvider).setBar(kind, unit, b)),
    );
  }
}
