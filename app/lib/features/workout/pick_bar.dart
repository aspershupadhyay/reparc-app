import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../domain/plates.dart';
import 'loaded_bar.dart';
import 'next_up.dart';

/// The plates for [pick], from the person's own bar and plates.
BarLoad? barLoadOf(WidgetRef ref, DayPick pick) {
  final load = pick.load;
  if (load == null || !pick.kind.hasPlates) return null;
  final s = ref.watch(currentSettingsProvider);
  return loadBar(load, bar: s.barFor(pick.kind, pick.unit), plates: s.platesFor(pick.unit));
}

/// The suggested weight, drawn as the kit it sits on.
class PickBar extends ConsumerWidget {
  const PickBar(this.pick, {super.key, this.height = 168});
  final DayPick pick;
  final double height;

  @override
  Widget build(BuildContext context, WidgetRef ref) => LoadedBar(
    kind: pick.kind,
    unit: pick.unit,
    load: barLoadOf(ref, pick),
    weight: pick.load,
    effort: pick.effort,
    height: height,
  );
}
