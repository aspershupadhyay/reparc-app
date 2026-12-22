import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' hide Path;

import '../core/chalk.dart';
import '../core/charts.dart';
import '../core/motion.dart';
import '../core/palette.dart';
import '../core/tokens.dart';
import '../domain/track.dart';

/// MapTiler key, given at build time (`--dart-define=MAPTILER_KEY=...`, from
/// the release workflow's secret). Without it there is no map, and no map
/// request leaves the phone (handbook 4.14).
const mapTilerKey = String.fromEnvironment('MAPTILER_KEY');

/// A route drawn in ink on the page, north up. A build with a map key also
/// offers the map; it loads only after a tap.
///
/// While recording ([live]) the drawing grows with the route and the map
/// keeps the newest point in view.
class RouteView extends StatefulWidget {
  const RouteView({super.key, required this.points, this.live = false, this.height = 260, required this.label});

  final List<TrackPoint> points;
  final bool live;
  final double height;

  /// What a screen reader says.
  final String label;

  @override
  State<RouteView> createState() => _RouteViewState();
}

class _RouteViewState extends State<RouteView> with SingleTickerProviderStateMixin {
  /// A saved route draws itself once.
  late final _grow = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400));
  bool _started = false, _map = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    widget.live || reduceMotion(context) ? _grow.value = 1 : _grow.forward();
  }

  @override
  void dispose() {
    _grow.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Bleed(
          child: Semantics(
            label: widget.label,
            image: true,
            child: SizedBox(
              height: widget.height,
              child: _map
                  ? RouteMap(points: widget.points, follow: widget.live)
                  : RepaintBoundary(
                      child: CustomPaint(
                        painter: RoutePainter(widget.points, ink: p.ink, page: p.bg, grow: _grow),
                      ),
                    ),
            ),
          ),
        ),
        if (mapTilerKey.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: Space.m),
            child: Center(
              child: QuietButton(
                label: _map ? 'Hide map' : 'Show map',
                onTap: () => setState(() => _map = !_map),
              ),
            ),
          ),
      ],
    );
  }
}

/// The route on MapTiler's map. [follow] keeps the newest point in view.
class RouteMap extends StatefulWidget {
  const RouteMap({super.key, required this.points, this.follow = false});
  final List<TrackPoint> points;
  final bool follow;

  @override
  State<RouteMap> createState() => _RouteMapState();
}

class _RouteMapState extends State<RouteMap> {
  final _controller = MapController();
  bool _ready = false;

  @override
  void didUpdateWidget(RouteMap old) {
    super.didUpdateWidget(old);
    if (widget.follow && _ready && widget.points.isNotEmpty) {
      final last = widget.points.last;
      _controller.move(LatLng(last.lat, last.lon), _controller.camera.zoom);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final pts = [for (final t in widget.points) LatLng(t.lat, t.lon)];
    final style = p.brightness == Brightness.dark ? 'streets-v2-dark' : 'streets-v2';
    return FlutterMap(
      mapController: _controller,
      options: MapOptions(
        initialCenter: pts.isEmpty ? const LatLng(20.59, 78.96) : pts.last,
        initialZoom: pts.isEmpty ? 4 : 16,
        initialCameraFit: !widget.follow && pts.length > 1
            ? CameraFit.bounds(bounds: LatLngBounds.fromPoints(pts), padding: const EdgeInsets.all(Space.xl))
            : null,
        backgroundColor: p.surfaceAlt,
        onMapReady: () => _ready = true,
        interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
      ),
      children: [
        TileLayer(
          urlTemplate: 'https://api.maptiler.com/maps/$style/256/{z}/{x}/{y}{r}.png?key=$mapTilerKey',
          retinaMode: RetinaMode.isHighDensity(context),
          userAgentPackageName: 'app.reparc.reparc',
          maxNativeZoom: 20,
        ),
        if (pts.length > 1)
          PolylineLayer(
            polylines: [
              Polyline(points: pts, strokeWidth: 4, color: p.ink, borderStrokeWidth: 2, borderColor: p.bg),
            ],
          ),
        if (pts.isNotEmpty)
          MarkerLayer(
            markers: [
              Marker(
                point: pts.last,
                width: 16,
                height: 16,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: p.ink,
                    shape: BoxShape.circle,
                    border: Border.all(color: p.bg, width: 2),
                  ),
                ),
              ),
            ],
          ),
        const RichAttributionWidget(
          attributions: [
            TextSourceAttribution('MapTiler', prependCopyright: true),
            TextSourceAttribution('OpenStreetMap contributors', prependCopyright: true),
          ],
        ),
      ],
    );
  }
}

/// Draws a route as one ink line, scaled to fit. Its shape is true:
/// east-west distances shrink with latitude. A ring marks the start and a
/// dot the end. A pause leaves a gap.
class RoutePainter extends CustomPainter {
  RoutePainter(this.points, {required this.ink, required this.page, required this.grow}) : super(repaint: grow);

  final List<TrackPoint> points;
  final Color ink;
  final Color page;
  final Animation<double> grow;

  Size? _for;
  Path _path = Path();
  Offset _start = Offset.zero, _end = Offset.zero;

  /// The shortest side a route is scaled from, in degrees: about 100 m. A
  /// person who has not moved yet shows as a dot, not as GPS noise.
  static const _least = 100 / 111195;

  void _fit(Size size) {
    if (_for == size) return;
    _for = size;
    final k = math.cos(points.first.lat * math.pi / 180);
    var minX = double.infinity, maxX = -double.infinity, minY = double.infinity, maxY = -double.infinity;
    for (final p in points) {
      final x = p.lon * k, y = p.lat;
      minX = math.min(minX, x);
      maxX = math.max(maxX, x);
      minY = math.min(minY, y);
      maxY = math.max(maxY, y);
    }
    const pad = Space.gutter + 6;
    final scale = math.min(
      (size.width - 2 * pad) / math.max(maxX - minX, _least),
      (size.height - 2 * pad) / math.max(maxY - minY, _least),
    );
    final mx = (minX + maxX) / 2, my = (minY + maxY) / 2;
    Offset at(TrackPoint p) =>
        Offset(size.width / 2 + (p.lon * k - mx) * scale, size.height / 2 + (my - p.lat) * scale);
    final path = Path();
    var last = Offset.infinite;
    for (final (i, p) in points.indexed) {
      final o = at(p);
      if (i == 0 || points[i - 1].segment != p.segment) {
        path.moveTo(o.dx, o.dy);
      } else if ((o - last).distanceSquared >= 1 || i == points.length - 1) {
        // Steps under a pixel add nothing to see.
        path.lineTo(o.dx, o.dy);
      } else {
        continue;
      }
      last = o;
    }
    _path = path;
    _start = at(points.first);
    _end = at(points.last);
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;
    _fit(size);
    final pen = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    var end = _end;
    final v = Motion.glide.transform(grow.value);
    if (v >= 1) {
      canvas.drawPath(_path, pen);
    } else {
      final parts = _path.computeMetrics().toList();
      var left = parts.fold(0.0, (a, m) => a + m.length) * v;
      for (final m in parts) {
        if (left <= 0) break;
        final to = math.min(left, m.length);
        canvas.drawPath(m.extractPath(0, to), pen);
        end = m.getTangentForOffset(to)?.position ?? end;
        left -= m.length;
      }
    }
    canvas
      ..drawCircle(_start, 6, Paint()..color = page)
      ..drawCircle(_start, 4.5, pen..strokeWidth = 2.5)
      ..drawCircle(end, 8, Paint()..color = page)
      ..drawCircle(end, 5.5, Paint()..color = ink);
  }

  @override
  bool shouldRepaint(RoutePainter old) =>
      !identical(old.points, points) || old.ink != ink || old.page != page || old.grow != grow;
}
