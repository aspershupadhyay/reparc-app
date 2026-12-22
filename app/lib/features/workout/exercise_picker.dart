import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/chalk.dart';
import '../../core/icons.dart';
import '../../core/tokens.dart';
import '../../core/widgets.dart';
import '../../data/providers.dart';
import '../exercises/exercise_finder.dart';
import '../exercises/library/library.dart';
import '../exercises/library/move_groups.dart';

/// Picks a built-in or custom exercise, or creates one without leaving
/// the workout (handbook 4.2). Returns the exercise row id.
Future<String?> pickExercise(BuildContext context, {String title = 'Add exercise'}) => showAppSheet<String>(
  context,
  (_) => Consumer(
    builder: (context, ref, _) => _PickSheet(
      title: title,
      onPick: (m) async {
        final id = await _exerciseRowFor(context, ref, m);
        if (id != null && context.mounted) Navigator.pop(context, id);
      },
      onPickOwn: (id) => Navigator.pop(context, id),
    ),
  ),
);

/// Picks any movement from the library. Returns null when cancelled.
Future<Move?> pickMove(BuildContext context) => showAppSheet<Move>(
  context,
  (context) => _PickSheet(title: 'Choose an exercise', onPick: (m) => Navigator.pop(context, m)),
);

/// The exercise finder in a tall sheet.
class _PickSheet extends StatelessWidget {
  const _PickSheet({required this.title, required this.onPick, this.onPickOwn});
  final String title;
  final ValueChanged<Move> onPick;
  final ValueChanged<String>? onPickOwn;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: MediaQuery.sizeOf(context).height * 0.88,
    child: CustomScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(Space.gutter, 2, Space.gutter, 10),
          sliver: SliverToBoxAdapter(
            child: Semantics(header: true, child: Text(title, style: Theme.of(context).textTheme.titleLarge)),
          ),
        ),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            Space.gutter,
            0,
            Space.gutter,
            26 + MediaQuery.paddingOf(context).bottom,
          ),
          sliver: ExerciseFinder(onPick: onPick, onPickOwn: onPickOwn),
        ),
      ],
    ),
  );
}

/// The exercise row that logs [m]. Creates it the first time.
Future<String?> _exerciseRowFor(BuildContext context, WidgetRef ref, Move m) => guardedWrite(
  context,
  () => ref
      .read(workoutRepoProvider)
      .ensureCatalogExercise(catalogId: m.catalogId, name: m.name, equipment: m.equipment, targetMuscles: m.muscles),
);

/// Offers moves for the same muscle to stand in for the exercise linked
/// to [catalogId], for example when the equipment is taken. Returns the new
/// exercise row id. Exercises outside the library open the full picker.
Future<String?> swapExercise(BuildContext context, WidgetRef ref, String? catalogId) async {
  final lib = await ref.read(libraryProvider.future);
  if (!context.mounted) return null;
  final current = catalogId == null ? null : lib.byCatalogId[catalogId];
  if (current == null) return pickExercise(context, title: 'Swap exercise');
  final picked = await showAppSheet<Object>(context, (_) => _SwapSheet(current: current));
  if (picked == null || !context.mounted) return null;
  if (picked is Move) return _exerciseRowFor(context, ref, picked);
  return pickExercise(context, title: 'Swap exercise');
}

/// Returns a [Move], or true to search everything.
class _SwapSheet extends ConsumerWidget {
  const _SwapSheet({required this.current});
  final Move current;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final lib = ref.watch(libraryProvider).value, place = ref.watch(placeProvider);
    final best = ref.watch(bestByCatalogProvider);
    final all = lib == null ? const <Move>[] : swapsFor(lib, current);
    final shown = (place == null ? all : all.where(place.fits)).take(8).toList();
    final name = current.name;
    return SheetBody(
      children: [
        Semantics(
          header: true,
          child: Text('Swap ${name[0].toLowerCase()}${name.substring(1)}', style: t.titleLarge),
        ),
        Text(
          shown.isEmpty
              ? 'No close match in the library.'
              : 'These also train ${current.target.label.toLowerCase()}. Sets you did stay.',
          style: t.bodySmall,
        ),
        const SizedBox(height: 4),
        for (final m in shown)
          LineRow(
            title: m.name,
            sub: m.equipKind.label,
            value: best[m.catalogId],
            onTap: () => Navigator.pop(context, m),
          ),
        LineRow(
          title: 'Search all exercises',
          trail: const AppIcon(AppGlyph.search, size: 20),
          last: true,
          onTap: () => Navigator.pop(context, true),
        ),
      ],
    );
  }
}
