import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/chalk.dart';
import '../../core/tokens.dart';
import '../../data/providers.dart';
import '../../domain/guide.dart';
import '../workout/lock_alerts.dart';
import '../workout/voice.dart';
import 'me_parts.dart';

/// Me → Times and voice (handbook 4.13). Times first, in the order a workout
/// uses them, then the switches that make it run on its own, then the voice.
class TrainingScreen extends ConsumerWidget {
  const TrainingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(currentSettingsProvider);
    final repo = ref.read(settingsRepoProvider);
    String loadHint(LoadStyle l) => l == LoadStyle.pyramid
        ? 'Pyramid: +2.5 kg (5 lb) and 2 fewer reps each set'
        : 'Same weight and reps as the set before';
    return AppPage(
      title: 'Times and voice',
      back: true,
      children: [
        const PageTitle('Times and voice', bottom: Space.s),
        PickLine<int?>(
          title: 'Each warm-up move',
          sub: 'Timed moves keep their time. Auto: 3 s a rep',
          value: s.warmupSec,
          items: const [(null, 'Auto'), (20, '20 s'), (30, '30 s'), (45, '45 s'), (60, '1 min')],
          onChanged: repo.setWarmupSec,
        ),
        PickLine<int?>(
          title: 'Rest after warm-up',
          sub: 'No rest between warm-up moves',
          value: s.warmupRestSec,
          items: const [(null, '1 min'), (30, '30 s'), (90, '1:30'), (120, '2 min'), (180, '3 min')],
          onChanged: repo.setWarmupRestSec,
        ),
        PickLine<int?>(
          title: 'Each set',
          sub: 'Timed sets keep their time. Auto: 3 s a rep',
          value: s.setSec,
          items: const [(null, 'Auto'), (30, '30 s'), (45, '45 s'), (60, '1 min'), (90, '1:30')],
          onChanged: repo.setSetSec,
        ),
        PickLine<int?>(
          title: 'Rest between sets',
          sub: 'Auto: the plan\'s rest, else 90 s',
          value: s.restAfterSetSec,
          items: const [
            (null, 'Auto'),
            (30, '30 s'),
            (45, '45 s'),
            (60, '1 min'),
            (90, '1:30'),
            (120, '2 min'),
            (180, '3 min'),
          ],
          onChanged: repo.setRestAfterSet,
        ),
        PickLine<LoadStyle>(
          title: 'Next set',
          sub: loadHint(s.loadStyle),
          note: 'The next set is filled in from the set before. You can change it, and it is not marked done.',
          value: s.loadStyle,
          items: const [(LoadStyle.same, 'Same'), (LoadStyle.pyramid, 'Pyramid')],
          hint: loadHint,
          onChanged: repo.setLoadStyle,
          last: true,
        ),
        const SectionTitle('Run on its own'),
        SwitchRow(
          title: 'End each set on time',
          sub: 'Off: tap Set done',
          value: s.finishRepSets,
          onChanged: repo.setFinishRepSets,
        ),
        SwitchRow(
          title: 'Start the next set when rest ends',
          sub: 'After a 3-2-1. Off: tap Start set',
          value: s.autoStartSets,
          onChanged: repo.setAutoStartSets,
          last: true,
        ),
        const SectionTitle('Voice'),
        PickLine<String>(
          title: 'Speaker',
          sheetTitle: 'Who speaks',
          value: s.voice,
          items: const [('charlie', 'Charlie'), ('matilda', 'Matilda'), ('off', 'Off')],
          onChanged: (v) {
            ref.read(voicePlayerProvider).say(v, Clips.set(1));
            return repo.setVoice(v);
          },
        ),
        SwitchRow(
          title: 'Speak when locked',
          sub: 'The same voice as notifications. Android also shows the clock',
          value: s.lockAlerts,
          onChanged: repo.setLockAlerts,
        ),
        if (s.lockAlerts) const OnTimeTile(),
        for (final (cue, title, sub) in const [
          (Cue.halfway, 'Halfway', 'In timed sets of 30 s or more'),
          (Cue.tenLeft, 'Ten seconds left', 'Before a rest ends'),
          (Cue.countdown, '3-2-1 countdown', 'Before a rest or a timed set ends'),
          (Cue.end, 'End of rest and set', 'Says "Rest is up" and "Time, good set"'),
        ])
          SwitchRow(
            title: title,
            sub: sub,
            value: s.cues.contains(cue),
            onChanged: (v) => repo.setCue(cue, v),
            last: cue == Cue.end,
          ),
      ],
    );
  }
}

/// Shown only when Android does not let alerts fire on the second.
class OnTimeTile extends ConsumerStatefulWidget {
  const OnTimeTile({super.key});

  @override
  ConsumerState<OnTimeTile> createState() => _OnTimeTileState();
}

class _OnTimeTileState extends ConsumerState<OnTimeTile> {
  bool? _onTime;
  AppLifecycleListener? _life;

  @override
  void initState() {
    super.initState();
    _check();
    // The user comes back from Android's settings page.
    _life = AppLifecycleListener(onResume: _check);
  }

  @override
  void dispose() {
    _life?.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    final v = await ref.read(lockAlertsProvider).onTime();
    if (mounted) setState(() => _onTime = v);
  }

  @override
  Widget build(BuildContext context) {
    if (_onTime != false) return const SizedBox.shrink();
    return LineRow(
      title: 'On-time cues when locked',
      sub: 'Allow "Alarms & reminders" so the countdown is not late. Else only the main cues play',
      chevron: true,
      onTap: () => ref.read(lockAlertsProvider).askOnTime(),
    );
  }
}
