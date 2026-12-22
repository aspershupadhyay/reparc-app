import '../../data/database.dart';

/// Kind of a slot. Uses the stored kind, or guesses from the name for
/// slots the user created.
String slotKind(MealSlot s) {
  if (s.kind != null) return s.kind!;
  final n = s.name.toLowerCase();
  if (n.contains('breakfast')) return 'breakfast';
  if (n.contains('lunch')) return 'lunch';
  if (n.contains('dinner') || n.contains('supper')) return 'dinner';
  if (n.contains('snack')) return 'snack';
  if (n.contains('drink') || n.contains('shake') || n.contains('coffee') || n.contains('tea')) return 'drink';
  return 'other';
}
