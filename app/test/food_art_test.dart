import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:reparc/domain/meal_plan.dart';
import 'package:reparc/features/meal/food_art.dart';
import 'package:reparc/features/meal/food_art_data.dart';

void main() {
  final library = FoodLibrary.parse(File('assets/foods/foods.json').readAsStringSync());
  final plain = foodArtOf('something nobody has a word for');

  test('the ids beside the drawings are the ones in the food list', () {
    // When this fails, run: node tool/food_library/build_art.js
    expect(foodIds, {for (final f in library.foods) f.name: f.id});
  });

  test('every food in the list has its own drawing, by its id and by its name', () {
    for (final f in library.foods) {
      final art = foodArtOf(f.name, id: f.id);
      expect(art, isNot(plain), reason: '${f.id} falls back to the plain bowl');
      expect(foodArtOf(f.name), art, reason: '${f.name} on the plate and in the list');
    }
  });

  testWidgets('every drawing can be drawn', (tester) async {
    for (final art in knownFoodArt) {
      expect(foodArtShapes, contains(art.split(':').first), reason: art);
      expect(foodPicture(art).approximateBytesUsed, greaterThan(0), reason: art);
      expect(identical(foodPicture(art), foodPicture(art)), isTrue, reason: '$art is drawn once');
    }
  });

  test('a typed name gets a drawing by its words, and a plain bowl without one', () {
    for (final (name, art) in [
      ('Whey shake', 'glass:#D9BFA0'),
      ('Oats with milk', 'bowl:#E3D2AE:#A67B45'),
      ('Oat milk', 'glass:#F1EADB'),
      ('Boiled eggs', 'egg'),
      ('Chicken curry', 'bowl:#A64A22:#D98A4E'),
      ('Grilled chicken', 'chicken'),
      ('2 rotis', 'roti'),
      ('Strawberries', 'berries:#C63D35:#F0958D'),
      ('Zzz', plain),
      ('', plain),
    ]) {
      expect(foodArtOf(name), art, reason: name);
    }
  });
}
