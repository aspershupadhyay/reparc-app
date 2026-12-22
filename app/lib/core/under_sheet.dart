import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'tokens.dart';

/// Puts a page a little back while a sheet is over it: smaller, and with
/// round corners.
///
/// It only paints. The page keeps its place in the tree, its size, and its
/// words for a screen reader, which cannot reach it while the sheet is up.
/// (Flutter's own way, `delegatedTransition`, wraps the page anew for each
/// sheet. That moves the whole page in the tree, and breaks the
/// accessibility tree when a row is at the edge of the list.)
class UnderSheet extends SingleChildRenderObjectWidget {
  UnderSheet({super.key, required this.route, required Widget child}) : super(child: RepaintBoundary(child: child));

  /// The page's own route.
  final Route<dynamic> route;

  static final _sheets = Expando<ValueNotifier<Animation<double>?>>();

  /// The movement of the sheet over [route]. The sheet sets it.
  static ValueNotifier<Animation<double>?> of(Route<dynamic> route) => _sheets[route] ??= ValueNotifier(null);

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderUnderSheet(of(route));

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) =>
      (renderObject as _RenderUnderSheet).source = of(route);
}

class _RenderUnderSheet extends RenderProxyBox {
  _RenderUnderSheet(this._source);

  final _move = LayerHandle<TransformLayer>();
  final _clip = LayerHandle<ClipRRectLayer>();

  ValueListenable<Animation<double>?> _source;
  set source(ValueListenable<Animation<double>?> v) {
    if (v == _source) return;
    if (attached) _source.removeListener(_follow);
    _source = v;
    if (attached) {
      v.addListener(_follow);
      _follow();
    }
  }

  Animation<double>? _sheet;
  void _follow() {
    _sheet?.removeListener(markNeedsPaint);
    _sheet = attached ? _source.value : null;
    _sheet?.addListener(markNeedsPaint);
    markNeedsPaint();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _source.addListener(_follow);
    _follow();
  }

  @override
  void detach() {
    _source.removeListener(_follow);
    _sheet?.removeListener(markNeedsPaint);
    _sheet = null;
    super.detach();
  }

  @override
  void dispose() {
    _move.layer = null;
    _clip.layer = null;
    super.dispose();
  }

  double get _v => Motion.glide.transform((_sheet?.value ?? 0).clamp(0.0, 1.0));

  Matrix4 _matrix(double v) {
    final scale = 1 - 0.06 * v;
    return Matrix4.translationValues(size.width * (1 - scale) / 2, 10 * v, 0)..scaleByDouble(scale, scale, 1, 1);
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) => transform.multiply(_matrix(_v));

  @override
  void paint(PaintingContext context, Offset offset) {
    final v = _v;
    if (v == 0) {
      _move.layer = null;
      _clip.layer = null;
      return super.paint(context, offset);
    }
    context.canvas.drawRect(offset & size, Paint()..color = Colors.black);
    _move.layer = context.pushTransform(needsCompositing, offset, _matrix(v), (context, offset) {
      _clip.layer = context.pushClipRRect(
        needsCompositing,
        offset,
        Offset.zero & size,
        RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(28 * v)),
        super.paint,
        oldLayer: _clip.layer,
      );
    }, oldLayer: _move.layer);
  }
}
