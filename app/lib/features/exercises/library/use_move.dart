import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets.dart';
import '../../../data/providers.dart';
import '../../workout/start_workout.dart';

/// Adds a built-in or library movement to the live workout, or starts a
/// workout with it. One exercise row per [catalogId] keeps its history
/// together.
Future<void> useMove(
  BuildContext context,
  WidgetRef ref, {
  required String catalogId,
  required String name,
  String? equipment,
  String? muscles,
  String? liveId,
}) async {
  final repo = ref.read(workoutRepoProvider);
  final exId = await guardedWrite(
    context,
    () => repo.ensureCatalogExercise(catalogId: catalogId, name: name, equipment: equipment, targetMuscles: muscles),
  );
  if (exId == null || !context.mounted) return;
  await useExercise(context, ref, exerciseId: exId, liveId: liveId);
}

/// [useMove] for an exercise that is already saved.
Future<void> useExercise(BuildContext context, WidgetRef ref, {required String exerciseId, String? liveId}) async {
  if (liveId == null) return startWorkout(context, ref, firstExerciseId: exerciseId);
  final repo = ref.read(workoutRepoProvider);
  final ok = await guardedWrite(context, () async => repo.addExerciseWithSets(liveId, exerciseId));
  if (ok == null || !context.mounted) return;
  // Opened from the live workout: go back to it instead of stacking a copy.
  if (GoRouterState.of(context).uri.path.startsWith('/learn/')) {
    context.pop();
  } else {
    await context.push('/live/$liveId');
  }
}
