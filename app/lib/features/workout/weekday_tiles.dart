import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/chalk.dart';
import '../../core/motion.dart';
import '../../core/palette.dart';
import '../../core/tokens.dart';
import '../../domain/week_plan.dart';

/// Seven tall tiles, Monday first. Any number can be on.
class WeekdayTiles extends StatelessWidget {
  const WeekdayTiles({super.key, required this.days, required this.onChanged});

  /// 1 is Monday.
  final Set<int> days;
  final ValueChanged<Set<int>> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.pal, t = Theme.of(context).textTheme;
    return Row(
      children: [
        for (var d = 1; d <= 7; d++) ...[
          if (d > 1) const SizedBox(width: 6),
          Expanded(
            child: Semantics(
              button: true,
              toggled: days.contains(d),
              label: weekdayNames[d - 1],
              excludeSemantics: true,
              child: Pressable(
                scale: 0.93,
                onTap: () {
                  HapticFeedback.selectionClick();
                  onChanged(days.contains(d) ? ({...days}..remove(d)) : {...days, d});
                },
                child: AspectRatio(
                  aspectRatio: 1 / 1.5,
                  child: AnimatedContainer(
                    duration: motionOf(context, const Duration(milliseconds: 220)),
                    curve: Motion.glide,
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    decoration: BoxDecoration(
                      color: days.contains(d) ? p.ink : p.ink.withValues(alpha: 0),
                      borderRadius: Radii.medium,
                      border: Border.all(color: days.contains(d) ? p.ink : p.track, width: 2),
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        weekdayShort(d),
                        style: t.titleMedium?.copyWith(color: days.contains(d) ? p.inverse : p.ink),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
