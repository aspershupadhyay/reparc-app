import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/chalk.dart';
import '../exercises/exercise_finder.dart';
import 'history_view.dart';
import 'plan_view.dart';

enum WorkoutView {
  plan('Plan'),
  exercises('Exercises'),
  history('History');

  const WorkoutView(this.label);
  final String label;
}

/// The view the Workout tab shows. Other screens set it before they open
/// the tab.
class WorkoutViewChoice extends Notifier<WorkoutView> {
  @override
  WorkoutView build() => WorkoutView.plan;
  void show(WorkoutView v) => state = v;
}

final workoutViewProvider = NotifierProvider<WorkoutViewChoice, WorkoutView>(WorkoutViewChoice.new);

/// Workout tab: what to do next, how to do any exercise, and what was done
/// (handbook 4.1).
class WorkoutScreen extends ConsumerStatefulWidget {
  const WorkoutScreen({super.key});

  @override
  ConsumerState<WorkoutScreen> createState() => _WorkoutScreenState();
}

class _WorkoutScreenState extends ConsumerState<WorkoutScreen> {
  final _scroll = ScrollController();

  /// The tab itself opens without a move.
  bool _still = true;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final view = ref.watch(workoutViewProvider);
    ref.listen(workoutViewProvider, (_, _) {
      _still = false;
      if (_scroll.hasClients) _scroll.jumpTo(0);
    });
    return AppPage(
      title: 'Workout',
      controller: _scroll,
      slivers: [
        SliverToBoxAdapter(
          child: TextTabs<WorkoutView>(
            values: WorkoutView.values,
            selected: view,
            label: (v) => v.label,
            // The body stands right under the words.
            bottom: view == WorkoutView.exercises ? 6 : 20,
            onChanged: ref.read(workoutViewProvider.notifier).show,
          ),
        ),
        SwapSliver(
          key: ValueKey(view),
          still: _still,
          sliver: switch (view) {
            WorkoutView.plan => const SliverToBoxAdapter(child: PlanView()),
            WorkoutView.exercises => const ExerciseFinder(),
            WorkoutView.history => const SliverToBoxAdapter(child: HistoryView()),
          },
        ),
      ],
    );
  }
}
