import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/chalk.dart';
import '../../core/icons.dart';
import '../../core/tokens.dart';
import '../../core/widgets.dart';
import '../../data/database.dart';
import '../../data/providers.dart';

/// The meals of a day: their names and usual times. Add, rename, or remove
/// one (handbook 5.6).
Future<void> showSlotsSheet(BuildContext context) => showAppSheet<void>(context, (_) => const _SlotsSheet());

class _SlotsSheet extends ConsumerWidget {
  const _SlotsSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(mealRepoProvider);
    return AsyncBody<List<MealSlot>>(
      value: ref.watch(mealSlotsProvider),
      builder: (list) => SheetBody(
        title: 'Meal times',
        children: [
          for (final (i, s) in list.indexed)
            LineRow(
              title: s.name,
              value: s.usualMinute == null ? 'No time' : _time(context, s.usualMinute!),
              chevron: true,
              last: i == list.length - 1,
              onTap: () => showAppSheet<void>(context, (_) => _SlotSheet(id: s.id)),
            ),
          const SizedBox(height: 18),
          OutlinedButton.icon(
            onPressed: () async {
              final name = await promptText(context, title: 'New meal', label: 'Name', confirmLabel: 'Add');
              if (name != null && context.mounted) await guardedWrite(context, () => repo.addSlot(name));
            },
            icon: const AppIcon(AppGlyph.plus, size: 18),
            label: const Text('Add a meal'),
          ),
        ],
      ),
    );
  }
}

String _time(BuildContext context, int minute) => TimeOfDay(hour: minute ~/ 60, minute: minute % 60).format(context);

/// One meal: rename it, set its time, or remove it.
class _SlotSheet extends ConsumerWidget {
  const _SlotSheet({required this.id});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(mealRepoProvider);
    final slots = ref.watch(mealSlotsProvider).value ?? const <MealSlot>[];
    final s = slots.where((s) => s.id == id).firstOrNull;
    if (s == null) return const SizedBox(height: 160);
    return SheetBody(
      title: s.name,
      children: [
        LineRow(
          title: 'Name',
          value: s.name,
          chevron: true,
          onTap: () async {
            final name = await promptText(context, title: 'Rename meal', label: 'Name', initial: s.name);
            if (name != null && context.mounted) {
              await guardedWrite(context, () => repo.updateSlot(s.id, name: name, usualMinute: s.usualMinute));
            }
          },
        ),
        LineRow(
          title: 'Usual time',
          value: s.usualMinute == null ? 'No time' : _time(context, s.usualMinute!),
          chevron: true,
          last: true,
          onTap: () async {
            final m = s.usualMinute ?? 12 * 60;
            final picked = await showTimePicker(
              context: context,
              initialTime: TimeOfDay(hour: m ~/ 60, minute: m % 60),
            );
            if (picked != null && context.mounted) {
              await guardedWrite(
                context,
                () => repo.updateSlot(s.id, name: s.name, usualMinute: picked.hour * 60 + picked.minute),
              );
            }
          },
        ),
        const SizedBox(height: 18),
        OutlinedButton(
          // A day keeps at least one meal.
          onPressed: slots.length <= 1
              ? null
              : () async {
                  final ok = await guardedWrite(context, () async {
                    await repo.archiveSlot(s.id);
                    return true;
                  });
                  if (ok == true && context.mounted) Navigator.pop(context);
                },
          child: const Text('Remove this meal'),
        ),
        const SizedBox(height: Space.s),
        Text(
          'Food you logged in it stays.',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }
}
