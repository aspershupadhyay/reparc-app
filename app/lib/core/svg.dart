import 'dart:ui';

final _paths = <String, Path>{};

/// A path from SVG path data (`d`), kept after the first use. The app's
/// icons and food drawings are written this way.
///
/// Reads M, L, H, V, C, S, Q, T, A, and Z, absolute and relative.
Path svgPath(String d) => _paths[d] ??= _parse(d);

final _token = RegExp(r'[MmLlHhVvCcSsQqTtAaZz]|[-+]?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?');

Path _parse(String d) {
  final t = [for (final m in _token.allMatches(d)) m[0]!];
  final path = Path();
  var i = 0;
  var x = 0.0, y = 0.0, sx = 0.0, sy = 0.0;
  // The last control point, for S and T.
  double? cx, cy, qx, qy;
  var cmd = '';

  bool isNumber() => i < t.length && !RegExp('[A-Za-z]').hasMatch(t[i][0]);
  double n() => double.parse(t[i++]);

  /// A flag in an arc is one digit, and may touch the next number: "01".
  bool flag() {
    final s = t[i];
    if (s.length > 1 && (s[0] == '0' || s[0] == '1')) {
      t[i] = s.substring(1);
      return s[0] == '1';
    }
    i++;
    return s == '1';
  }

  while (i < t.length) {
    if (!isNumber()) cmd = t[i++];
    final rel = cmd == cmd.toLowerCase();
    final ox = rel ? x : 0.0, oy = rel ? y : 0.0;
    var keepC = false, keepQ = false;
    switch (cmd.toUpperCase()) {
      case 'M':
        x = ox + n();
        y = oy + n();
        path.moveTo(x, y);
        sx = x;
        sy = y;
        // More pairs after a move are lines.
        cmd = rel ? 'l' : 'L';
      case 'L':
        x = ox + n();
        y = oy + n();
        path.lineTo(x, y);
      case 'H':
        x = ox + n();
        path.lineTo(x, y);
      case 'V':
        y = oy + n();
        path.lineTo(x, y);
      case 'C' || 'S':
        final double ax, ay;
        if (cmd.toUpperCase() == 'C') {
          ax = ox + n();
          ay = oy + n();
        } else {
          ax = 2 * x - (cx ?? x);
          ay = 2 * y - (cy ?? y);
        }
        cx = ox + n();
        cy = oy + n();
        x = ox + n();
        y = oy + n();
        path.cubicTo(ax, ay, cx, cy, x, y);
        keepC = true;
      case 'Q' || 'T':
        if (cmd.toUpperCase() == 'Q') {
          qx = ox + n();
          qy = oy + n();
        } else {
          qx = 2 * x - (qx ?? x);
          qy = 2 * y - (qy ?? y);
        }
        x = ox + n();
        y = oy + n();
        path.quadraticBezierTo(qx, qy, x, y);
        keepQ = true;
      case 'A':
        final rx = n(), ry = n(), turn = n();
        final large = flag(), sweep = flag();
        x = ox + n();
        y = oy + n();
        path.arcToPoint(
          Offset(x, y),
          radius: Radius.elliptical(rx, ry),
          rotation: turn,
          largeArc: large,
          clockwise: sweep,
        );
      case 'Z':
        path.close();
        x = sx;
        y = sy;
      default:
        throw FormatException('Not a path command', cmd);
    }
    if (!keepC) cx = cy = null;
    if (!keepQ) qx = qy = null;
  }
  return path;
}
