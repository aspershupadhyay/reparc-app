import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'clay_model.dart';

/// How the body stands in its box.
class ClayPose {
  const ClayPose({required this.yaw, required this.sex, required this.cy, required this.ch});

  /// The turn in radians. 0 shows the front, π the back.
  final double yaw;

  /// 0 is the male body, 1 the female one, and between them a blend.
  final double sex;

  /// The height in metres at the middle of the box, and how many metres the
  /// box shows from top to bottom.
  final double cy, ch;
}

typedef ClayColors = ({Color clay, Color lit, Color rim, bool dark});

double _smooth(double a, double b, double x) {
  final t = ((x - a) / (b - a)).clamp(0.0, 1.0);
  return t * t * (3 - 2 * t);
}

double _step(double edge, double x) => x < edge ? 0 : 1;
double _mix(double a, double b, double t) => a + (b - a) * t;
double _band(double x, double a, double b, double e) => _smooth(a - e, a + e, x) * (1 - _smooth(b - e, b + e, x));

/// Shades and draws a [ClayMesh]. It keeps its buffers, so turning the body
/// makes no garbage beyond the frame's own vertices.
///
/// The look is the accepted prototype's: plain clay, shorts on both bodies
/// and a sports top on the female one, one key light from the upper left,
/// and lit muscles in the ink colour.
class ClayPainter {
  ClayPainter(this.mesh)
    : _pos = Float32List(mesh.points * 3),
      _nrm = Float32List(mesh.points * 3),
      _tone = Float32List(mesh.points),
      _take = Float32List(mesh.points),
      _open = Float32List(mesh.points),
      _gloss = Float32List(mesh.points),
      _edge = Float32List(mesh.points),
      xy = Float32List(mesh.points * 2),
      _z = Float32List(mesh.points),
      _colors = Int32List(mesh.points),
      _keep = Int32List(mesh.triangles.length ~/ 3),
      _slot = Int32List(mesh.triangles.length ~/ 3),
      _index = Uint16List(mesh.triangles.length);

  final ClayMesh mesh;
  final Float32List _pos, _nrm, _tone, _take, _open, _gloss, _edge, _z;

  /// Where each point landed in the last frame.
  final Float32List xy;
  final Int32List _colors, _keep, _slot;
  final Uint16List _index;
  final _start = Int32List(_buckets + 1);
  double? _sex;
  bool? _dark;
  Size _size = Size.zero;

  static const _buckets = 2048;

  /// Everything about a point that a turn does not change: its place, its
  /// clothes, and how much light reaches it.
  void _dress(double sex, bool dark) {
    if (_sex == sex && _dark == dark) return;
    _sex = sex;
    _dark = dark;
    final m = mesh, tall = _mix(1.78, 1.68, sex), top = _step(0.5, sex);
    final cloth0 = dark ? 0.6 : 0.72, lose = dark ? 0.5 : 0.22;
    for (var v = 0, i = 0; v < m.points; v++, i += 3) {
      final px = _pos[i] = _mix(m.male[i], m.female[i], sex);
      final py = _pos[i + 1] = _mix(m.male[i + 1], m.female[i + 1], sex);
      final pz = _pos[i + 2] = _mix(m.male[i + 2], m.female[i + 2], sex);
      final nx = _mix(m.maleNormals[i], m.femaleNormals[i], sex);
      final ny = _mix(m.maleNormals[i + 1], m.femaleNormals[i + 1], sex);
      final nz = _mix(m.maleNormals[i + 2], m.femaleNormals[i + 2], sex);
      final l = math.sqrt(nx * nx + ny * ny + nz * nz), k = l == 0 ? 0.0 : 1 / l;
      _nrm[i] = nx * k;
      _nrm[i + 1] = ny * k;
      _nrm[i + 2] = nz * k;
      // The clothes are cut by their height on the body.
      final x = px.abs() / tall, y = py / tall, z = pz / tall;
      final skin = _smooth(0.35, 0.65, m.arm[v]), front = _smooth(-0.01, 0.01, z);
      const e = 0.0024;
      final neck = _mix(0.79, 0.765, front) + x * x * _mix(4, 9, front);
      final hole = 0.071 + 0.036 * _smooth(0.805, 0.742, y);
      final shorts = _band(y, 0.385 + x * 0.12, 0.572, e);
      final bra = top == 0
          ? 0.0
          : _band(y, 0.695, 0.86, e) *
                (1 - _smooth(hole - e, hole + e, x) * _step(0.742, y)) *
                (1 - _smooth(neck - e, neck + e, y) * (1 - _smooth(0.0508, 0.0532, x)));
      final cloth = math.max(shorts, bra) * (1 - skin);
      final hem = math.max(_band(y, 0.562, 0.572, 0.0008), bra * _band(y, 0.695, 0.704, 0.0008)) * (1 - skin);
      final a = _mix(m.maleShade[v], m.femaleShade[v], sex);
      _tone[v] = _mix(1, cloth0, cloth) * (1 - hem * 0.18);
      _take[v] = 1 - cloth * lose;
      _open[v] = (1 - 0.55 * a) * (1 - 0.2 * m.groove[v] * (1 - cloth * 0.7));
      _gloss[v] = (1 - a) * (1 - cloth * 0.8);
      _edge[v] = 1 - a;
    }
  }

  /// Draws the body into [size]. [lit] holds 0 to 1 for each of
  /// [mapMuscles].
  void paint(Canvas canvas, Size size, ClayPose pose, List<double> lit, ClayColors look) {
    if (size.isEmpty) return;
    _size = size;
    _dress(pose.sex, look.dark);
    final m = mesh, n = m.points, c = math.cos(pose.yaw), s = math.sin(pose.yaw);
    final k = size.height / pose.ch, cx = size.width / 2, cy = size.height / 2;
    final cr = look.clay.r, cg = look.clay.g, cb = look.clay.b;
    final lr = look.lit.r, lg = look.lit.g, lb = look.lit.b;
    final rr = look.rim.r, rg = look.rim.g, rb = look.rim.b;
    final base = look.dark ? 0.4 : 0.44;
    // The key, fill, and highlight directions, each one unit long.
    const kl = 1.0952169, fl = 0.9486833, hl = 1.1521719;
    for (var v = 0, i = 0; v < n; v++, i += 3) {
      final x0 = _pos[i], z0 = _pos[i + 2];
      final x = c * x0 + s * z0, z = c * z0 - s * x0, w = 1 / (1 - z * 0.16);
      xy[v * 2] = cx + x * k * w;
      xy[v * 2 + 1] = cy - (_pos[i + 1] - pose.cy) * k * w;
      _z[v] = z;
      final nx0 = _nrm[i], ny = _nrm[i + 1], nz0 = _nrm[i + 2];
      final nx = c * nx0 + s * nz0, nz = c * nz0 - s * nx0;
      final a = m.first[v], b = m.second[v];
      final t = ((a < 22 ? m.firstPart[v] * lit[a] : 0) + (b < 22 ? m.secondPart[v] * lit[b] : 0)) * _take[v];
      var key = (-0.5 * nx + 0.75 * ny + 0.62 * nz) / kl;
      if (key < 0) key = 0;
      var fill = (0.8 * nx + 0.1 * ny + 0.5 * nz) / fl;
      if (fill < 0) fill = 0;
      final d = (base + 0.6 * key + 0.16 * fill + 0.1 * (0.5 + 0.5 * ny)) * _open[v];
      var h = (-0.35 * nx + 0.55 * ny + 0.95 * nz) / hl;
      var spec = 0.0;
      if (h > 0.7) {
        // The 28th power, by squares.
        h *= h;
        final h4 = h * h, h8 = h4 * h4, h16 = h8 * h8;
        spec = h16 * h8 * h4 * (0.05 + (t > 1 ? 1 : t) * 0.05) * _gloss[v];
      }
      final e = 1 - (nz < 0 ? 0 : nz), rim = e * e * e * _edge[v], u = _tone[v] * (1 - t);
      final r = (cr * u + lr * t) * d + spec + rr * rim;
      final g = (cg * u + lg * t) * d + spec + rg * rim;
      final bl = (cb * u + lb * t) * d + spec + rb * rim;
      _colors[v] =
          0xFF000000 |
          ((r >= 1 ? 255 : (r * 255).toInt()) << 16) |
          ((g >= 1 ? 255 : (g * 255).toInt()) << 8) |
          (bl >= 1 ? 255 : (bl * 255).toInt());
    }
    final count = _sort();
    final shape = Vertices.raw(
      VertexMode.triangles,
      xy,
      colors: _colors,
      indices: Uint16List.sublistView(_index, 0, count * 3),
    );
    canvas.drawVertices(shape, BlendMode.dst, Paint());
    shape.dispose();
  }

  /// Keeps the triangles that face the viewer, far ones first.
  int _sort() {
    final tri = mesh.triangles, all = tri.length ~/ 3;
    var count = 0;
    var lo = double.infinity, hi = double.negativeInfinity;
    for (var t = 0, j = 0; t < all; t++, j += 3) {
      final a = tri[j], b = tri[j + 1], c = tri[j + 2];
      final ax = xy[a * 2], ay = xy[a * 2 + 1];
      // Screen y points down, so a face that looks at us has a negative area.
      if ((xy[b * 2] - ax) * (xy[c * 2 + 1] - ay) - (xy[b * 2 + 1] - ay) * (xy[c * 2] - ax) >= 0) continue;
      final d = _z[a] + _z[b] + _z[c];
      if (d < lo) lo = d;
      if (d > hi) hi = d;
      _keep[count++] = t;
    }
    _start.fillRange(0, _start.length, 0);
    final f = (_buckets - 1) / math.max(hi - lo, 1e-6);
    for (var q = 0; q < count; q++) {
      final j = _keep[q] * 3;
      final b = ((_z[tri[j]] + _z[tri[j + 1]] + _z[tri[j + 2]] - lo) * f).toInt();
      _slot[q] = b;
      _start[b + 1]++;
    }
    for (var b = 0; b < _buckets; b++) {
      _start[b + 1] += _start[b];
    }
    for (var q = 0; q < count; q++) {
      final at = _start[_slot[q]]++ * 3, j = _keep[q] * 3;
      _index[at] = tri[j];
      _index[at + 1] = tri[j + 1];
      _index[at + 2] = tri[j + 2];
    }
    return count;
  }

  /// The muscle (an index into [mapMuscles]) under [p] in the last frame, or
  /// null. A tap on bare skin or just beside the body takes the nearest one.
  int? pick(Offset p) {
    final tri = mesh.triangles, near2 = math.pow(_size.height * 0.03, 2);
    var best = double.negativeInfinity, hit = -1, near = double.infinity, close = -1;
    for (var j = 0; j < tri.length; j += 3) {
      final a = tri[j], b = tri[j + 1], c = tri[j + 2];
      final ax = xy[a * 2], ay = xy[a * 2 + 1], bx = xy[b * 2], by = xy[b * 2 + 1], qx = xy[c * 2], qy = xy[c * 2 + 1];
      final area = (bx - ax) * (qy - ay) - (by - ay) * (qx - ax);
      if (area >= 0) continue;
      final u = ((bx - p.dx) * (qy - p.dy) - (by - p.dy) * (qx - p.dx)) / area;
      final v = ((qx - p.dx) * (ay - p.dy) - (qy - p.dy) * (ax - p.dx)) / area, w = 1 - u - v;
      final l = mesh.label[a];
      if (u >= 0 && v >= 0 && w >= 0) {
        final z = u * _z[a] + v * _z[b] + w * _z[c];
        if (z > best) {
          best = z;
          hit = l;
        }
      } else if (l >= 0) {
        final d = (ax - p.dx) * (ax - p.dx) + (ay - p.dy) * (ay - p.dy);
        if (d < near) {
          near = d;
          close = l;
        }
      }
    }
    if (hit >= 0) return hit;
    return close >= 0 && near < near2 ? close : null;
  }
}
