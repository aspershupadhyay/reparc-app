import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../rig/anatomy.dart';

/// Muscles drawn on the body. Their index is the id in `bodies.bin`; keep
/// this list in step with `handbook/reviews/2026-12-22-chalk-prototype/body.js`.
const mapMuscles = <Muscle>[
  Muscle.upperChest,
  Muscle.chest,
  Muscle.lowerChest,
  Muscle.lats,
  Muscle.upperBack,
  Muscle.traps,
  Muscle.lowerBack,
  Muscle.frontDelts,
  Muscle.sideDelts,
  Muscle.rearDelts,
  Muscle.biceps,
  Muscle.triceps,
  Muscle.forearms,
  Muscle.quads,
  Muscle.hamstrings,
  Muscle.calves,
  Muscle.adductors,
  Muscle.glutes,
  Muscle.abductors,
  Muscle.abs,
  Muscle.lowerAbs,
  Muscle.obliques,
];

/// Two clothed bodies, a male and a female one, on one mesh, so one map of
/// 22 muscles fits both and the app can blend from one to the other.
///
/// The shapes are MakeHuman's CC0 bodies. `build_bodies.py` in the Chalk
/// prototype's folder makes the asset. Units are metres, feet on y = 0; Y is
/// up, Z points out of the chest, and X points to the figure's left.
class ClayMesh {
  ClayMesh._({
    required this.male,
    required this.female,
    required this.maleNormals,
    required this.femaleNormals,
    required this.first,
    required this.second,
    required this.firstPart,
    required this.secondPart,
    required this.label,
    required this.groove,
    required this.arm,
    required this.maleShade,
    required this.femaleShade,
    required this.triangles,
  });

  static const asset = 'assets/body/bodies.bin';

  /// x y z for each point.
  final Float32List male, female, maleNormals, femaleNormals;

  /// The two muscles that count most at each point, and how much, 0 to 1.
  /// 22 and up is bare skin.
  final Uint8List first, second;
  final Float32List firstPart, secondPart;

  /// The muscle a tap picks at each point, or -1.
  final Int8List label;

  /// How deep in a groove a point is, how much it belongs to an arm, and
  /// how much light the body itself blocks there. 0 to 1.
  final Float32List groove, arm, maleShade, femaleShade;

  /// Three points for each triangle, counter-clockwise seen from outside.
  final Uint16List triangles;

  int get points => male.length ~/ 3;

  static ClayMesh? _cache;
  static Future<ClayMesh>? _loading;

  /// The mesh, when it was loaded before.
  static ClayMesh? get cached => _cache;

  /// Loads the mesh once. The reading happens off the UI thread, so no frame
  /// waits for it.
  static Future<ClayMesh> load([AssetBundle? bundle]) => _loading ??= () async {
    try {
      final d = await (bundle ?? rootBundle).load(asset);
      final bytes = TransferableTypedData.fromList([Uint8List.sublistView(d)]);
      final mesh = await Isolate.run(() => ClayMesh.parse(bytes.materialize().asByteData()));
      return _cache = mesh;
    } catch (_) {
      _loading = null;
      rethrow;
    }
  }();

  /// Reads the mesh at once, for tests and pictures.
  static ClayMesh use(ByteData d) {
    final m = _cache = ClayMesh.parse(d);
    _loading = Future.value(m);
    return m;
  }

  factory ClayMesh.parse(ByteData d) {
    var o = 0;
    if (d.lengthInBytes < 8) throw const FormatException('Not a body mesh');
    final nv = d.getUint32(0, Endian.little), nt = d.getUint32(4, Endian.little);
    o = 8;
    final bytes = nv * 12 + nv * 9;
    if (nv == 0 || nv > 65535 || d.lengthInBytes < 8 + bytes + bytes % 2 + nt * 6) {
      throw const FormatException('The body mesh is cut short');
    }
    Float32List place() {
      final out = Float32List(nv * 3);
      for (var i = 0; i < out.length; i++, o += 2) {
        out[i] = d.getUint16(o, Endian.little) / 65535 * 2.9 - 1;
      }
      return out;
    }

    Uint8List bytesOf() {
      final out = Uint8List(nv);
      for (var i = 0; i < nv; i++) {
        out[i] = d.getUint8(o++);
      }
      return out;
    }

    Float32List part() {
      final b = bytesOf(), out = Float32List(nv);
      for (var i = 0; i < nv; i++) {
        out[i] = b[i] / 255;
      }
      return out;
    }

    final male = place(), female = place();
    final first = bytesOf(), second = bytesOf(), label = Int8List.fromList([for (final b in bytesOf()) b.toSigned(8)]);
    final p1 = part(), p2 = part(), groove = part(), arm = part(), shadeM = part(), shadeF = part();
    o += o % 2;
    final tri = Uint16List(nt * 3);
    for (var i = 0; i < tri.length; i++, o += 2) {
      final v = d.getUint16(o, Endian.little);
      if (v >= nv) throw const FormatException('The body mesh points outside itself');
      tri[i] = v;
    }
    return ClayMesh._(
      male: male,
      female: female,
      maleNormals: _normals(male, tri),
      femaleNormals: _normals(female, tri),
      first: first,
      second: second,
      firstPart: p1,
      secondPart: p2,
      label: label,
      groove: groove,
      arm: arm,
      maleShade: shadeM,
      femaleShade: shadeF,
      triangles: tri,
    );
  }

  static Float32List _normals(Float32List p, Uint16List tri) {
    final n = Float32List(p.length);
    for (var t = 0; t < tri.length; t += 3) {
      final a = tri[t] * 3, b = tri[t + 1] * 3, c = tri[t + 2] * 3;
      final ux = p[b] - p[a], uy = p[b + 1] - p[a + 1], uz = p[b + 2] - p[a + 2];
      final vx = p[c] - p[a], vy = p[c + 1] - p[a + 1], vz = p[c + 2] - p[a + 2];
      final x = uy * vz - uz * vy, y = uz * vx - ux * vz, z = ux * vy - uy * vx;
      for (final i in [a, b, c]) {
        n[i] += x;
        n[i + 1] += y;
        n[i + 2] += z;
      }
    }
    for (var i = 0; i < n.length; i += 3) {
      final l = math.sqrt(n[i] * n[i] + n[i + 1] * n[i + 1] + n[i + 2] * n[i + 2]);
      if (l == 0) continue;
      n[i] /= l;
      n[i + 1] /= l;
      n[i + 2] /= l;
    }
    return n;
  }
}

/// The body mesh, loaded once from the app's assets.
final clayMeshProvider = FutureProvider<ClayMesh>((ref) => ClayMesh.load());
