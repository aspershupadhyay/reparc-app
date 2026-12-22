import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/chalk.dart';
import '../core/dates.dart';
import '../core/format.dart';
import '../core/icons.dart';
import '../core/palette.dart';
import '../core/theme.dart';
import '../core/tokens.dart';
import '../data/database.dart';
import '../data/models.dart';
import '../data/providers.dart';
import '../domain/track.dart';
import '../features/workout/session_clock.dart';
import 'activity_format.dart';
import 'track_screen.dart';

/// Run, Walk, Ride: three equal buttons on the Workout tab. While one
/// records, a line shows its time and opens it (handbook 4.14).
class ActivityStartRow extends ConsumerWidget {
  const ActivityStartRow({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.pal;
    final t = Theme.of(context).textTheme;
    final live = ref.watch(liveActivityProvider).value;
    if (live != null) return LiveActivityCard(activity: live);
    return Row(
      children: [
        for (final (i, k) in ActivityKind.values.indexed) ...[
          if (i > 0) const SizedBox(width: Space.s),
          Expanded(
            child: Pressable(
              label: 'Record a ${k.label.toLowerCase()} with GPS',
              onTap: () => startActivity(context, ref, k),
              child: Container(
                constraints: const BoxConstraints(minHeight: minTarget),
                alignment: Alignment.center,
                decoration: BoxDecoration(color: p.surfaceAlt, borderRadius: BorderRadius.circular(24)),
                child: Text(k.label, style: t.labelMedium),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// The activity being recorded, as one quiet line: what, how long, and a
/// way back to it.
class LiveActivityCard extends ConsumerWidget {
  const LiveActivityCard({super.key, required this.activity});
  final GpsActivity activity;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final paused = activity.status == ActivityStatus.paused;
    return LineRow(
      title: activity.name,
      sub: paused ? 'Paused' : 'Recording',
      strong: true,
      last: true,
      chevron: true,
      semanticLabel: '${activity.name}, ${paused ? 'paused' : 'recording'}. Open',
      onTap: () => context.push('/track/${activity.id}'),
      trail: Ticker1s(
        builder: (_) => Text(
          fmtActivityTime(ref.read(activityRepoProvider).elapsed(activity)),
          style: t.titleMedium?.tabular,
        ),
      ),
    );
  }
}

/// A saved activity in History, as a plain row.
class ActivityHistoryCard extends ConsumerWidget {
  const ActivityHistoryCard({super.key, required this.activity});
  final GpsActivity activity;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unit = ref.watch(currentSettingsProvider).distanceUnit;
    final a = activity;
    final d = localDayOfInstant(a.startedAt, a.utcOffsetMinutes);
    final distance = a.distanceM == null ? null : distanceParts(a.distanceM!, unit);
    final moving = a.movingSec == null ? null : Duration(seconds: a.movingSec!);
    final pace = a.distanceM == null || moving == null || moving.inSeconds == 0 || a.distanceM! < 10
        ? null
        : paceOrSpeed(a.kind, metresPerSec: a.distanceM! / moving.inSeconds, unit: unit);
    return LineRow(
      title: a.name,
      sub: metaLine([
        fmtDayMonth(d),
        if (distance != null) '${distance.$1} ${distance.$2}',
        if (moving != null) fmtActivityTime(moving),
        if (pace != null) '${pace.$1} ${pace.$2}',
      ]),
      trail: AppIcon(AppGlyph.next, size: 18, color: context.pal.inkSoft),
      semanticLabel: [
        a.name,
        fmtDayLong(d),
        if (distance != null) '${distance.$1} ${distance.$2}',
        if (moving != null) speakDuration(moving),
      ].join(', '),
      onTap: () => context.push('/workout/activity/${a.id}'),
    );
  }
}
