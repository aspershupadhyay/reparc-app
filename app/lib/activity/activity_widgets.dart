import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/chalk.dart';
import '../core/theme.dart';
import '../data/database.dart';
import '../data/models.dart';
import '../data/providers.dart';
import '../features/workout/session_clock.dart';
import 'activity_format.dart';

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
