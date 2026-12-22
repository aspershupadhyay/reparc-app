import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/palette.dart';
import '../../core/theme.dart';
import '../../core/tokens.dart';
import '../../core/widgets.dart';
import '../../data/providers.dart';
import '../../data/workout_repository.dart';
import '../../domain/plates.dart';
import 'live_set.dart';
import 'loaded_bar.dart';

/// Opens the plates for the set on the dials and saves the weight the user
/// takes back (handbook 4.15).
Future<void> editPlates(BuildContext context, WidgetRef ref, LiveSet live, SessionDetail detail) async {
  final settings = ref.read(currentSettingsProvider);
  final total = await showPlateSheet(
    context,
    kind: live.kind,
    unit: live.unit,
    total: live.load ?? settings.barFor(live.kind, live.unit),
    best: live.memory?.unit == live.unit ? live.memory?.bestEstimate : null,
  );
  if (total == null || total == live.load || !context.mounted) return;
  final draft = ref.read(liveDraftProvider.notifier);
  final rest = detail.session.restStartedAt;
  if (rest != null) draft.pick(live.set.id, rest);
  draft.turn(live.set.id, load: total);
  await guardedWrite(context, () => saveDials(ref, live, load: total));
}

/// The bar, large, with the plates to put on it. Returns the new weight, or
/// null when the user closes it.
Future<double?> showPlateSheet(
  BuildContext context, {
  required LoadKind kind,
  required String unit,
  required double total,
  double? best,
}) => showAppSheet<double>(context, (_) => PlateSheet(kind: kind, unit: unit, total: total, best: best));

class PlateSheet extends ConsumerStatefulWidget {
  const PlateSheet({super.key, required this.kind, required this.unit, required this.total, this.best});
  final LoadKind kind;
  final String unit;
  final double total;
  final double? best;

  @override
  ConsumerState<PlateSheet> createState() => _PlateSheetState();
}

class _PlateSheetState extends ConsumerState<PlateSheet> {
  /// Plates on one side. Null follows the weight that was asked for, until
  /// the user puts one on or takes one off.
  List<double>? _side;

  String get _unit => widget.unit;

  void _change(List<double> side) {
    unawaited(HapticFeedback.lightImpact());
    setState(() => _side = side..sort((a, b) => b.compareTo(a)));
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final p = context.pal;
    const d = Palette.dark;
    final settings = ref.watch(currentSettingsProvider);
    final repo = ref.read(settingsRepoProvider);
    final bar = settings.barFor(widget.kind, _unit);
    final have = settings.platesFor(_unit);
    final off = settings.platesOff[_unit] ?? const <double>{};
    final asked = loadBar(widget.total, bar: bar, plates: have);
    final side = _side ?? asked.perSide;
    final total = bar + side.fold(0.0, (a, x) => a + x) * 2;
    final load = _side == null ? asked : BarLoad(bar: bar, perSide: side, total: total, missing: 0);
    final best = widget.best;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(Space.l, 0, Space.l, Space.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Plates', style: t.titleLarge),
          const SizedBox(height: Space.m),
          Container(
            decoration: BoxDecoration(color: d.panel, borderRadius: Radii.large),
            padding: const EdgeInsets.fromLTRB(Space.s, Space.l, Space.s, Space.l),
            child: Column(
              children: [
                LoadedBar(
                  kind: widget.kind,
                  unit: _unit,
                  load: load,
                  effort: best == null || best <= 0 ? 0 : total / best,
                  height: 128,
                ),
                const SizedBox(height: Space.m),
                Text(
                  fmtWithUnit(_side == null && !asked.exact ? widget.total : total, _unit, maxDecimals: 2),
                  style: t.displaySmall?.tabular.copyWith(color: d.onPanel),
                ),
                const SizedBox(height: 2),
                Text(
                  barText(load, _unit),
                  style: t.bodyMedium?.tabular.copyWith(color: d.onPanelSoft),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
          const SizedBox(height: Space.l),
          Text('Add a pair', style: t.labelMedium),
          const SizedBox(height: Space.s),
          Wrap(
            spacing: Space.s,
            runSpacing: Space.s,
            children: [
              for (final w in have)
                PlateCoin(
                  weight: w,
                  unit: _unit,
                  onTap: side.length >= 10 ? null : () => _change([...side, w]),
                ),
            ],
          ),
          const SizedBox(height: Space.s),
          Row(
            children: [
              TextButton(
                onPressed: side.isEmpty ? null : () => _change([...side]..removeLast()),
                child: Text(side.isEmpty ? 'Take off a pair' : 'Take off ${plateText(side.last)}'),
              ),
              TextButton(
                onPressed: side.isEmpty ? null : () => _change([]),
                child: const Text('Empty the bar'),
              ),
            ],
          ),
          const SizedBox(height: Space.s),
          FilledButton(
            onPressed: () => Navigator.pop(context, total),
            child: Text('Use ${fmtWithUnit(total, _unit, maxDecimals: 2)}'),
          ),
          const SizedBox(height: Space.xl),
          Text('Bar', style: t.labelMedium),
          const SizedBox(height: Space.s),
          Wrap(
            spacing: Space.s,
            runSpacing: Space.s,
            children: [
              for (final b in {bar, ...barChoices[_unit]!}.toList()..sort((a, b) => b.compareTo(a)))
                ChoiceChip(
                  label: Text(fmtWithUnit(b, _unit)),
                  selected: b == bar,
                  onSelected: (_) => guardedWrite(context, () => repo.setBar(widget.kind, _unit, b)),
                ),
            ],
          ),
          const SizedBox(height: Space.l),
          Text('Plates your gym has', style: t.labelMedium),
          const SizedBox(height: Space.s),
          Wrap(
            spacing: Space.s,
            runSpacing: Space.s,
            children: [
              for (final w in plateSets[_unit]!)
                FilterChip(
                  label: Text(plateText(w)),
                  selected: !off.contains(w),
                  onSelected: (on) => guardedWrite(
                    context,
                    () => repo.setPlatesOff(_unit, on ? ({...off}..remove(w)) : {...off, w}),
                  ),
                ),
            ],
          ),
          if (best != null) ...[
            const SizedBox(height: Space.l),
            Text(
              'The bar bends as the weight gets close to your best estimate, ${fmtWithUnit(best, _unit)}.',
              style: t.bodySmall?.copyWith(color: p.inkSoft),
            ),
          ],
        ],
      ),
    );
  }
}

/// One plate, seen from the front: its colour, its size, and its weight.
class PlateCoin extends StatelessWidget {
  const PlateCoin({super.key, required this.weight, required this.unit, this.onTap});
  final double weight;
  final String unit;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final p = context.pal;
    final c = PlateColors.of(weight, unit);
    final biggest = plateSets[unit]!.first;
    final size = 44 + 16 * (weight / biggest).clamp(0.0, 1.0);
    return Semantics(
      button: true,
      enabled: onTap != null,
      label: 'Add a pair of ${plateText(weight)} $unit',
      excludeSemantics: true,
      child: InkResponse(
        onTap: onTap,
        radius: 34,
        child: SizedBox.square(
          dimension: 60,
          child: Center(
            child: Container(
              width: size,
              height: size,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: c,
                shape: BoxShape.circle,
                border: Border.all(color: p.ink.withValues(alpha: 0.18), width: 1.5),
              ),
              child: Text(
                plateText(weight),
                style: t.labelMedium?.weight(FontWeight.w700).tabular.copyWith(color: p.on(c)),
                textScaler: TextScaler.noScaling,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
