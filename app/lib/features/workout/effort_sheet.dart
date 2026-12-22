import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/chalk.dart';
import '../../core/motion.dart';
import '../../core/palette.dart';
import '../../core/tokens.dart';
import '../../core/widgets.dart';
import '../../domain/load.dart';

/// Asks how hard a whole workout or run was, 0 to 10 (Foster 2001). Returns
/// the answer, or null when the person closes the sheet.
Future<int?> showEffortSheet(BuildContext context, {int? now}) =>
    showAppSheet<int>(context, (_) => _EffortSheet(now: now));

class _EffortSheet extends StatefulWidget {
  const _EffortSheet({this.now});
  final int? now;

  @override
  State<_EffortSheet> createState() => _EffortSheetState();
}

class _EffortSheetState extends State<_EffortSheet> {
  late int? _v = widget.now;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.gutter, Space.xl, Space.gutter, Space.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(header: true, child: Text('How hard was all of it?', style: t.titleLarge)),
          const SizedBox(height: 2),
          Text('The whole workout, not the last set.', style: t.bodySmall),
          const SizedBox(height: Space.xl),
          EffortScale(value: _v, onChanged: (v) => setState(() => _v = v)),
          const SizedBox(height: Space.xl),
          FilledButton(onPressed: _v == null ? null : () => Navigator.pop(context, _v), child: const Text('Save')),
        ],
      ),
    );
  }
}

/// Eleven steps that climb from rest to maximal. Slide or tap.
class EffortScale extends StatelessWidget {
  const EffortScale({super.key, required this.value, required this.onChanged});
  final int? value;
  final ValueChanged<int> onChanged;

  void _set(double dx, double width) {
    final v = (dx / width * 11).floor().clamp(0, 10);
    if (v == value) return;
    HapticFeedback.selectionClick();
    onChanged(v);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final v = value;
    return Semantics(
      slider: true,
      label: 'Effort, 0 to 10',
      value: v == null ? 'No answer' : '$v, ${effortWords[v]}',
      increasedValue: '${math.min(10, (v ?? -1) + 1)}',
      decreasedValue: '${math.max(0, (v ?? 1) - 1)}',
      onIncrease: () => onChanged(math.min(10, (v ?? -1) + 1)),
      onDecrease: () => onChanged(math.max(0, (v ?? 1) - 1)),
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          BigNumber(value: v == null ? '–' : '$v', caption: v == null ? 'Slide or tap' : effortWords[v]),
          const SizedBox(height: Space.l),
          LayoutBuilder(
            builder: (context, box) => GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (d) => _set(d.localPosition.dx, box.maxWidth),
              onHorizontalDragUpdate: (d) => _set(d.localPosition.dx, box.maxWidth),
              child: SizedBox(
                height: 96,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (var i = 0; i <= 10; i++)
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 2),
                          child: AnimatedContainer(
                            duration: motionOf(context, Motion.standard),
                            curve: Motion.glide,
                            height: 14.0 + i * 8 + (i == v ? 2 : 0),
                            decoration: BoxDecoration(
                              color: v != null && i <= v ? p.ink : p.track,
                              borderRadius: BorderRadius.circular(5),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
