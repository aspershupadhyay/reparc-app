import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'motion.dart';
import 'palette.dart';
import 'theme.dart';
import 'tokens.dart';

/// Shared parts of the Chalk look: pages without cards, text tabs, rolling
/// numbers, and plain rows (handbook 3.8, D-040).

/// Widest a column of text and charts gets on a tablet or a foldable.
const double maxColumn = 620;

/// Side margins for [width]: the gutter on a phone, more on a wide screen.
double sideFor(double width) => math.max(Space.gutter, (width - maxColumn) / 2);

/// One scrolling page. The title is part of the page; a small copy of it
/// appears in the bar once the large one has scrolled away.
class AppPage extends StatefulWidget {
  const AppPage({
    super.key,
    required this.title,
    this.back = false,
    this.actions = const [],
    this.slivers,
    this.children,
    this.bottom,
    this.controller,
    this.onBack,
    this.top = Space.xs,
  }) : assert((slivers == null) != (children == null), 'Give slivers or children');

  final String title;

  /// Shows a back button. Tabs have none.
  final bool back;
  final VoidCallback? onBack;
  final List<Widget> actions;

  /// Lazy parts for long lists. They get the page's side margins.
  final List<Widget>? slivers;
  final List<Widget>? children;

  /// The page's one main button, kept in reach under the list.
  final Widget? bottom;
  final ScrollController? controller;
  final double top;

  @override
  State<AppPage> createState() => _AppPageState();
}

class _AppPageState extends State<AppPage> {
  final _scrolled = ValueNotifier(false);

  @override
  void dispose() {
    _scrolled.dispose();
    super.dispose();
  }

  bool _onScroll(ScrollNotification n) {
    if (n.depth == 0 && n.metrics.axis == Axis.vertical) _scrolled.value = n.metrics.pixels > 46;
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final media = MediaQuery.of(context);
    final side = sideFor(media.size.width);
    const bar = 48.0;
    return Scaffold(
      backgroundColor: p.bg,
      bottomNavigationBar: widget.bottom,
      body: Stack(
        children: [
          NotificationListener<ScrollNotification>(
            onNotification: _onScroll,
            child: CustomScrollView(
              controller: widget.controller,
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              slivers: [
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(side, media.padding.top + bar + widget.top, side, Space.xxl + Space.l),
                  sliver: SliverMainAxisGroup(
                    slivers:
                        widget.slivers ??
                        [
                          SliverList.list(children: widget.children!),
                        ],
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            child: ValueListenableBuilder(
              valueListenable: _scrolled,
              builder: (context, on, child) => AnimatedContainer(
                duration: motionOf(context, Motion.standard),
                padding: EdgeInsets.only(top: media.padding.top),
                decoration: BoxDecoration(
                  color: on || widget.back ? p.bg : p.bg.withValues(alpha: 0),
                  border: Border(bottom: BorderSide(color: on ? p.line : p.line.withValues(alpha: 0), width: 1)),
                ),
                child: child,
              ),
              child: SizedBox(
                height: bar,
                child: Stack(
                  children: [
                    if (widget.back)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Padding(
                          padding: const EdgeInsets.only(left: Space.s),
                          child: IconButton(
                            tooltip: 'Back',
                            onPressed: widget.onBack ?? () => Navigator.maybePop(context),
                            icon: const Icon(LucideIcons.chevronLeft, size: 26),
                          ),
                        ),
                      ),
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 64),
                        child: ExcludeSemantics(
                          child: ValueListenableBuilder(
                            valueListenable: _scrolled,
                            builder: (context, on, child) => AnimatedSlide(
                              duration: motionOf(context, Motion.standard),
                              curve: Motion.glide,
                              offset: Offset(0, on ? 0 : 0.25),
                              child: AnimatedOpacity(
                                duration: motionOf(context, Motion.standard),
                                opacity: on ? 1 : 0,
                                child: child,
                              ),
                            ),
                            child: Text(
                              widget.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (widget.actions.isNotEmpty)
                      Align(
                        alignment: Alignment.centerRight,
                        child: Padding(
                          padding: const EdgeInsets.only(right: Space.s),
                          child: Row(mainAxisSize: MainAxisSize.min, children: widget.actions),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The page's large title, with one short line under it when it helps.
class PageTitle extends StatelessWidget {
  const PageTitle(this.title, {super.key, this.sub, this.bottom = Space.l});
  final String title;
  final String? sub;
  final double bottom;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(header: true, child: Text(title, style: t.displaySmall)),
          if (sub != null) ...[
            const SizedBox(height: 6),
            Text(sub!, style: t.bodyLarge?.copyWith(color: context.pal.inkSoft)),
          ],
        ],
      ),
    );
  }
}

/// A section on a page: space above, a heading, and an optional line of
/// explanation.
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key, this.sub, this.action, this.top = Space.section, this.bottom = Space.s});
  final String title;
  final String? sub;
  final Widget? action;
  final double top;
  final double bottom;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: EdgeInsets.only(top: top, bottom: bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(header: true, child: Text(title, style: t.titleLarge)),
              ),
              ?action,
            ],
          ),
          if (sub != null) ...[const SizedBox(height: 2), Text(sub!, style: t.bodySmall)],
        ],
      ),
    );
  }
}

/// Shrinks a little while a finger is on it. The app's press feedback.
class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.child,
    required this.onTap,
    this.onLongPress,
    this.label,
    this.scale = 0.97,
    this.dim = 1,
    this.selected,
    this.excludeChild = false,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  /// What a screen reader says. Null reads the child's own text.
  final String? label;
  final double scale;

  /// Opacity while pressed, for rows that should not move.
  final double dim;
  final bool? selected;
  final bool excludeChild;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  void _set(bool v) {
    if (_down != v && mounted) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    final on = widget.onTap != null;
    Widget c = AnimatedScale(
      scale: _down ? widget.scale : 1,
      duration: motionOf(context, Motion.quick),
      curve: Motion.glide,
      child: widget.child,
    );
    if (widget.dim < 1) {
      c = AnimatedOpacity(opacity: _down ? widget.dim : 1, duration: motionOf(context, Motion.quick), child: c);
    }
    return Semantics(
      button: true,
      enabled: on,
      label: widget.label,
      selected: widget.selected,
      excludeSemantics: widget.label != null || widget.excludeChild,
      onTap: widget.onTap,
      child: _Focusable(
        onTap: widget.onTap,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTapDown: on ? (_) => _set(true) : null,
          onTapUp: on ? (_) => _set(false) : null,
          onTapCancel: on ? () => _set(false) : null,
          onTap: widget.onTap,
          onLongPress: widget.onLongPress,
          child: c,
        ),
      ),
    );
  }
}

/// Keyboard and switch access for [Pressable]: a ring when focused, and
/// Enter or Space to activate.
class _Focusable extends StatefulWidget {
  const _Focusable({required this.child, required this.onTap});
  final Widget child;
  final VoidCallback? onTap;

  @override
  State<_Focusable> createState() => _FocusableState();
}

class _FocusableState extends State<_Focusable> {
  bool _focus = false;

  @override
  Widget build(BuildContext context) => FocusableActionDetector(
    enabled: widget.onTap != null,
    onShowFocusHighlight: (v) => setState(() => _focus = v),
    includeFocusSemantics: false,
    actions: {
      ActivateIntent: CallbackAction<ActivateIntent>(
        onInvoke: (_) {
          widget.onTap?.call();
          return null;
        },
      ),
    },
    child: DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        borderRadius: Radii.small,
        border: _focus ? Border.all(color: context.pal.ink, width: 2) : null,
      ),
      child: widget.child,
    ),
  );
}

/// A plain row with a hairline under it: a label, an optional second line,
/// and one value. It opens something when [onTap] is set.
class LineRow extends StatelessWidget {
  const LineRow({
    super.key,
    required this.title,
    this.sub,
    this.value,
    this.lead,
    this.trail,
    this.onTap,
    this.onLongPress,
    this.last = false,
    this.strong = false,
    this.chevron = false,
    this.semanticLabel,
    this.minHeight = 56,
  });

  final String title;
  final String? sub;
  final String? value;
  final Widget? lead;
  final Widget? trail;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  /// No hairline under the last row.
  final bool last;

  /// Today's row, or the one that is selected.
  final bool strong;
  final bool chevron;
  final String? semanticLabel;
  final double minHeight;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final p = context.pal;
    // With large text the value goes under the title instead of squeezing it.
    final stacked = value != null && MediaQuery.textScalerOf(context).scale(10) > 14;
    final titleStyle = strong ? t.titleMedium : t.bodyLarge;
    final valueText = value == null
        ? null
        : Text(
            value!,
            style: t.bodyMedium?.tabular.copyWith(color: strong ? p.ink : p.inkSoft),
            textAlign: stacked ? TextAlign.start : TextAlign.end,
          );
    final row = DecoratedBox(
      decoration: BoxDecoration(
        border: last ? null : Border(bottom: BorderSide(color: p.line, width: 1)),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: minHeight),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            children: [
              if (lead != null) ...[lead!, const SizedBox(width: 14)],
              Expanded(
                flex: 3,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(title, style: titleStyle),
                    if (sub != null) Text(sub!, style: t.bodySmall),
                    if (stacked) valueText!,
                  ],
                ),
              ),
              if (valueText != null && !stacked) ...[
                const SizedBox(width: Space.m),
                Flexible(flex: 2, child: valueText),
              ],
              if (trail != null) ...[const SizedBox(width: Space.m), trail!],
              if (chevron) ...[
                const SizedBox(width: 6),
                Icon(LucideIcons.chevronRight, size: 18, color: p.inkSoft),
              ],
            ],
          ),
        ),
      ),
    );
    if (onTap == null) return MergeSemantics(child: row);
    return Pressable(
      onTap: onTap,
      onLongPress: onLongPress,
      label: semanticLabel ?? [title, ?sub, ?value].join('. '),
      scale: 1,
      dim: 0.5,
      child: row,
    );
  }
}

/// A row with a switch.
class SwitchRow extends StatelessWidget {
  const SwitchRow({
    super.key,
    required this.title,
    this.sub,
    required this.value,
    required this.onChanged,
    this.last = false,
  });
  final String title;
  final String? sub;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final bool last;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: LineRow(
      title: title,
      sub: sub,
      last: last,
      trail: Switch(value: value, onChanged: onChanged),
    ),
  );
}

/// A small quiet button for a second choice.
class QuietButton extends StatelessWidget {
  const QuietButton({super.key, required this.label, required this.onTap, this.icon, this.expand = false, this.on});
  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final bool expand;

  /// Set for a chip that can be selected.
  final bool? on;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final t = Theme.of(context).textTheme;
    final sel = on ?? false;
    final fg = sel ? p.inverse : p.ink;
    final body = AnimatedContainer(
      duration: motionOf(context, Motion.standard),
      constraints: const BoxConstraints(minHeight: minTarget, minWidth: minTarget),
      padding: const EdgeInsets.symmetric(horizontal: Space.l + 2, vertical: Space.s),
      decoration: BoxDecoration(color: sel ? p.ink : p.surfaceAlt, borderRadius: BorderRadius.circular(24)),
      child: Row(
        mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (icon != null) ...[Icon(icon, size: 18, color: fg), const SizedBox(width: Space.s)],
          Flexible(
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: t.labelMedium?.copyWith(color: fg),
            ),
          ),
        ],
      ),
    );
    return Opacity(
      opacity: onTap == null ? 0.4 : 1,
      child: Pressable(onTap: onTap, label: label, selected: on, scale: 0.965, child: body),
    );
  }
}

/// A big number with its unit, and one line under it.
class BigNumber extends StatelessWidget {
  const BigNumber({
    super.key,
    required this.value,
    this.unit,
    this.caption,
    this.large = true,
    this.semanticLabel,
    this.color,
  });
  final String value;
  final String? unit;
  final String? caption;
  final bool large;
  final String? semanticLabel;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final p = context.pal;
    final style = (large ? t.displayLarge : t.headlineSmall)!.tabular.copyWith(color: color ?? p.ink);
    return Semantics(
      label: semanticLabel ?? [value, ?unit, ?caption].join(' '),
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Roll(value, style: style),
                if (unit != null)
                  Text(' $unit', style: (large ? t.titleLarge : t.titleMedium)?.copyWith(color: color ?? p.ink)),
              ],
            ),
          ),
          if (caption != null) ...[
            const SizedBox(height: 2),
            // The line keeps its height while a finger reads a chart.
            Text(caption!, style: t.bodyMedium?.copyWith(color: p.inkSoft)),
          ],
        ],
      ),
    );
  }
}

/// A number whose digits roll to their new value, like a counter. Only the
/// digits that change move. With reduced motion it changes at once.
class Roll extends StatefulWidget {
  const Roll(this.text, {super.key, required this.style, this.duration = Motion.settle});
  final String text;
  final TextStyle style;
  final Duration duration;

  @override
  State<Roll> createState() => _RollState();
}

class _RollState extends State<Roll> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, value: 1);
  late String _from = widget.text;

  @override
  void didUpdateWidget(Roll old) {
    super.didUpdateWidget(old);
    if (old.text == widget.text) return;
    _from = old.text;
    if (reduceMotion(context)) {
      _c.value = 1;
    } else {
      _c.duration = widget.duration;
      _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _RollBox(
    text: widget.text,
    from: _from,
    style: DefaultTextStyle.of(context).style.merge(widget.style),
    scaler: MediaQuery.textScalerOf(context),
    animation: _c,
  );
}

class _RollBox extends LeafRenderObjectWidget {
  const _RollBox({
    required this.text,
    required this.from,
    required this.style,
    required this.scaler,
    required this.animation,
  });
  final String text;
  final String from;
  final TextStyle style;
  final TextScaler scaler;
  final Animation<double> animation;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderRoll(text, from, style, scaler, animation);

  @override
  void updateRenderObject(BuildContext context, _RenderRoll r) => r.update(text, from, style, scaler, animation);
}

class _RenderRoll extends RenderBox {
  _RenderRoll(this._text, this._from, this._style, this._scaler, this._animation);

  String _text;
  String _from;
  TextStyle _style;
  TextScaler _scaler;
  Animation<double> _animation;
  final Map<String, TextPainter> _glyphs = {};

  void update(String text, String from, TextStyle style, TextScaler scaler, Animation<double> animation) {
    if (!identical(animation, _animation)) {
      if (attached) _animation.removeListener(markNeedsPaint);
      _animation = animation;
      if (attached) _animation.addListener(markNeedsPaint);
    }
    final layout =
        text.length != _text.length ||
        style.compareTo(_style).index >= RenderComparison.layout.index ||
        scaler != _scaler;
    if (style != _style || scaler != _scaler) _clear();
    final shape = _shape(text) != _shape(_text);
    _text = text;
    _from = from;
    _style = style;
    _scaler = scaler;
    layout || shape ? markNeedsLayout() : markNeedsPaint();
    markNeedsSemanticsUpdate();
  }

  static String _shape(String s) => s.replaceAll(RegExp(r'\d'), '0');

  void _clear() {
    for (final g in _glyphs.values) {
      g.dispose();
    }
    _glyphs.clear();
  }

  TextPainter _glyph(String ch) => _glyphs[ch] ??= TextPainter(
    text: TextSpan(text: ch, style: _style),
    textDirection: TextDirection.ltr,
    textScaler: _scaler,
  )..layout();

  static bool _digit(String c) => c.length == 1 && c.codeUnitAt(0) >= 48 && c.codeUnitAt(0) <= 57;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _animation.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _animation.removeListener(markNeedsPaint);
    super.detach();
  }

  @override
  void dispose() {
    _clear();
    super.dispose();
  }

  double get _width => _text.characters.fold(0.0, (a, c) => a + _glyph(_digit(c) ? '0' : c).width);

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.constrain(Size(_width, _glyph('0').height));

  @override
  double computeMinIntrinsicWidth(double height) => _width;
  @override
  double computeMaxIntrinsicWidth(double height) => _width;
  @override
  double computeMinIntrinsicHeight(double width) => _glyph('0').height;
  @override
  double computeMaxIntrinsicHeight(double width) => _glyph('0').height;

  @override
  void performLayout() => size = computeDryLayout(constraints);

  @override
  double? computeDryBaseline(BoxConstraints constraints, TextBaseline baseline) =>
      _glyph('0').computeDistanceToActualBaseline(baseline);

  @override
  double? computeDistanceToActualBaseline(TextBaseline baseline) =>
      _glyph('0').computeDistanceToActualBaseline(baseline);

  @override
  void describeSemanticsConfiguration(SemanticsConfiguration config) {
    super.describeSemanticsConfiguration(config);
    config
      ..isSemanticBoundary = false
      ..label = _text
      ..textDirection = TextDirection.ltr;
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final canvas = context.canvas;
    final chars = _text.characters.toList(), old = _from.characters.toList();
    final h = _glyph('0').height, w0 = _glyph('0').width;
    final t = _animation.value;
    var x = offset.dx;
    // Digits line up from the right, so 9 → 10 rolls the last digit.
    for (var i = 0; i < chars.length; i++) {
      final c = chars[i];
      if (!_digit(c)) {
        _glyph(c).paint(canvas, Offset(x, offset.dy));
        x += _glyph(c).width;
        continue;
      }
      final fromRight = chars.length - 1 - i, j = old.length - 1 - fromRight;
      final to = int.parse(c), was = j >= 0 && _digit(old[j]) ? int.parse(old[j]) : 0;
      if (t >= 1 || was == to) {
        final g = _glyph(c);
        g.paint(canvas, Offset(x + (w0 - g.width) / 2, offset.dy));
      } else {
        // The last digits start first, a little apart.
        final delay = math.min(0.24, fromRight * 0.06);
        final u = Motion.glide.transform(((t - delay) / (1 - delay)).clamp(0.0, 1.0));
        final v = was + (to - was) * u, lo = v.floor(), f = v - lo;
        canvas.save();
        canvas.clipRect(Rect.fromLTWH(x - 1, offset.dy, w0 + 2, h));
        for (final (d, dy) in [(lo, -f * h), (lo + 1, (1 - f) * h)]) {
          if (d < 0 || d > 9) continue;
          final g = _glyph('$d');
          g.paint(canvas, Offset(x + (w0 - g.width) / 2, offset.dy + dy));
        }
        canvas.restore();
      }
      x += w0;
    }
  }
}

/// Words in a row with a line that slides under the chosen one. For the
/// views inside a tab, and for lists such as body areas that can scroll.
class TextTabs<T> extends StatefulWidget {
  const TextTabs({
    super.key,
    required this.values,
    required this.selected,
    required this.label,
    required this.onChanged,
    this.bleed = 0,
  });
  final List<T> values;
  final T selected;
  final String Function(T) label;
  final ValueChanged<T> onChanged;

  /// Lets a long row scroll to the screen edge.
  final double bleed;

  @override
  State<TextTabs<T>> createState() => _TextTabsState<T>();
}

class _TextTabsState<T> extends State<TextTabs<T>> {
  final _scroll = ScrollController();
  List<double> _widths = const [];

  @override
  void didUpdateWidget(TextTabs<T> old) {
    super.didUpdateWidget(old);
    if (old.selected != widget.selected) WidgetsBinding.instance.addPostFrameCallback((_) => _show(true));
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _show(false));
  }

  void _show(bool animate) {
    if (!mounted || !_scroll.hasClients || _scroll.position.maxScrollExtent <= 0) return;
    final i = widget.values.indexOf(widget.selected);
    if (i < 0) return;
    final x = _left(i) - _scroll.position.viewportDimension / 2 + _widths[i] / 2 + widget.bleed;
    final to = x.clamp(0.0, _scroll.position.maxScrollExtent);
    if (animate && !reduceMotion(context)) {
      _scroll.animateTo(to, duration: Motion.page, curve: Motion.glide);
    } else {
      _scroll.jumpTo(to);
    }
  }

  static const _gap = 24.0;
  double _left(int i) => _widths.take(i).fold(0.0, (a, w) => a + w + _gap);

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final p = context.pal;
    final on = t.titleMedium!, off = t.bodyLarge!.weight(FontWeight.w500).copyWith(color: p.inkSoft);
    final scaler = MediaQuery.textScalerOf(context);
    _widths = [
      for (final v in widget.values)
        (TextPainter(
          text: TextSpan(text: widget.label(v), style: on),
          textDirection: TextDirection.ltr,
          textScaler: scaler,
        )..layout()).width.ceilToDouble(),
    ];
    final i = widget.values.indexOf(widget.selected);
    final row = SizedBox(
      height: minTarget,
      child: Stack(
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final (k, v) in widget.values.indexed) ...[
                if (k > 0) const SizedBox(width: _gap),
                Semantics(
                  button: true,
                  selected: v == widget.selected,
                  label: widget.label(v),
                  excludeSemantics: true,
                  onTap: () => widget.onChanged(v),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      if (v != widget.selected) HapticFeedback.selectionClick();
                      widget.onChanged(v);
                    },
                    child: SizedBox(
                      width: _widths[k],
                      height: minTarget,
                      child: Center(
                        child: AnimatedDefaultTextStyle(
                          duration: motionOf(context, Motion.standard),
                          style: v == widget.selected ? on : off,
                          child: Text(widget.label(v), maxLines: 1, softWrap: false, overflow: TextOverflow.visible),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          if (i >= 0)
            AnimatedPositioned(
              duration: motionOf(context, Motion.page),
              curve: Motion.glide,
              left: _left(i),
              width: _widths[i],
              bottom: 5,
              height: 2.5,
              child: DecoratedBox(
                decoration: BoxDecoration(color: p.ink, borderRadius: BorderRadius.circular(2)),
              ),
            ),
        ],
      ),
    );
    return SingleChildScrollView(
      controller: _scroll,
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      child: row,
    );
  }
}

/// A thin bar that fills to [value], 0 to 1.
class FillBar extends StatelessWidget {
  const FillBar({super.key, required this.value, this.height = 6, this.color, this.mark});
  final double value;
  final double height;
  final Color? color;

  /// A small gap at this share, for a target inside the bar.
  final double? mark;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: value.isNaN ? 0 : value.clamp(0.0, 1.0)),
      duration: motionOf(context, Motion.settle),
      curve: Motion.glide,
      builder: (context, v, _) => CustomPaint(
        size: Size(double.infinity, height),
        painter: _FillPainter(v, color ?? p.ink, p.track, mark, p.bg),
      ),
    );
  }
}

class _FillPainter extends CustomPainter {
  _FillPainter(this.v, this.color, this.track, this.mark, this.gap);
  final double v;
  final Color color, track, gap;
  final double? mark;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Radius.circular(size.height / 2);
    final q = Paint()..color = track;
    canvas.drawRRect(RRect.fromRectAndRadius(Offset.zero & size, r), q);
    if (v > 0) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(0, 0, math.max(size.height, size.width * v), size.height), r),
        q..color = color,
      );
    }
    if (mark case final m? when m > 0 && m < 1) {
      canvas.drawRect(Rect.fromLTWH(size.width * m - 1, 0, 2, size.height), q..color = gap);
    }
  }

  @override
  bool shouldRepaint(_FillPainter o) => o.v != v || o.color != color || o.track != track || o.mark != mark;
}

/// Fades and lifts its child in once, when it first appears. [order] sets
/// the wait, so a page builds from top to bottom.
class Appear extends StatefulWidget {
  const Appear({super.key, required this.child, this.order = 0, this.dy = 14});
  final Widget child;
  final int order;
  final double dy;

  @override
  State<Appear> createState() => _AppearState();
}

class _AppearState extends State<Appear> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: _total);
  Duration get _total => Duration(milliseconds: 420 + 60 * widget.order);
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    reduceMotion(context) ? _c.value = 1 : _c.forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = CurvedAnimation(
      parent: _c,
      curve: Interval(60 * widget.order / _total.inMilliseconds, 1, curve: Motion.glide),
    );
    return AnimatedBuilder(
      animation: a,
      child: widget.child,
      builder: (_, child) => Opacity(
        opacity: a.value,
        child: Transform.translate(offset: Offset(0, widget.dy * (1 - a.value)), child: child),
      ),
    );
  }
}

/// Swaps its child with a short cross-fade and a small move, for a view
/// that changes in place. [dir] is the way the new one comes from.
class SwapView extends StatelessWidget {
  const SwapView({super.key, required this.child, this.dir = 1});

  /// Needs its own key, so a change can be seen.
  final Widget child;
  final int dir;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: motionOf(context, Motion.page),
    reverseDuration: motionOf(context, Motion.quick),
    switchInCurve: Motion.glide,
    switchOutCurve: Curves.easeOut,
    layoutBuilder: (current, previous) => Stack(
      alignment: Alignment.topLeft,
      children: [
        for (final w in previous) Positioned(left: 0, right: 0, top: 0, child: IgnorePointer(child: w)),
        ?current,
      ],
    ),
    transitionBuilder: (w, a) {
      final incoming = w.key == child.key;
      return FadeTransition(
        opacity: a,
        child: AnimatedBuilder(
          animation: a,
          child: w,
          builder: (_, c) =>
              Transform.translate(offset: Offset((1 - a.value) * (incoming ? 26.0 : -18.0) * dir, 0), child: c),
        ),
      );
    },
    child: child,
  );
}

/// Chalk tally marks: groups of five, a little uneven, as drawn by hand.
class Tally extends StatelessWidget {
  const Tally(this.count, {super.key, this.height = 22, this.color, this.semanticLabel});
  final int count;
  final double height;
  final Color? color;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) => Semantics(
    label: semanticLabel ?? '$count',
    excludeSemantics: true,
    child: LayoutBuilder(
      builder: (context, box) {
        final k = height / 30;
        final perRow = box.maxWidth.isFinite
            ? math.max(1, (box.maxWidth / (_TallyPainter.group * k)).floor())
            : 1 << 20;
        final groups = (count / 5).ceil(), rows = (groups / perRow).ceil();
        return TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: motionOf(context, Duration(milliseconds: math.min(1400, 200 + count * 26))),
          builder: (context, t, _) => CustomPaint(
            size: Size(
              math.min(groups, perRow) * _TallyPainter.group * k,
              rows * height + math.max(0, rows - 1) * 8,
            ),
            painter: _TallyPainter(count, t, color ?? context.pal.ink, k, perRow),
          ),
        );
      },
    ),
  );
}

class _TallyPainter extends CustomPainter {
  _TallyPainter(this.count, this.t, this.color, this.k, this.perRow);
  static const group = 40.0;
  final int count, perRow;
  final double t, k;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    var seed = 31;
    double q() => (seed = (seed * 16807) % 2147483647) / 2147483647;
    final ink = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6 * k
      ..strokeCap = StrokeCap.round;
    final shown = t * count;
    for (var i = 0; i < count; i++) {
      final g = i ~/ 5, n = i % 5;
      final x0 = (g % perRow) * group * k + 4 * k, y0 = (g ~/ perRow) * (30 * k + 8);
      final a = n < 4
          ? Offset(x0 + (n * 7.5 + q() * 1.6) * k, y0 + (3 + q() * 2) * k)
          : Offset(x0 - 3 * k, y0 + (21 + q() * 2) * k);
      final b = n < 4
          ? Offset(x0 + (n * 7.5 + q() * 2 - 1) * k, y0 + (25 + q() * 2) * k)
          : Offset(x0 + 27 * k, y0 + (5 + q() * 2) * k);
      final part = (shown - i).clamp(0.0, 1.0);
      if (part > 0) canvas.drawLine(a, Offset.lerp(a, b, part)!, ink);
    }
  }

  @override
  bool shouldRepaint(_TallyPainter o) => o.count != count || o.t != t || o.color != color || o.k != k;
}
