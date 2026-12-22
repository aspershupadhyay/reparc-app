import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/chalk.dart';
import '../../core/motion.dart';
import '../../core/palette.dart';
import '../../core/tokens.dart';
import '../../core/widgets.dart';
import '../../data/providers.dart';
import '../../domain/readiness.dart';
import 'insight_data.dart';

/// The morning check-in: four taps. The questions follow a short wellness
/// questionnaire used with athletes (McLean et al. 2010).
Future<void> showCheckIn(BuildContext context, {CheckIn? now}) =>
    showAppSheet<void>(context, (_) => _CheckInSheet(now: now));

const _questions = [
  ('Energy', ['Very tired', 'Tired', 'Normal', 'Fresh', 'Very fresh']),
  ('Sleep', ['Hardly slept', 'Restless', 'Fair', 'Good', 'Very good']),
  ('Muscles', ['Very sore', 'Sore', 'A little sore', 'Good', 'Feel great']),
  ('Mood', ['Very stressed', 'Stressed', 'Normal', 'Relaxed', 'Very relaxed']),
];

class _CheckInSheet extends ConsumerStatefulWidget {
  const _CheckInSheet({this.now});
  final CheckIn? now;

  @override
  ConsumerState<_CheckInSheet> createState() => _CheckInSheetState();
}

class _CheckInSheetState extends ConsumerState<_CheckInSheet> {
  late final List<int?> _a = switch (widget.now) {
    final c? => [c.energy, c.sleep, c.soreness, c.mood],
    _ => [null, null, null, null],
  };
  late bool _unwell = widget.now?.unwell ?? false;
  bool _saving = false;

  Future<void> _save() async {
    setState(() => _saving = true);
    final ok = await guardedWrite(context, () async {
      await ref
          .read(bodyRepoProvider)
          .saveCheckIn(
            CheckIn(
              day: ref.read(todayProvider),
              energy: _a[0]!,
              sleep: _a[1]!,
              soreness: _a[2]!,
              mood: _a[3]!,
              unwell: _unwell,
            ),
          );
      return true;
    });
    if (!mounted) return;
    if (ok != true) return setState(() => _saving = false);
    unawaited(HapticFeedback.mediumImpact());
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(Space.gutter, Space.xl, Space.gutter, Space.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(header: true, child: Text('How are you today?', style: t.titleLarge)),
          const SizedBox(height: Space.s),
          for (final (i, (name, words)) in _questions.indexed)
            FiveSteps(
              label: name,
              words: words,
              value: _a[i],
              onChanged: (v) => setState(() => _a[i] = v),
            ),
          SwitchRow(
            title: 'I feel unwell',
            sub: 'Ill, or in pain that is not normal soreness',
            value: _unwell,
            onChanged: (v) => setState(() => _unwell = v),
            last: true,
          ),
          const SizedBox(height: Space.l),
          FilledButton(onPressed: _a.contains(null) || _saving ? null : _save, child: const Text('Save')),
        ],
      ),
    );
  }
}

/// One question with five answers on a line. The word for the chosen answer
/// shows beside the question.
class FiveSteps extends StatelessWidget {
  const FiveSteps({super.key, required this.label, required this.words, required this.value, required this.onChanged});
  final String label;
  final List<String> words;
  final int? value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final p = context.pal;
    return Padding(
      padding: const EdgeInsets.only(top: Space.l),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ExcludeSemantics(
            child: Row(
              children: [
                Expanded(child: Text(label, style: t.titleMedium)),
                AnimatedSwitcher(
                  duration: motionOf(context, Motion.standard),
                  child: Text(
                    value == null ? 'Tap one' : words[value! - 1],
                    key: ValueKey(value),
                    style: t.bodyMedium?.copyWith(color: value == null ? p.inkSoft : p.ink),
                  ),
                ),
              ],
            ),
          ),
          Row(
            children: [
              for (var v = 1; v <= 5; v++)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: value == v,
                    inMutuallyExclusiveGroup: true,
                    label: '$label: ${words[v - 1]}',
                    excludeSemantics: true,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        onChanged(v);
                      },
                      child: SizedBox(
                        height: 52,
                        child: Center(
                          child: AnimatedContainer(
                            duration: motionOf(context, Motion.expanded),
                            curve: Motion.seat,
                            width: value == v ? 40 : 12.0 + v * 3,
                            height: value == v ? 40 : 12.0 + v * 3,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: value == v ? p.ink : p.track,
                            ),
                            alignment: Alignment.center,
                            child: value == v ? Text('$v', style: t.labelMedium?.copyWith(color: p.inverse)) : null,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
