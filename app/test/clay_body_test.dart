import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reparc/core/palette.dart';
import 'package:reparc/core/theme.dart';
import 'package:reparc/features/exercises/body3d/clay_body.dart';
import 'package:reparc/features/exercises/body3d/clay_model.dart';
import 'package:reparc/features/exercises/body3d/clay_paint.dart';
import 'package:reparc/features/exercises/catalog/model.dart';
import 'package:reparc/features/exercises/library/library.dart';
import 'package:reparc/features/exercises/lit.dart';
import 'package:reparc/features/exercises/muscle_map.dart';
import 'package:reparc/features/exercises/rig/anatomy.dart';

/// The 3D body: the file the app ships holds two sound bodies, every muscle
/// can be tapped, and dragging turns the body.
class _NoFiles extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async => throw FlutterError('No $key');
}

final _shipped = File('assets/body/bodies.bin').readAsBytesSync();

ByteData _bytes([void Function(ByteData)? change, int? length]) {
  final d = ByteData.sublistView(Uint8List.fromList(length == null ? _shipped : _shipped.sublist(0, length)));
  change?.call(d);
  return d;
}

/// The volume inside a closed surface, in cubic metres.
double _volume(Float32List p, Uint16List tri) {
  var v = 0.0;
  for (var t = 0; t < tri.length; t += 3) {
    final a = tri[t] * 3, b = tri[t + 1] * 3, c = tri[t + 2] * 3;
    v +=
        p[a] * (p[b + 1] * p[c + 2] - p[b + 2] * p[c + 1]) -
        p[a + 1] * (p[b] * p[c + 2] - p[b + 2] * p[c]) +
        p[a + 2] * (p[b] * p[c + 1] - p[b + 1] * p[c]);
  }
  return v / 6;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the app loads the body from its own files, and tries again after a failure', () async {
    expect(ClayMesh.cached, isNull);
    await expectLater(ClayMesh.load(_NoFiles()), throwsA(isA<FlutterError>()));
    final mesh = await ClayMesh.load();
    expect(ClayMesh.cached, same(mesh));
    expect(await ClayMesh.load(), same(mesh), reason: 'It is read once');
  });

  group('the shipped bodies', () {
    final m = ClayMesh.parse(_bytes());

    test('have sound numbers at every point', () {
      expect(m.points, 25373);
      expect(m.triangles.length, 50742 * 3);
      for (final list in [m.male, m.female, m.maleNormals, m.femaleNormals]) {
        expect(list.length, m.points * 3);
        expect(list.every((v) => v.isFinite), isTrue);
      }
      for (final n in [m.maleNormals, m.femaleNormals]) {
        for (var i = 0; i < n.length; i += 3) {
          expect(n[i] * n[i] + n[i + 1] * n[i + 1] + n[i + 2] * n[i + 2], closeTo(1, 1e-4), reason: 'point ${i ~/ 3}');
        }
      }
      for (final part in [m.firstPart, m.secondPart, m.groove, m.arm, m.maleShade, m.femaleShade]) {
        expect(part.length, m.points);
        expect(part.every((v) => v >= 0 && v <= 1), isTrue);
      }
      expect(m.label.every((l) => l >= -1 && l < mapMuscles.length), isTrue);
    });

    test('are closed, and every triangle faces out', () {
      final edges = <int>{};
      for (var t = 0; t < m.triangles.length; t += 3) {
        for (var k = 0; k < 3; k++) {
          final a = m.triangles[t + k], b = m.triangles[t + (k + 1) % 3];
          expect(edges.add(a << 16 | b), isTrue, reason: 'Edge $a to $b is used twice the same way');
        }
      }
      expect(edges.every((e) => edges.contains((e & 0xFFFF) << 16 | e >> 16)), isTrue);
    });

    for (final (name, body, tall, low, high) in [
      ('male', m.male, 1.78, 0.055, 0.095),
      ('female', m.female, 1.68, 0.040, 0.075),
    ]) {
      test('the $name one is an adult that stands on the floor', () {
        var x0 = 9.0, x1 = -9.0, y0 = 9.0, y1 = -9.0;
        for (var i = 0; i < body.length; i += 3) {
          x0 = math.min(x0, body[i]);
          x1 = math.max(x1, body[i]);
          y0 = math.min(y0, body[i + 1]);
          y1 = math.max(y1, body[i + 1]);
        }
        expect(y0, closeTo(0, 1e-3));
        expect(y1, closeTo(tall, 1e-3));
        expect(x1, closeTo(-x0, 0.01), reason: 'Both sides are as wide');
        // Litres, near a person's mass in kilograms.
        expect(_volume(body, m.triangles), inInclusiveRange(low, high));
      });
    }

    test('hold every muscle of the browse tree, on both sides', () {
      final sides = <int, Set<bool>>{};
      for (var v = 0; v < m.points; v++) {
        if (m.label[v] >= 0 && m.male[v * 3].abs() > 0.01) (sides[m.label[v]] ??= {}).add(m.male[v * 3] > 0);
      }
      for (final x in areaMuscles.values.expand((l) => l)) {
        expect(mapMuscles, contains(x));
        expect(sides[mapMuscles.indexOf(x)], {true, false}, reason: x.name);
      }
    });

    test('use the same muscle order as the script that makes them', () {
      final script = File('tool/body/muscles.py').readAsStringSync();
      final names = RegExp(r'NAMES = \[(.*?)\]', dotAll: true).firstMatch(script)!.group(1)!;
      expect([for (final n in RegExp(r'"(\w+)"').allMatches(names)) n.group(1)], [for (final x in mapMuscles) x.name]);
    });
  });

  test('a file that is empty, cut short, or points outside itself is refused', () {
    expect(() => ClayMesh.parse(ByteData(4)), throwsFormatException);
    expect(() => ClayMesh.parse(ByteData(4000)), throwsFormatException);
    expect(() => ClayMesh.parse(_bytes(null, _shipped.length - 1)), throwsFormatException);
    expect(
      () => ClayMesh.parse(_bytes((d) => d.setUint16(d.lengthInBytes - 2, 60000, Endian.little))),
      throwsFormatException,
    );
  });

  group('drawing', () {
    final mesh = ClayMesh.parse(_bytes());
    final painter = ClayPainter(mesh);
    const size = Size(390, 372);
    final none = List.filled(mapMuscles.length, 0.0);

    void draw(double yaw, double sex, {List<double>? lit, ClayColors look = Clay.light}) {
      final r = ui.PictureRecorder();
      painter.paint(Canvas(r), size, ClayPose(yaw: yaw, sex: sex, cy: 0.92, ch: 1.92), lit ?? none, look);
      r.endRecording().dispose();
    }

    /// A place on screen inside [m], or null when this turn hides it.
    Offset? find(Muscle m) {
      final id = mapMuscles.indexOf(m), at = <Offset>[];
      for (var v = 0; v < mesh.points; v++) {
        if (mesh.label[v] == id) at.add(Offset(painter.xy[v * 2], painter.xy[v * 2 + 1]));
      }
      for (var i = 0; i < at.length; i += 7) {
        if (painter.pick(at[i]) == id) return at[i];
      }
      return null;
    }

    test('both bodies and the mix between them stay in the box, all the way round', () {
      for (final sex in [0.0, 0.5, 1.0]) {
        for (var q = 0; q < 8; q++) {
          draw(q * math.pi / 4, sex, look: q.isEven ? Clay.light : Clay.dark);
          for (var i = 0; i < painter.xy.length; i++) {
            final v = painter.xy[i];
            // The toes stand on the lower edge.
            expect(
              v.isFinite && v > 0 && v < (i.isEven ? size.width : size.height + 1),
              isTrue,
              reason: 'shape $sex, turn $q, $v',
            );
          }
        }
      }
    });

    test('every muscle can be tapped from the turn that shows it', () {
      for (final sex in [0.0, 0.5, 1.0]) {
        for (final m in mapMuscles) {
          draw(yawFor(m), sex);
          expect(find(m), isNotNull, reason: '${m.name} at shape $sex');
        }
      }
    });

    test('a tap far from the body picks nothing', () {
      draw(0, 0);
      expect(painter.pick(const Offset(4, 4)), isNull);
      expect(painter.pick(const Offset(386, 368)), isNull);
    });

    testWidgets('a lit muscle is darker in light mode and lighter in dark mode', (tester) async {
      Future<double> at(ClayColors look, double lit) async => (await tester.runAsync(() async {
        final r = ui.PictureRecorder();
        final list = [for (final m in mapMuscles) m == Muscle.chest ? lit : 0.0];
        painter.paint(Canvas(r), size, const ClayPose(yaw: -0.5, sex: 0, cy: 0.92, ch: 1.92), list, look);
        final spot = find(Muscle.chest)!;
        final image = await r.endRecording().toImage(390, 372);
        final d = (await image.toByteData())!;
        image.dispose();
        return d.getUint8((spot.dy.round() * 390 + spot.dx.round()) * 4) / 255;
      }))!;
      expect(await at(Clay.light, 1), lessThan(await at(Clay.light, 0) * 0.8));
      expect(await at(Clay.dark, 1), greaterThan(await at(Clay.dark, 0) * 1.2));
    });
  });

  group('the body on a page', () {
    late ClayMesh mesh;
    setUpAll(() => mesh = ClayMesh.use(_bytes()));

    const box = Size(390, 372);
    final body = find.byType(ClayBody);

    Future<void> pump(WidgetTester tester, Widget child, {bool still = false}) async {
      if (still) {
        tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
          disableAnimations: true,
        );
        addTearDown(tester.platformDispatcher.clearAllTestValues);
      }
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Palette.light),
          home: Align(
            alignment: Alignment.topLeft,
            child: SizedBox.fromSize(size: box, child: child),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    /// Where [m] is on the page when the body has this pose.
    Offset spot(Muscle m, {double yaw = -0.4, double sex = 0}) {
      final p = ClayPainter(mesh), id = mapMuscles.indexOf(m), r = ui.PictureRecorder();
      p.paint(Canvas(r), box, ClayPose(yaw: yaw, sex: sex, cy: 0.92, ch: 1.92), List.filled(22, 0), Clay.light);
      r.endRecording().dispose();
      for (var v = 0; v < mesh.points; v += 5) {
        final at = Offset(p.xy[v * 2], p.xy[v * 2 + 1]);
        if (mesh.label[v] == id && p.pick(at) == id) return at;
      }
      fail('${m.name} does not show');
    }

    ClayBody muscles({ValueChanged<Muscle>? onPick, Map<Muscle, double> lit = const {}, bool female = false}) =>
        ClayBody(female: female, label: 'Muscle map', yaw: -0.4, cy: 0.92, ch: 1.92, lit: lit, onPick: onPick);

    String side(WidgetTester tester) => tester.getSemantics(body).value;

    testWidgets('a tap picks the muscle under the finger', (tester) async {
      final got = <Muscle>[];
      for (final female in [false, true]) {
        await pump(tester, muscles(onPick: got.add, female: female));
        for (final m in [Muscle.chest, Muscle.quads, Muscle.biceps, Muscle.abs]) {
          await tester.tapAt(spot(m, sex: female ? 1 : 0));
          expect(got.last, m);
        }
      }
      final n = got.length;
      await tester.tapAt(const Offset(3, 3));
      expect(got, hasLength(n), reason: 'A tap beside the body does nothing');
    });

    testWidgets('a drag turns it, and a tap then picks from the new side', (tester) async {
      final handle = tester.ensureSemantics(), got = <Muscle>[];
      await pump(tester, muscles(onPick: got.add));
      expect(side(tester), 'Front');
      // Half a turn is π at 0.011 a pixel. The first move only starts the drag,
      // and the finger rests before it lifts, so there is no flick.
      final g = await tester.startGesture(const Offset(40, 180));
      await g.moveBy(const Offset(20, 0));
      await g.moveBy(const Offset(math.pi / 0.011, 0), timeStamp: const Duration(seconds: 1));
      await g.up(timeStamp: const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(side(tester), 'Back');
      await tester.tapAt(spot(Muscle.lats, yaw: math.pi - 0.4));
      expect(got.last, Muscle.lats);
      handle.dispose();
    });

    testWidgets('a flick keeps it turning for a moment, then it stops', (tester) async {
      await pump(tester, muscles());
      await tester.flingFrom(const Offset(60, 180), const Offset(120, 0), 900);
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump(const Duration(milliseconds: 16));
      expect(tester.hasRunningAnimations, isTrue);
      await tester.pumpAndSettle();
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('a screen reader hears the side and turns it a quarter', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, muscles(), still: true);
      expect(tester.getSemantics(body), isSemantics(label: 'Muscle map', value: 'Front', isImage: true));
      tester.semantics.increase(find.semantics.byLabel('Muscle map'));
      await tester.pumpAndSettle();
      expect(side(tester), 'Side');
      tester.semantics.increase(find.semantics.byLabel('Muscle map'));
      await tester.pumpAndSettle();
      expect(side(tester), 'Back');
      tester.semantics.decrease(find.semantics.byLabel('Muscle map'));
      tester.semantics.decrease(find.semantics.byLabel('Muscle map'));
      await tester.pumpAndSettle();
      expect(side(tester), 'Front');
      handle.dispose();
    });

    testWidgets('new muscles glide in, or show at once with reduced motion', (tester) async {
      await pump(tester, muscles(lit: {Muscle.chest: 1}));
      await tester.pumpWidget(const SizedBox());
      for (final still in [false, true]) {
        await pump(tester, muscles(lit: {Muscle.chest: 1}), still: still);
        await tester.pumpWidget(
          MaterialApp(
            theme: buildTheme(Palette.light),
            home: Align(
              alignment: Alignment.topLeft,
              child: SizedBox.fromSize(
                size: box,
                child: muscles(lit: {Muscle.quads: 1}, female: true),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 16));
        expect(tester.binding.transientCallbackCount, still ? 0 : greaterThan(0));
        await tester.pumpAndSettle();
      }
    });

    testWidgets('a page that closes under a finger does not fail', (tester) async {
      await pump(tester, muscles());
      final g = await tester.startGesture(const Offset(100, 180));
      await g.moveBy(const Offset(40, 0));
      await g.moveBy(const Offset(40, 0));
      await tester.pump();
      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isNull);
      await g.up();
      expect(tester.takeException(), isNull);
    });
  });

  group('lit muscles', () {
    final lib = ExerciseLibrary.parse(File('assets/exercises/library.json').readAsStringSync());

    test('the trained muscles are bright and the helpers are dim', () {
      final m = litFor(['bench-press'], lib);
      expect(m[Muscle.chest], 1);
      expect(m[Muscle.triceps], 0.45);
      expect(m.values.every((v) => v == 1 || v == 0.45), isTrue);
    });

    test('a muscle that one exercise trains stays bright when another only uses it', () {
      final a = litFor(['bench-press', 'triceps-pushdown'], lib), b = litFor(['triceps-pushdown', 'bench-press'], lib);
      expect(a[Muscle.triceps], 1);
      expect(b, a);
    });

    test('own and unknown exercises light nothing', () {
      expect(litFor([null, 'user:1', 'lib:Not_A_Move'], lib), isEmpty);
      expect(litFor(['lib:Barbell_Squat'], null), isEmpty, reason: 'Before the library is read');
    });

    test('back muscles show from behind', () {
      expect(math.cos(yawFor(Muscle.lats)), lessThan(0));
      expect(math.cos(yawFor(Muscle.glutes)), lessThan(0));
      expect(math.cos(yawFor(Muscle.chest)), greaterThan(0));
      expect(math.cos(yawFor(null)), greaterThan(0));
    });
  });

  group('exercise groups', () {
    final library = ExerciseLibrary.parse(File('assets/exercises/library.json').readAsStringSync());

    test('every body area and every muscle has its icon on disk', () {
      for (final a in BodyArea.values) {
        expect(File(bodyIconAsset(area: a)).existsSync(), isTrue, reason: a.name);
      }
      for (final m in Muscle.values) {
        expect(File(bodyIconAsset(muscle: m)).existsSync(), isTrue, reason: m.name);
      }
    });

    test('Gym and Home split moves by the kit they need', () {
      Move named(String id) => library.byCatalogId[id]!;
      final pushUp = named('push-up');
      expect(Place.home.fits(pushUp), isTrue);
      expect(Place.gym.fits(pushUp), isFalse);
      final bench = named('bench-press');
      expect(Place.gym.fits(bench), isTrue);
      expect(Place.home.fits(bench), isFalse);
      // Dumbbells work in both places.
      final dbPress = named('lib:Dumbbell_Bench_Press');
      expect(Place.gym.fits(dbPress), isTrue);
      expect(Place.home.fits(dbPress), isTrue);
      // Every muscle has something to do at home and in a gym.
      for (final muscles in areaMuscles.values) {
        for (final m in muscles) {
          final moves = library.moves.where((x) => x.target == m);
          expect(moves.any(Place.home.fits), isTrue, reason: 'home: ${m.label}');
          expect(moves.any(Place.gym.fits), isTrue, reason: 'gym: ${m.label}');
        }
      }
    });
  });
}
