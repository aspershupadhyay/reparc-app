import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/palette.dart';
import '../../core/tokens.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../data/workout_repository.dart';
import 'guide_controller.dart';
import 'record_moment.dart';
import 'live_stage.dart';
import 'session_editor.dart';
import 'set_dock.dart';

/// Focused full-screen workout (handbook 3.1 and 3.4).
///
/// Leaving this screen does not end the session. The tab bar shows a
/// control that returns here.
class LiveSessionScreen extends ConsumerWidget {
  const LiveSessionScreen({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = ref.watch(sessionProvider(id));
    final d = detail.value;
    final live = d != null && d.session.status.isLive;
    return Scaffold(
      body: AsyncBody(
        value: detail,
        builder: (d) {
          if (d == null) {
            return const _Gone(message: 'This workout was deleted.');
          }
          if (!d.session.status.isLive) {
            return _Gone(message: 'This workout is saved.', sessionId: id);
          }
          final mq = MediaQuery.of(context);
          // The clock and the bar stay pinned and fold to a slim row as the
          // sets scroll up, so the time is always in view.
          return CustomScrollView(
            slivers: [
              SliverPersistentHeader(
                pinned: true,
                delegate: LiveStageDelegate(
                  detail: d,
                  top: mq.padding.top,
                  textScale: mq.textScaler.scale(1),
                  size: mq.size,
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(Space.l, Space.l, Space.l, Space.xxl),
                sliver: SliverList.list(
                  children: [
                    SessionExerciseList(detail: d, live: true),
                    // When every set is done, the main button finishes the
                    // workout. Before that, ending early is a quiet choice.
                    if (d.exercises.isEmpty || nextSet(d) != null)
                      Padding(
                        padding: const EdgeInsets.only(top: Space.s),
                        child: TextButton(
                          style: TextButton.styleFrom(foregroundColor: context.pal.ink),
                          onPressed: () => _finish(context, ref, d),
                          child: const Text('Finish workout'),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
      bottomNavigationBar: live ? SetDock(detail: d, onFinish: () => _finish(context, ref, d)) : null,
    );
  }

  Future<void> _finish(BuildContext context, WidgetRef ref, SessionDetail d) async {
    final choice = await showAppSheet<String>(context, (_) => _FinishSheet(detail: d));
    if (choice == null || !context.mounted) return;
    final repo = ref.read(workoutRepoProvider);
    if (choice == 'discard') {
      // Nothing logged means nothing to lose: no second question.
      final ok =
          d.completedSets == 0 ||
          await confirmAction(
            context,
            title: 'Discard this workout?',
            body: 'This deletes the workout and all ${d.totalSets} sets. You cannot undo this.',
            confirmLabel: 'Discard',
            destructive: true,
          );
      if (!ok || !context.mounted) return;
      final done = await guardedWrite(context, () async {
        await repo.deleteSession(d.session.id);
        return true;
      });
      if (done == true && context.mounted) {
        context.go('/workout');
        showMessage(context, d.completedSets == 0 ? 'Workout ended. Nothing was saved.' : 'Workout discarded.');
      }
      return;
    }
    final finished = choice == 'finish';
    final done = await guardedWrite(context, () async {
      await repo.end(d.session.id, finished: finished);
      return true;
    });
    if (done == true && finished && ref.read(currentSettingsProvider).guideOn) {
      ref.read(guideProvider.notifier).workoutSaved();
    }
    if (done == true && context.mounted) {
      // The PR moment comes before the saved workout (launch review).
      final records = await repo.newRecordsInSession(d.session.id);
      if (!context.mounted) return;
      if (records.isEmpty) unawaited(HapticFeedback.mediumImpact());
      await showRecordMoment(context, records);
      if (!context.mounted) return;
      context.go('/workout/session/${d.session.id}');
      showMessage(context, finished ? 'Workout saved.' : 'Workout saved as incomplete.');
    }
  }
}

class _Gone extends StatelessWidget {
  const _Gone({required this.message, this.sessionId});
  final String message;
  final String? sessionId;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(Space.xl),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(message, style: Theme.of(context).textTheme.titleMedium, textAlign: TextAlign.center),
            const SizedBox(height: Space.l),
            FilledButton(
              onPressed: () => context.go(sessionId == null ? '/workout' : '/workout/session/$sessionId'),
              child: Text(sessionId == null ? 'Back to Workout' : 'Open saved workout'),
            ),
          ],
        ),
      ),
    );
  }
}

class _FinishSheet extends StatelessWidget {
  const _FinishSheet({required this.detail});
  final SessionDetail detail;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final open = detail.totalSets - detail.completedSets;
    // A workout with no done sets is not saved: it would only add an empty
    // card to History (phone test, 2026-10-10).
    if (detail.completedSets == 0) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(Space.l, 0, Space.l, Space.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('No sets done yet', style: t.titleLarge),
            const SizedBox(height: Space.s),
            Text(
              'Tick a set when you finish it. A workout with no done sets is not saved to History.',
              style: t.bodyMedium,
            ),
            const SizedBox(height: Space.l),
            FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Keep going')),
            const SizedBox(height: Space.s),
            TextButton(
              onPressed: () => Navigator.pop(context, 'discard'),
              style: TextButton.styleFrom(foregroundColor: context.pal.error),
              child: const Text('End without saving'),
            ),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.l, 0, Space.l, Space.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Finish workout', style: t.titleLarge),
          SizedBox(height: Space.s),
          Text(
            '${detail.completedSets} of ${detail.totalSets} sets done in ${detail.workExercises} '
            'exercise${detail.workExercises == 1 ? '' : 's'}.'
            '${open > 0 ? ' Sets that are not done stay in the record as not done.' : ''}',
            style: t.bodyMedium,
          ),
          const SizedBox(height: Space.l),
          FilledButton(onPressed: () => Navigator.pop(context, 'finish'), child: const Text('Finish and save')),
          const SizedBox(height: Space.s),
          OutlinedButton(
            onPressed: () => Navigator.pop(context, 'incomplete'),
            child: const Text('Save as incomplete'),
          ),
          const SizedBox(height: Space.s),
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Keep going')),
          TextButton(
            onPressed: () => Navigator.pop(context, 'discard'),
            style: TextButton.styleFrom(foregroundColor: context.pal.error),
            child: const Text('Discard workout'),
          ),
        ],
      ),
    );
  }
}
