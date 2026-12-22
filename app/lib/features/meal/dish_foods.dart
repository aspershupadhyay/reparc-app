import '../../data/database.dart';
import '../../data/meal_repository.dart';
import '../../data/models.dart';
import 'dish.dart';
import 'food_art.dart';
import 'food_choice.dart';

/// The day's entries as drawings on the plate.
List<DishFood> dishFoods(Iterable<MealEntry> entries) => [
  for (final e in entries)
    DishFood(
      id: e.id,
      name: e.source == sourceManual ? e.name : shortName(e.name),
      art: foodArtOf(e.name),
      kcal: e.input.eaten.energyKcal,
      planned: e.status == MealStatus.planned,
    ),
];
