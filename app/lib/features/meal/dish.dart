import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';

import '../../core/format.dart';
import '../../core/motion.dart';
import '../../core/palette.dart';
import '../../core/steel.dart';
import '../../core/tokens.dart';
import 'food_art.dart';

/// One food on the plate.
class DishFood {
  const DishFood({required this.id, required this.name, required this.art, this.kcal, this.planned = false});
  final String id, name, art;

  /// Sets the size of the drawing. Unknown energy is drawn at a middle size.
  final double? kcal;

  /// Planned, not eaten yet: drawn faint.
  final bool planned;

  @override
  bool operator ==(Object other) =>
      other is DishFood &&
      other.id == id &&
      other.name == name &&
      other.art == art &&
      other.kcal == kcal &&
      other.planned == planned;

  @override
  int get hashCode => Object.hash(id, name, art, kcal, planned);
}

/// Where the foods lie on the plate. The plate is a 350 box; the well where
/// food can lie has a radius of 130.
class DishNode {
  DishNode(this.food, this.r, this.x, this.y);
  DishFood food;
  double r, x, y;

  /// Size and its speed, for the drop, and opacity.
  double scale = 1, speed = 0, opacity = 1;
}

const dishWell = 130.0;

/// Places [foods] on a plate, sized by their energy. Together they never
/// cover more than two thirds of it.
List<DishNode> dishNodes(List<DishFood> foods) {
  final radii = [for (final f in foods) (math.sqrt(math.max(0, f.kcal ?? 120)) * 2.5).clamp(15.0, 46.0)];
  final area = radii.fold(0.0, (a, r) => a + r * r), widest = radii.fold(1.0, math.max);
  final k = math.min(2.1, math.min(math.sqrt(0.66 * dishWell * dishWell / (area == 0 ? 1 : area)), 54 / widest));
  return [
    for (final (i, f) in foods.indexed)
      DishNode(f, radii[i] * k, math.cos(i * 2.4) * (18 + i * 9), math.sin(i * 2.4) * (18 + i * 9)),
  ];
}

/// One step: foods roll to the middle, push each other apart, and stay on
/// the plate. [held] goes where the finger is. [pull] is how hard they roll
/// to the middle, from 1 to 0.
void settleDish(List<DishNode> nodes, [DishNode? held, double pull = 1]) {
  for (var i = 0; i < nodes.length; i++) {
    final a = nodes[i];
    if (a != held) {
      a
        ..x -= a.x * 0.012 * pull
        ..y -= a.y * 0.012 * pull;
    }
    for (var j = i + 1; j < nodes.length; j++) {
      final b = nodes[j];
      var dx = b.x - a.x, dy = b.y - a.y;
      final d = math.max(0.01, math.sqrt(dx * dx + dy * dy)), over = a.r + b.r + 1.5 - d;
      if (over <= 0) continue;
      dx /= d;
      dy /= d;
      final w = a == held ? 0.0 : (b == held ? 1.0 : 0.5);
      a
        ..x -= dx * over * w
        ..y -= dy * over * w;
      b
        ..x += dx * over * (1 - w)
        ..y += dy * over * (1 - w);
    }
    if (a == held) continue;
    final d = math.sqrt(a.x * a.x + a.y * a.y), most = dishWell - a.r;
    if (d > most) {
      a
        ..x *= most / d
        ..y *= most / d;
    }
  }
}

/// How hard foods roll to the middle after [steps] steps. On a full plate
/// the roll and the push apart never agree, so the foods would creep, and
/// press into each other, for ever. The roll fades out and they lie still.
double dishPull(int steps) => (1 - (steps - 120) / 60).clamp(0.0, 1.0);

/// Moves [nodes] to where they come to rest.
void restDish(List<DishNode> nodes) {
  for (var i = 0; i < _restSteps; i++) {
    settleDish(nodes, null, dishPull(i));
  }
}

const _restSteps = 300;

void _paintBase(Canvas canvas, Palette p, double fill) {
  const c = Offset(175, 175);
  final rim = Rect.fromCircle(center: c, radius: 164);
  Paint ring(Color color, double w) => Paint()
    ..color = color
    ..style = PaintingStyle.stroke
    ..strokeWidth = w;
  canvas
    ..drawCircle(const Offset(175, 181), 160, Paint()..color = const Color.fromRGBO(0, 0, 0, 0.1))
    ..drawCircle(c, 164, Paint()..color = p.dish)
    ..saveLayer(rim, Paint()..color = const Color.fromRGBO(0, 0, 0, 0.5))
    ..drawCircle(c, 164, Steel.face(rim))
    ..restore()
    ..drawCircle(c, 153, ring(p.track, 6));
  if (fill > 0) {
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: 153),
      -math.pi / 2,
      2 * math.pi * fill.clamp(0.0, 0.9999),
      false,
      ring(p.ink, 6)..strokeCap = StrokeCap.round,
    );
  }
  canvas
    ..drawCircle(c, 140, Paint()..color = p.well)
    ..drawCircle(c, 139, ring(const Color.fromRGBO(0, 0, 0, 0.07), 2));
}

void _paintNode(Canvas canvas, DishNode n, {bool leaving = false}) {
  final a = (leaving ? 0.5 : (n.food.planned ? 0.42 : 1.0)) * n.opacity.clamp(0.0, 1.0), k = n.r * n.scale / 50;
  if (a <= 0 || k <= 0) return;
  canvas
    ..save()
    ..translate(175 + n.x - n.r * n.scale, 175 + n.y - n.r * n.scale)
    ..scale(k);
  if (a < 1) canvas.saveLayer(const Rect.fromLTWH(-4, -4, 108, 108), Paint()..color = Color.fromRGBO(0, 0, 0, a));
  canvas.drawPicture(foodPicture(n.food.art));
  if (a < 1) canvas.restore();
  canvas.restore();
}

/// A still, small plate, for Home. [fill] is the share of the day's target.
class DishPicture extends StatelessWidget {
  const DishPicture({super.key, required this.foods, required this.fill, this.size = 64});
  final List<DishFood> foods;
  final double fill, size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: RepaintBoundary(
      child: CustomPaint(
        size: Size.square(size),
        painter: _StillDish(
          [
            for (final f in foods)
              if (!f.planned) f,
          ],
          fill,
          context.pal,
        ),
      ),
    ),
  );
}

class _StillDish extends CustomPainter {
  _StillDish(this.foods, this.fill, this.pal);
  final List<DishFood> foods;
  final double fill;
  final Palette pal;
  List<DishNode>? _nodes;

  @override
  void paint(Canvas canvas, Size size) {
    final nodes = _nodes ??= _settled(foods);
    canvas.scale(size.width / 350);
    _paintBase(canvas, pal, fill);
    for (final n in nodes) {
      _paintNode(canvas, n);
    }
  }

  @override
  bool shouldRepaint(_StillDish o) => o.fill != fill || o.pal != pal || !_same(o.foods, foods);
}

bool _same(List<DishFood> a, List<DishFood> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

List<DishNode> _settled(List<DishFood> foods) {
  final nodes = dishNodes(foods);
  restDish(nodes);
  return nodes;
}

/// The plate on Meal, seen from above. A new food drops onto it, foods can
/// be pushed around, a tap opens one, and one pulled off the plate is
/// removed (with undo). The list under the plate does the same without any
/// gesture.
class Dish extends StatefulWidget {
  const Dish({
    super.key,
    required this.foods,
    required this.fill,
    required this.onTap,
    required this.onOff,
    this.empty = 'Nothing on your plate yet',
  });

  final List<DishFood> foods;
  final double fill;
  final ValueChanged<DishFood> onTap, onOff;
  final String empty;

  @override
  State<Dish> createState() => _DishState();
}

class _DishState extends State<Dish> with TickerProviderStateMixin {
  late List<DishNode> _nodes = _settled(widget.foods);
  late final Ticker _ticker = createTicker(_tick);
  late final _arc = AnimationController(vsync: this, duration: const Duration(milliseconds: 800), value: 1);
  late double _from = widget.fill, _to = widget.fill;
  final _repaint = ValueNotifier(0);
  DishNode? _held;
  Offset _grip = Offset.zero;
  int _idle = 0, _steps = 0;
  Duration _last = Duration.zero;
  double _owed = 0;

  @override
  void didUpdateWidget(Dish old) {
    super.didUpdateWidget(old);
    if (old.fill != widget.fill) {
      _from = _fillNow;
      _to = widget.fill;
      _arc.forward(from: reduceMotion(context) ? 1 : 0);
    }
    if (_same(old.foods, widget.foods)) return;
    final was = {for (final n in _nodes) n.food.id: n}, still = reduceMotion(context);
    // A different day has other foods: it lies still. One or two new ones
    // were just added: they drop.
    final fresh = widget.foods.where((f) => !was.containsKey(f.id)).length;
    final drop = !still && fresh <= 3 && fresh < math.max(2, widget.foods.length);
    if (fresh == widget.foods.length && fresh > 1) {
      _nodes = _settled(widget.foods);
    } else {
      final next = dishNodes(widget.foods);
      for (final n in next) {
        final o = was[n.food.id];
        if (o != null) {
          n
            ..x = o.x
            ..y = o.y
            ..scale = o.scale
            ..speed = o.speed;
        } else if (drop || (!still && was.isEmpty)) {
          n
            ..x = 4
            ..y = -30
            ..scale = 1.9
            ..opacity = 0;
        }
      }
      _nodes = next;
    }
    _held = null;
    if (still) {
      restDish(_nodes);
      _repaint.value++;
    } else {
      _wake();
    }
  }

  double get _fillNow => _from + (_to - _from) * Motion.enter.transform(_arc.value);

  void _wake() {
    _idle = 0;
    _steps = 0;
    if (!_ticker.isActive) {
      _last = Duration.zero;
      _owed = 0;
      _ticker.start();
    }
  }

  /// Steps 60 times a second, whatever the screen's rate, so the plate
  /// feels the same on a 120 Hz phone.
  void _tick(Duration t) {
    _owed += (t - _last).inMicroseconds / 1e6 * 60;
    _last = t;
    var steps = 0;
    while (_owed >= 1 && steps < 4) {
      _owed -= 1;
      steps++;
      _step();
    }
    if (steps == 4) _owed = 0;
    if (steps > 0) _repaint.value++;
    // Two settles a step: past this the foods only tremble.
    if (_held == null && (_idle >= 4 || _steps * 2 >= _restSteps)) _ticker.stop();
  }

  void _step() {
    var e = 0.0;
    final before = [for (final n in _nodes) (n.x, n.y)];
    if (_held == null) _steps++;
    final pull = dishPull(_steps * 2);
    settleDish(_nodes, _held, pull);
    settleDish(_nodes, _held, pull);
    final still = reduceMotion(context);
    for (final (i, n) in _nodes.indexed) {
      e += (n.x - before[i].$1).abs() + (n.y - before[i].$2).abs();
      final to = n == _held ? 1.1 : 1.0;
      if (still) {
        n
          ..scale = to
          ..speed = 0
          ..opacity = 1;
      } else {
        n
          ..speed = (n.speed + (to - n.scale) * 0.16) * 0.74
          ..scale += n.speed
          ..opacity = math.min(1, n.opacity + 0.14);
      }
      e += n.speed.abs() * 20;
    }
    _idle = e < 0.12 ? _idle + 1 : 0;
  }

  Offset _at(Offset local, double size) => local * (350 / size) - const Offset(175, 175);

  DishNode? _hit(Offset p) {
    for (final n in _nodes.reversed) {
      if ((Offset(n.x, n.y) - p).distance <= n.r) return n;
    }
    return null;
  }

  @override
  void dispose() {
    _ticker.dispose();
    _arc.dispose();
    _repaint.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal, t = Theme.of(context).textTheme;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 350),
        child: AspectRatio(
          aspectRatio: 1,
          child: LayoutBuilder(
            builder: (context, box) {
              final size = box.maxWidth;
              return RawGestureDetector(
                // Each food has its own words and its own tap, below.
                excludeFromSemantics: true,
                gestures: {
                  // Only a finger that lands on a food moves it, so the page
                  // still scrolls from everywhere else.
                  _FoodDrag: GestureRecognizerFactoryWithHandlers<_FoodDrag>(
                    () => _FoodDrag((o) => _hit(_at(o, size)) != null),
                    (g) => g
                      // From where the finger touched, so the food stays
                      // under it and a fast flick still has hold of it.
                      ..dragStartBehavior = DragStartBehavior.down
                      ..hits = ((o) => _hit(_at(o, size)) != null)
                      ..onStart = (d) {
                        final at = _at(d.localPosition, size), n = _hit(at);
                        if (n == null) return;
                        HapticFeedback.selectionClick();
                        _held = n;
                        _grip = Offset(n.x, n.y) - at;
                        _wake();
                      }
                      ..onUpdate = (d) {
                        final n = _held;
                        if (n == null) return;
                        final at = _at(d.localPosition, size) + _grip;
                        n
                          ..x = at.dx
                          ..y = at.dy;
                        _wake();
                      }
                      ..onEnd = ((_) => _drop())
                      ..onCancel = _release,
                  ),
                  TapGestureRecognizer: GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(
                    TapGestureRecognizer.new,
                    (g) => g.onTapUp = (d) {
                      final n = _hit(_at(d.localPosition, size));
                      if (n != null) widget.onTap(n.food);
                    },
                  ),
                },
                child: Stack(
                  fit: StackFit.expand,
                  clipBehavior: Clip.none,
                  children: [
                    RepaintBoundary(
                      child: CustomPaint(painter: _LiveDish(this, p, Listenable.merge([_repaint, _arc]))),
                    ),
                    if (widget.foods.isEmpty)
                      Center(
                        child: Padding(
                          padding: const EdgeInsets.all(72),
                          child: Text(
                            widget.empty,
                            textAlign: TextAlign.center,
                            style: t.bodyLarge?.copyWith(color: p.inkSoft),
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  void _drop() {
    final n = _held;
    _release();
    // Pulled over the rim: off the plate.
    if (n != null && _off(n)) widget.onOff(n.food);
  }

  static bool _off(DishNode n) => math.sqrt(n.x * n.x + n.y * n.y) > 158;

  void _release() {
    _held = null;
    _wake();
  }
}

class _FoodDrag extends PanGestureRecognizer {
  _FoodDrag(this.hits);
  bool Function(Offset local) hits;

  @override
  bool isPointerAllowed(PointerEvent event) => hits(event.localPosition) && super.isPointerAllowed(event);

  /// Takes the food before the page starts to scroll.
  @override
  bool hasSufficientGlobalDistanceToAccept(PointerDeviceKind pointerDeviceKind, double? deviceTouchSlop) =>
      globalDistanceMoved.abs() > 6;
}

class _LiveDish extends CustomPainter {
  _LiveDish(this.s, this.pal, Listenable repaint) : super(repaint: repaint);
  final _DishState s;
  final Palette pal;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 350);
    _paintBase(canvas, pal, s._fillNow);
    for (final n in s._nodes) {
      if (n != s._held) _paintNode(canvas, n);
    }
    // The one in the hand is on top.
    if (s._held case final n?) _paintNode(canvas, n, leaving: _DishState._off(n));
  }

  @override
  bool shouldRepaint(_LiveDish o) => o.pal != pal;

  @override
  SemanticsBuilderCallback get semanticsBuilder => (size) {
    final k = size.width / 350;
    return [
      for (final n in s._nodes)
        CustomPainterSemantics(
          rect: Rect.fromCircle(center: Offset(175 + n.x, 175 + n.y) * k, radius: n.r * k),
          properties: SemanticsProperties(
            button: true,
            textDirection: TextDirection.ltr,
            label: [
              n.food.name,
              if (n.food.kcal != null) '${fmtNum(n.food.kcal, maxDecimals: 0)} kcal',
              if (n.food.planned) 'planned',
            ].join(', '),
            onTap: () => s.widget.onTap(n.food),
          ),
        ),
    ];
  };

  @override
  bool shouldRebuildSemantics(_LiveDish o) => true;
}
