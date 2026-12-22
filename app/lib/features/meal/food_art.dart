import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../core/steel.dart';
import '../../core/svg.dart';
import 'food_art_data.dart';

/// The drawing for a food: "roti", or "bowl:#D9A23A:#B4481E" with colours.
///
/// A food from the library has its own drawing. A food the user typed gets
/// one by the words in its name, and a plain bowl when no word is known. The
/// picture is only a picture: every number comes from the record.
String foodArtOf(String name, {String? id}) {
  if (_byId[id ?? foodIds[name]] case final art?) return art;
  final n = ' ${name.toLowerCase().replaceAll(RegExp('[^a-z ]'), ' ')} ';
  for (final (words, art) in _byWord) {
    for (final w in words.split(' ')) {
      if (n.contains(' ${w.replaceAll('_', ' ')}')) return art;
    }
  }
  return _plain;
}

const _plain = 'bowl:#C98A3A:#E2B36B';

const _byId = <String?, String>{
  'chicken-breast': 'chicken', 'chicken-thigh': 'chicken', 'in-tandoori-chicken': 'chicken',
  'pork-tenderloin': 'chicken', 'beef-mince-90': 'bowl:#6B3A22:#9A5F3C', 'in-mutton': 'bowl:#7A3F24:#B5764A',
  'salmon': 'salmon', 'tuna-can': 'bowl:#D9B79A:#C08F6C', 'cod': 'salmon', 'tilapia': 'salmon', //
  'in-fish-carp': 'salmon', 'shrimp': 'bowl:#F0A184:#F9CDB6',
  'egg': 'egg', 'egg-white': 'glass:#FBFAF6', 'in-egg-bhurji': 'omelette', 'in-egg-curry': 'bowl:#B5521F:#FBF3DC',
  'greek-yogurt': 'bowl:#FBFAF5:#7C4A8A', 'yogurt-low-fat': 'bowl:#FBFAF5:#ECE8DC', //
  'cottage-cheese': 'bowl:#F6F2E6:#FFFEFA', 'ricotta': 'bowl:#F6F2E6:#FFFEFA', 'mozzarella': 'balls:#EDE8DA:#FFFEFA',
  'milk-skim': 'glass:#FBFAF6', 'milk-whole': 'glass:#FBFAF6', 'in-buffalo-milk': 'glass:#FBFAF6', //
  'soy-milk': 'glass:#EFE3C8', 'almond-milk': 'glass:#F1EADB', 'whey': 'glass:#D9BFA0', 'soy-protein': 'glass:#D8C6A2',
  'tofu': 'cubes:#F1E9D6:#D6C9A8', 'in-paneer': 'cubes:#F6F0DF:#DDD2B4', 'tempeh': 'cubes:#C9A06A:#A67B45', //
  'edamame': 'bowl:#7FA64A:#A9C973', 'lentils': 'bowl:#A8742F:#C99552', 'chickpeas': 'bowl:#D9B878:#EBD3A2', //
  'kidney-beans': 'bowl:#7A2E22:#9C4636',
  'black-beans': 'bowl:#33262A:#57434A',
  'mung-beans': 'bowl:#7F8F45:#A3B466', //
  'pigeon-peas': 'bowl:#D9A23A:#EBC26A', 'hummus': 'bowl:#D9BE8C:#A6562B', 'besan': 'bowl:#EBCB7A:#F5DE9F',
  'oats': 'bowl:#E3D2AE:#A67B45', 'rice-white': 'rice', 'rice-brown': 'bowl:#B98A50:#DDB681', //
  'quinoa': 'bowl:#DCC79A:#F0E2C0', 'millet': 'bowl:#E3C46B:#F3DE9B', 'couscous': 'bowl:#E9CE86:#F6E2A6', //
  'pasta': 'pasta', 'pasta-wholewheat': 'pasta', 'bread-wholewheat': 'bread', 'bread-white': 'bread', //
  'roti': 'roti', 'tortilla-corn': 'roti', 'potato': 'potato', 'sweet-potato': 'potato',
  'broccoli': 'broccoli', 'spinach-cooked': 'bowl:#3E5B2A:#5F8F3E', 'spinach': 'leaves', 'kale': 'leaves', //
  'romaine': 'leaves:#7FA64A:#A9C973', 'carrot': 'carrot', 'tomato': 'tomato', 'cucumber': 'cucumber', //
  'red-pepper': 'sticks:#B8382C:#E0604A', 'mushrooms': 'balls:#C9B79C:#EFE6D6', 'onion': 'rings:#8E4A6E:#D9A8C4', //
  'cauliflower': 'balls:#E4DFD0:#FFFEFA', 'green-beans': 'sticks', 'peas': 'bowl:#6E9A46:#A9C973',
  'banana': 'banana', 'apple': 'apple', 'orange': 'orange', 'blueberries': 'berries', //
  'strawberries': 'berries:#C63D35:#F0958D', 'mango': 'wedge', 'grapes': 'berries:#6B3F73:#A87BB0', //
  'pineapple': 'cubes:#F2CF4E:#D2A62B', 'papaya': 'wedge:#EE8F3C:#C9652A', 'dates': 'nuts', 'avocado': 'avocado',
  'olive-oil': 'glass:#C9B037', 'ghee': 'glass:#EBC14A', 'in-mustard-oil': 'glass:#D9A62A', //
  'in-groundnut-oil': 'glass:#E3C258', 'in-coconut-oil': 'glass:#F3F0E4',
  'almonds': 'nuts', 'walnuts': 'nuts', 'peanuts': 'nuts', 'in-cashews': 'nuts', //
  'peanut-butter': 'bowl:#B5793A:#D9A25C', 'chia': 'bowl:#3E3A3C:#77706F', 'flax': 'bowl:#8E5A2E:#B98A50', //
  'pumpkin-seeds': 'bowl:#6E8A4A:#A3B466', 'hemp': 'bowl:#C9C4A0:#8F9A62', 'sunflower-seeds': 'bowl:#B9B2A0:#E4DFD0', //
  'honey': 'glass:#DDA431', 'in-roti-medium': 'roti', 'in-paratha': 'roti', 'in-aloo-paratha': 'roti', //
  'in-puri': 'roti',
  'in-naan': 'roti',
  'in-papad': 'roti',
  'in-idli': 'idli',
  'in-dosa': 'dosa',
  'in-masala-dosa': 'dosa', //
  'in-besan-chilla': 'omelette',
  'in-moong-chilla': 'omelette',
  'in-upma': 'bowl:#EBDDB5:#5F8F3E',
  'in-vada': 'rings', //
  'in-sambar': 'bowl:#C2662A:#7F9A3C', 'in-poha': 'bowl:#E9C64B:#5F8F3E', 'in-chutney': 'bowl:#A6562B:#D98A4E', //
  'in-rice-plain': 'rice', 'in-jeera-rice': 'rice', 'in-curd-rice': 'rice', 'in-veg-pulao': 'bowl:#EDE3C3:#6E9A46', //
  'in-khichdi': 'bowl:#E0B84C:#F3DE9B',
  'in-biryani-chicken': 'bowl:#DDA431:#A64A22',
  'in-biryani-mutton': 'bowl:#DDA431:#7A3F24', //
  'in-biryani-veg': 'bowl:#DDA431:#6E9A46',
  'in-dal': 'bowl:#D9A23A:#B4481E',
  'in-dal-chawal': 'bowl:#D9A23A:#FFFEFA', //
  'in-dal-makhani': 'bowl:#6B3A2A:#E8D9BC', 'in-chole': 'bowl:#B5702E:#E2B36B', 'in-rajma': 'bowl:#8E3B26:#5E2116', //
  'in-lobia': 'bowl:#B9925A:#E9D8B4', 'in-sprouts': 'bowl:#A3B466:#E4EBC6', 'in-chana-saag': 'bowl:#4F7238:#D9B878', //
  'in-urad-dal-dry': 'bowl:#E9E2CF:#FFFEFA',
  'in-moong-dal-dry': 'bowl:#EBCB5A:#F6E08C',
  'in-masoor-dal-dry': 'bowl:#E08A5A:#F2B08C', //
  'in-toor-dal-dry': 'bowl:#E3B24A:#F3D27E',
  'in-chana-dry': 'bowl:#C99F62:#E6C894',
  'in-soya-chunks': 'bowl:#C9A874:#E6D0A4', //
  'in-soya-curry': 'bowl:#A6562B:#D9B27A',
  'in-palak-paneer': 'bowl:#4F7238:#F4EFE2',
  'in-paneer-bhurji': 'bowl:#EBC97A:#F6F0DF', //
  'in-curd': 'bowl:#FBFAF5:#ECE8DC',
  'in-raita': 'bowl:#F6F4EC:#7FA64A',
  'in-lassi-sweet': 'glass:#F6F0DF',
  'in-chaas': 'glass:#F4F2E6', //
  'in-chai': 'glass:#B9794A', 'in-chai-sugar': 'glass:#B9794A', 'in-kheer': 'bowl:#F6EBCF:#D9A25C', //
  'in-chicken-curry': 'bowl:#A64A22:#D98A4E',
  'in-mutton-curry': 'bowl:#7A3218:#B5642E',
  'in-fish-curry': 'bowl:#C2662A:#F2CFA8', //
  'in-aloo-sabzi': 'bowl:#DDB04C:#F4E3A8',
  'in-bhindi': 'sticks:#4E7A35:#82B45C',
  'in-baingan': 'bowl:#4E2F4A:#8A5C7E', //
  'in-gobi': 'bowl:#DDB55A:#F6EDD0', 'in-palak': 'bowl:#3E5B2A:#5F8F3E', 'in-mixed-veg': 'bowl:#C98A3A:#6E9A46', //
  'in-lauki': 'bowl:#B9CC8A:#E0EBC4', 'in-karela': 'cucumber', 'in-samosa': 'samosa', 'in-pakora': 'balls', //
  'in-ladoo': 'balls:#E3A02E:#F6CB74', 'in-makhana': 'balls:#E9E2CF:#FFFEFA', 'in-coconut': 'wedge:#FFFEFA:#6B4426', //
  'in-atta': 'bowl:#E0C79A:#EBD9B4', 'in-maida': 'bowl:#F3EEE0:#FFFEFA', 'in-sooji': 'bowl:#EFE0B4:#F9F0D2', //
  'in-rice-raw': 'bowl:#ECEAE2:#FFFEFA', 'in-sabudana': 'bowl:#EFEBE0:#FFFEFA', 'in-jowar': 'bowl:#E3D2AE:#F3E8CE', //
  'in-bajra': 'bowl:#A89A72:#CFC39C', 'in-makki-atta': 'bowl:#EDC84E:#F7DE84', 'in-guava': 'wedge:#F0A79A:#7FA64A', //
  'in-pomegranate': 'berries:#A8233A:#E0657A',
  'in-chikoo': 'balls:#8E5A2E:#B98A50',
  'in-jackfruit': 'wedge:#EBC04A:#C9952A',
};

/// Words in a typed name, most telling first. "_" is a space.
const _byWord = <(String, String)>[
  ('smoothie shake protein whey juice', 'glass:#D9BFA0'),
  ('coffee latte cappuccino mocha chai tea', 'glass:#B9794A'),
  ('oat_milk almond_milk', 'glass:#F1EADB'),
  ('oat porridge muesli granola cereal', 'bowl:#E3D2AE:#A67B45'),
  ('milk lassi kefir buttermilk chaas', 'glass:#FBFAF6'),
  ('water soda cola coke beer', 'glass:#C9DCE4'),
  ('curry gravy masala stew', 'bowl:#A64A22:#D98A4E'),
  ('biryani pulao fried_rice risotto', 'bowl:#DDA431:#A64A22'),
  ('soup dal daal lentil sambar rasam chili chilli', 'bowl:#D9A23A:#B4481E'),
  ('salad lettuce greens spinach kale', 'leaves'),
  ('sandwich toast bread bun bagel burger', 'bread'),
  ('roti chapati paratha naan tortilla wrap pita pancake pizza flatbread', 'roti'),
  ('omelette omelet scrambled', 'omelette'),
  ('egg', 'egg'),
  ('salmon fish tuna cod trout', 'salmon'),
  ('chicken turkey steak beef pork lamb mutton meat', 'chicken'),
  ('rice', 'rice'),
  ('pasta spaghetti noodle macaroni ramen', 'pasta'),
  ('yogurt yoghurt curd dahi skyr', 'bowl:#FBFAF5:#ECE8DC'),
  ('paneer tofu cheese feta', 'cubes:#F6F0DF:#DDD2B4'),
  ('idli', 'idli'), ('dosa crepe', 'dosa'), ('vada doughnut donut', 'rings'), ('samosa puff pastry', 'samosa'), //
  ('potato aloo fries', 'potato'), ('broccoli cauliflower gobi', 'broccoli'), ('cucumber zucchini', 'cucumber'), //
  ('tomato', 'tomato'), ('carrot', 'carrot'), ('bean beans bhindi okra asparagus', 'sticks'), ('avocado', 'avocado'), //
  ('banana', 'banana'),
  ('apple', 'apple'),
  ('orange mandarin clementine', 'orange'),
  ('mango papaya melon peach', 'wedge'), //
  ('strawberr raspberr cherr', 'berries:#C63D35:#F0958D'), ('grape', 'berries:#6B3F73:#A87BB0'), ('berr', 'berries'), //
  ('almond nut cashew walnut peanut seeds trail', 'nuts'),
  ('laddu ladoo sweet cookie biscuit chocolate bar cake', 'balls'), //
];

final _pictures = <String, ui.Picture>{};

/// The drawing [art] as a picture in a 100 box, made once.
ui.Picture foodPicture(String art) => _pictures[art] ??= _draw(art);

/// Drawings made so far, for tests.
Iterable<String> get knownFoodArt => {..._byId.values, for (final w in _byWord) w.$2, _plain};

const _defaults = {
  'berries': ('#33437A', '#6B7DB8'), 'leaves': ('#3F7A35', '#5B9A48'), 'samosa': ('#D59A4C', '#B87A32'), //
  'balls': ('#D9953A', '#F0BE6C'), 'rings': ('#B9733A', '#DDA365'), 'sticks': ('#5B8F3E', '#82B45C'), //
  'wedge': ('#EE9A33', '#D9701F'), 'bowl': ('#C98A3A', '#E2B36B'), 'cubes': ('#F6F0DF', '#DDD2B4'), //
  'glass': ('#FBFAF6', '#FBFAF6'),
};

final _shape = RegExp('<(/?)([a-z]+)([^>]*)>');
final _attr = RegExp('([a-z0-9-]+)="([^"]*)"');

ui.Picture _draw(String art) {
  final parts = art.split(':'), kind = parts[0];
  final (a, b) = _defaults[kind] ?? ('#000000', '#000000');
  final svg = (foodArtShapes[kind] ?? foodArtShapes['roti']!)
      .replaceAll('%1', parts.length > 1 ? parts[1] : a)
      .replaceAll('%2', parts.length > 2 ? parts[2] : b);
  final rec = ui.PictureRecorder(), canvas = Canvas(rec);
  for (final m in _shape.allMatches(svg)) {
    if (m[1] == '/') {
      canvas.restore();
      continue;
    }
    _element(canvas, m[2]!, {for (final x in _attr.allMatches(m[3]!)) x[1]!: x[2]!});
  }
  return rec.endRecording();
}

void _element(Canvas canvas, String tag, Map<String, String> at) {
  double n(String k, [double or = 0]) => double.tryParse(at[k] ?? '') ?? or;
  canvas.save();
  if (at['transform'] case final t?) {
    final v = [for (final x in RegExp(r'-?\d+\.?\d*').allMatches(t)) double.parse(x[0]!)];
    canvas
      ..translate(v[1], v[2])
      ..rotate(v[0] * math.pi / 180)
      ..translate(-v[1], -v[2]);
  }
  // A group stays open until its closing tag.
  if (tag == 'g') return;
  final path = switch (tag) {
    'circle' => Path()..addOval(Rect.fromCircle(center: Offset(n('cx'), n('cy')), radius: n('r'))),
    'ellipse' =>
      Path()..addOval(Rect.fromCenter(center: Offset(n('cx'), n('cy')), width: n('rx') * 2, height: n('ry') * 2)),
    'rect' =>
      Path()..addRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(n('x'), n('y'), n('width'), n('height')), Radius.circular(n('rx'))),
      ),
    _ => svgPath(at['d']!),
  };
  final fill = at['fill'];
  if (fill == 'url(#face)') {
    canvas.drawPath(path, Steel.face(path.getBounds()));
  } else if (fill != 'none') {
    canvas.drawPath(path, Paint()..color = _hex(fill ?? '#000000', n('fill-opacity', 1) * n('opacity', 1)));
  }
  if (at['stroke'] case final s? when s != 'none') {
    canvas.drawPath(
      path,
      Paint()
        ..color = _hex(s, n('stroke-opacity', 1) * n('opacity', 1))
        ..style = PaintingStyle.stroke
        ..strokeWidth = n('stroke-width', 1)
        ..strokeCap = at['stroke-linecap'] == 'round' ? StrokeCap.round : StrokeCap.butt,
    );
  }
  canvas.restore();
}

Color _hex(String s, double alpha) {
  var h = s.substring(1);
  if (h.length == 3) h = h.split('').map((c) => '$c$c').join();
  final v = int.parse(h, radix: 16);
  return Color.fromRGBO(v >> 16, (v >> 8) & 255, v & 255, alpha);
}

/// One food, drawn from above.
class FoodPicture extends StatelessWidget {
  const FoodPicture(this.art, {super.key, this.size = 44});
  final String art;
  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: RepaintBoundary(
      child: CustomPaint(size: Size.square(size), painter: _FoodPainter(art)),
    ),
  );
}

class _FoodPainter extends CustomPainter {
  const _FoodPainter(this.art);
  final String art;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..scale(size.width / 100)
      ..drawPicture(foodPicture(art));
  }

  @override
  bool shouldRepaint(_FoodPainter old) => old.art != art;
}
