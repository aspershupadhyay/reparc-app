import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import 'icons.dart';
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
    this.top = 0,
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
    // 52 px in all on a screen without a status bar.
    final inset = math.max(8.0, media.padding.top);
    final head = inset + 44;
    // A tab ends 42 px above the tab bar, a page 48 px above the edge.
    final end = widget.bottom != null
        ? 28.0
        : (widget.back ? math.max(48.0, media.padding.bottom + 28) : media.padding.bottom + 42);
    return Scaffold(
      backgroundColor: p.bg,
      // Above the tab bar, which lies over the page and would take the tap.
      bottomNavigationBar: widget.bottom == null
          ? null
          : DecoratedBox(
              decoration: BoxDecoration(
                color: p.bg,
                border: Border(top: BorderSide(color: p.line)),
              ),
              child: Padding(
                padding: EdgeInsets.fromLTRB(side, 8, side, math.max(24, media.padding.bottom + 10)),
                child: widget.bottom,
              ),
            ),
      body: Stack(
        children: [
          NotificationListener<ScrollNotification>(
            onNotification: _onScroll,
            child: CustomScrollView(
              controller: widget.controller,
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              slivers: [
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(side, head + widget.top, side, end),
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
            height: head,
            child: ValueListenableBuilder(
              valueListenable: _scrolled,
              builder: (context, on, child) => Frost(on: on, edge: Alignment.bottomCenter, child: child!),
              child: Stack(
                children: [
                  if (widget.back)
                    Positioned(
                      left: 6,
                      top: inset - 4,
                      child: HeadButton(
                        glyph: AppGlyph.back,
                        label: 'Back',
                        onTap: widget.onBack ?? () => Navigator.maybePop(context),
                      ),
                    ),
                  Positioned(
                    left: 60,
                    right: 60,
                    top: inset,
                    bottom: 0,
                    child: ExcludeSemantics(
                      child: ValueListenableBuilder(
                        valueListenable: _scrolled,
                        builder: (context, on, child) => AnimatedSlide(
                          duration: motionOf(context, Motion.chart),
                          curve: Motion.glide,
                          offset: Offset(0, on ? 0 : 5 / 44),
                          child: AnimatedOpacity(
                            duration: motionOf(context, Motion.chart),
                            curve: Motion.glide,
                            opacity: on ? 1 : 0,
                            child: child,
                          ),
                        ),
                        child: Center(
                          child: Text(
                            widget.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textScaler: media.textScaler.clamp(maxScaleFactor: 1.4),
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (widget.actions.isNotEmpty)
                    Positioned(
                      right: 6,
                      top: inset - 4,
                      child: Row(mainAxisSize: MainAxisSize.min, children: widget.actions),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A round button in the bar over a page, 48 px to touch.
class HeadButton extends StatelessWidget {
  const HeadButton({super.key, this.glyph, this.icon, required this.label, required this.onTap})
    : assert((glyph == null) != (icon == null), 'Give a glyph or an icon');
  final AppGlyph? glyph;
  final IconData? icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: label,
    onPressed: onTap,
    padding: const EdgeInsets.only(top: 4),
    icon: glyph == null ? Icon(icon, size: 24) : AppIcon(glyph!, size: 24),
  );
}

/// Blurs what scrolls under a bar, and draws its hairline. It costs nothing
/// while it is off.
class Frost extends StatelessWidget {
  const Frost({
    super.key,
    this.on = true,
    this.opacity = 0.84,
    this.blur = 18,
    required this.edge,
    required this.child,
  });
  final bool on;
  final double opacity, blur;

  /// The side with the hairline.
  final Alignment edge;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Stack(
      fit: StackFit.passthrough,
      children: [
        Positioned.fill(
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: on ? 1 : 0),
            duration: motionOf(context, Motion.standard),
            builder: (context, v, _) {
              if (v == 0) return const SizedBox.shrink();
              final line = BorderSide(color: p.line.withValues(alpha: v));
              return ClipRect(
                child: BackdropFilter(
                  filter: ui.ImageFilter.blur(sigmaX: blur * v, sigmaY: blur * v),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: p.bg.withValues(alpha: opacity * v),
                      border: edge.y > 0 ? Border(bottom: line) : Border(top: line),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        child,
      ],
    );
  }
}

/// The page's large title, with one short line under it when it helps.
class PageTitle extends StatelessWidget {
  const PageTitle(this.title, {super.key, this.sub, this.bottom = 0});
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
          Semantics(
            header: true,
            child: Balanced(child: Text(title, style: t.displaySmall)),
          ),
          if (sub != null) ...[
            const SizedBox(height: 6),
            Text(sub!, style: t.bodyLarge?.copyWith(color: context.pal.inkSoft)),
          ],
        ],
      ),
    );
  }
}

/// Breaks a title of a few lines into lines of about the same length, so no
/// word is left alone on the last one.
class Balanced extends SingleChildRenderObjectWidget {
  const Balanced({super.key, this.least = 0.5, required Widget super.child});

  /// The narrowest it may get, as a share of the full width. A paragraph
  /// needs only a little.
  final double least;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderBalanced(least);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) =>
      (renderObject as _RenderBalanced).least = least;
}

class _RenderBalanced extends RenderProxyBox {
  _RenderBalanced(this._least);
  double _least;
  set least(double v) {
    if (v == _least) return;
    _least = v;
    markNeedsLayout();
  }

  /// The narrowest width that needs no more height than the full one.
  BoxConstraints _fit(BoxConstraints c) {
    final child = this.child;
    if (child == null || !c.hasBoundedWidth) return c;
    // One line stays one line.
    if (child.getMaxIntrinsicWidth(double.infinity) <= c.maxWidth) return c;
    final full = child.getDryLayout(c.loosen());
    bool fits(double w) => child.getDryLayout(BoxConstraints(maxWidth: w)).height <= full.height;
    // Never narrower than the longest word, so no word breaks.
    var lo = math.max(c.maxWidth * _least, child.getMinIntrinsicWidth(double.infinity).ceilToDouble());
    var hi = full.width;
    if (lo >= hi) return c;
    if (fits(lo)) return BoxConstraints(maxWidth: lo);
    while (hi - lo > 2) {
      final mid = (lo + hi) / 2;
      fits(mid) ? hi = mid : lo = mid;
    }
    return BoxConstraints(maxWidth: hi);
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) =>
      constraints.constrain(child?.getDryLayout(_fit(constraints)) ?? Size.zero);

  @override
  void performLayout() {
    child?.layout(_fit(constraints), parentUsesSize: true);
    size = constraints.constrain(child?.size ?? Size.zero);
  }
}

/// A section on a page: space above, a heading, and an optional line of
/// explanation.
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key, this.sub, this.action, this.top = Space.section, this.bottom = 0});
  final String title;
  final String? sub;
  final Widget? action;
  final double top;

  /// Space below, on top of the 6 px every heading has.
  final double bottom;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(header: true, child: Text(title, style: t.titleLarge)),
        if (sub != null) ...[
          const SizedBox(height: 6),
          // No single word on the last line.
          Balanced(least: 0.85, child: Text(sub!, style: t.bodySmall)),
        ],
      ],
    );
    final space = EdgeInsets.only(top: top, bottom: (sub == null ? 6 : 0) + bottom);
    if (action == null) return Padding(padding: space, child: words);
    // The action is 48 px and does not push the title down. The space above
    // is inside the stack, so a finger there still reaches the action.
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Padding(padding: space.copyWith(right: 52), child: words),
        Positioned(right: -12, top: top - 11, child: action!),
      ],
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
    this.scale = 0.965,
    this.dim = 1,
    this.selected,
    this.toggled,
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

  /// On or off, for a part that switches.
  final bool? toggled;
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
      toggled: widget.toggled,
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
    this.when,
    this.whenWidth = 52,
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

  /// A day or a date in its own narrow column at the start.
  final String? when;
  final double whenWidth;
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
    final stackedLead = MediaQuery.textScalerOf(context).scale(10) > 14;
    final titleStyle = strong ? t.titleMedium : t.bodyLarge;
    final valueText = value == null
        ? null
        : Text(
            value!,
            style: t.bodyMedium?.tabular.copyWith(color: p.inkSoft),
            textAlign: stacked ? TextAlign.start : TextAlign.end,
          );
    final row = DecoratedBox(
      decoration: BoxDecoration(
        border: last ? null : Border(bottom: BorderSide(color: p.line, width: 1)),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: minHeight),
        child: Padding(
          padding: EdgeInsets.only(top: 9, bottom: last ? 9 : 10),
          child: Row(
            children: [
              if (lead != null) ...[lead!, const SizedBox(width: 14)],
              if (when != null) ...[
                SizedBox(
                  width: stackedLead ? whenWidth * 1.4 : whenWidth,
                  child: Text(
                    when!,
                    style: strong ? t.titleSmall : t.bodyMedium?.tabular.copyWith(color: p.inkSoft),
                  ),
                ),
                const SizedBox(width: 14),
              ],
              Expanded(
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
                const SizedBox(width: 14),
                // As wide as it needs, up to half of the line.
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: math.min(MediaQuery.sizeOf(context).width, maxColumn) * 0.46),
                  child: valueText,
                ),
              ],
              if (trail != null) ...[const SizedBox(width: 14), trail!],
              if (chevron) ...[
                const SizedBox(width: 14),
                AppIcon(AppGlyph.next, size: 18, color: p.inkSoft),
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
      label: semanticLabel ?? [?when, title, ?sub, ?value].join('. '),
      scale: 1,
      dim: 0.55,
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
  Widget build(BuildContext context) => Semantics(
    container: true,
    toggled: value,
    enabled: onChanged != null,
    label: [title, ?sub].join('. '),
    onTap: onChanged == null ? null : () => onChanged!(!value),
    excludeSemantics: true,
    child: Opacity(
      opacity: onChanged == null ? 0.4 : 1,
      child: Pressable(
        scale: 1,
        dim: 0.55,
        onTap: onChanged == null
            ? null
            : () {
                HapticFeedback.selectionClick();
                onChanged!(!value);
              },
        child: LineRow(
          title: title,
          sub: sub,
          last: last,
          trail: ChalkSwitch(value: value),
        ),
      ),
    ),
  );
}

/// The picture of a switch, 52 × 32. Its row is what you tap.
class ChalkSwitch extends StatelessWidget {
  const ChalkSwitch({super.key, required this.value});
  final bool value;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final d = motionOf(context, Motion.expanded);
    return AnimatedContainer(
      duration: d,
      width: 52,
      height: 32,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: value ? p.ink : p.track, borderRadius: BorderRadius.circular(16)),
      child: AnimatedAlign(
        duration: d,
        curve: Motion.glide,
        alignment: value ? Alignment.centerRight : Alignment.centerLeft,
        child: AnimatedContainer(
          duration: d,
          width: 26,
          height: 26,
          decoration: BoxDecoration(
            color: value ? p.inverse : Colors.white,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(color: Colors.black.withValues(alpha: 0.27), blurRadius: 3, offset: const Offset(0, 1)),
            ],
          ),
        ),
      ),
    );
  }
}

/// A small quiet button for a second choice.
class QuietButton extends StatelessWidget {
  const QuietButton({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
    this.glyph,
    this.expand = false,
    this.on,
    this.height = minTarget,
    this.spoken,
  });
  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final AppGlyph? glyph;
  final bool expand;
  final double height;

  /// What a screen reader says, when [label] is too short for it.
  final String? spoken;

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
      constraints: BoxConstraints(minHeight: height, minWidth: minTarget),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: Space.s),
      decoration: BoxDecoration(color: sel ? p.ink : p.surfaceAlt, borderRadius: BorderRadius.circular(height / 2)),
      child: Row(
        mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (icon != null) ...[Icon(icon, size: 18, color: fg), const SizedBox(width: Space.s)],
          if (glyph != null) ...[AppIcon(glyph!, size: 18, color: fg), const SizedBox(width: Space.s)],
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
      child: Pressable(onTap: onTap, label: spoken ?? label, selected: on, scale: 0.965, child: body),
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
    this.inset = 0,
  });
  final String value;
  final String? unit;
  final String? caption;

  /// Width kept free at the end of the number's line.
  final double inset;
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
          Padding(
            padding: EdgeInsets.only(right: inset),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Roll(value, style: style),
                  if (unit != null)
                    Text(
                      ' $unit',
                      style: large
                          ? t.headlineLarge?.copyWith(color: color ?? p.ink)
                          : t.titleMedium
                                ?.weight(FontWeight.w500)
                                .copyWith(color: color ?? p.inkSoft, letterSpacing: -0.16),
                    ),
                ],
              ),
            ),
          ),
          // The line keeps its height while a finger reads a chart.
          if (caption != null) Text(caption!, style: t.bodySmall),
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
    this.bottom = 20,
  });

  /// Space below. The words stand 2 px lower than the box, so the gap to
  /// the content is 2 px more.
  final double bottom;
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
    // A page that opens straight on top of this one leaves it without a size.
    if (!mounted || !_scroll.hasClients || !_scroll.position.hasContentDimensions) return;
    if (_scroll.position.maxScrollExtent <= 0) return;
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
    final on = t.titleMedium!, off = on.weight(FontWeight.w500).copyWith(color: p.inkSoft);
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
              bottom: 6,
              height: 2.5,
              child: DecoratedBox(
                decoration: BoxDecoration(color: p.ink, borderRadius: BorderRadius.circular(2)),
              ),
            ),
        ],
      ),
    );
    return Padding(
      padding: EdgeInsets.only(bottom: widget.bottom),
      child: SingleChildScrollView(
        controller: _scroll,
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        child: row,
      ),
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
      duration: motionOf(context, Motion.fill),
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

/// Swaps its child for a view that changes in place: the new one fades in
/// and rises 14 px in 340 ms, and the old one leaves at once.
class SwapView extends StatefulWidget {
  const SwapView({super.key, required this.child});

  /// Needs its own key, so a change can be seen.
  final Widget child;

  @override
  State<SwapView> createState() => _SwapViewState();
}

class _SwapViewState extends State<SwapView> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: Motion.page, value: 1);
  late final _a = CurvedAnimation(parent: _c, curve: Motion.glide);

  @override
  void didUpdateWidget(SwapView old) {
    super.didUpdateWidget(old);
    if (old.child.key != widget.child.key && !reduceMotion(context)) _c.forward(from: 0);
  }

  @override
  void dispose() {
    _a.dispose();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: _a,
    child: AnimatedBuilder(
      animation: _a,
      child: widget.child,
      builder: (_, child) => Transform.translate(offset: Offset(0, 14 * (1 - _a.value)), child: child),
    ),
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
  static const group = 37.0;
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
          : Offset(x0 - 4 * k, y0 + (21 + q() * 2) * k);
      final b = n < 4
          ? Offset(x0 + (n * 7.5 + q() * 2 - 1) * k, y0 + (25 + q() * 2) * k)
          : Offset(x0 + 28 * k, y0 + (5 + q() * 2) * k);
      final part = (shown - i).clamp(0.0, 1.0);
      if (part > 0) canvas.drawLine(a, Offset.lerp(a, b, part)!, ink);
    }
  }

  @override
  bool shouldRepaint(_TallyPainter o) => o.count != count || o.t != t || o.color != color || o.k != k;
}

/// The search field: a grey well with an icon, and an ink line around it
/// while it has the focus.
class FindField extends StatefulWidget {
  const FindField({
    super.key,
    required this.controller,
    required this.hint,
    required this.onChanged,
    this.focusNode,
    this.autofocus = false,
    this.trailing,
    this.onSubmitted,
  });
  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onChanged;
  final ValueChanged<String>? onSubmitted;
  final FocusNode? focusNode;
  final bool autofocus;

  /// A button at the end, shown while the field is empty.
  final Widget? trailing;

  @override
  State<FindField> createState() => _FindFieldState();
}

class _FindFieldState extends State<FindField> {
  late final _own = widget.focusNode == null ? FocusNode() : null;
  FocusNode get _focus => widget.focusNode ?? _own!;

  @override
  void dispose() {
    _own?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal, t = Theme.of(context).textTheme;
    return ListenableBuilder(
      listenable: Listenable.merge([_focus, widget.controller]),
      builder: (context, _) => Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.only(left: 14),
        decoration: BoxDecoration(color: p.surfaceAlt, borderRadius: Radii.medium),
        foregroundDecoration: _focus.hasFocus
            ? BoxDecoration(
                borderRadius: Radii.medium,
                border: Border.all(color: p.ink, width: 2),
              )
            : null,
        child: Row(
          children: [
            AppIcon(AppGlyph.search, size: 20, color: p.inkSoft),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: widget.controller,
                focusNode: _focus,
                autofocus: widget.autofocus,
                style: t.bodyLarge,
                textInputAction: TextInputAction.search,
                autocorrect: false,
                onChanged: widget.onChanged,
                onSubmitted: widget.onSubmitted,
                decoration: InputDecoration(
                  // The whole height takes the tap.
                  constraints: const BoxConstraints(minHeight: 48),
                  hintText: widget.hint,
                  hintStyle: t.bodyLarge?.copyWith(color: p.inkSoft),
                  filled: false,
                  isCollapsed: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                ),
              ),
            ),
            if (widget.controller.text.isNotEmpty)
              IconButton(
                tooltip: 'Clear',
                onPressed: () {
                  widget.controller.clear();
                  widget.onChanged('');
                },
                icon: AppIcon(AppGlyph.close, size: 18, color: p.inkSoft),
              )
            else
              widget.trailing ?? const SizedBox(width: 14),
          ],
        ),
      ),
    );
  }
}

/// A small button that floats on a picture, such as "Turn" on the body.
class PillButton extends StatelessWidget {
  const PillButton({super.key, required this.label, required this.onTap, this.glyph});
  final String label;
  final VoidCallback onTap;
  final AppGlyph? glyph;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Pressable(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 44),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(color: p.surfaceAlt, borderRadius: BorderRadius.circular(22)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (glyph != null) ...[AppIcon(glyph!, size: 18), const SizedBox(width: 6)],
            Text(label, style: Theme.of(context).textTheme.titleSmall!.sized(14)),
          ],
        ),
      ),
    );
  }
}

/// [SwapView] for a view made of slivers. Give it a key that changes with
/// the view. [still] shows the first one without a move.
class SwapSliver extends StatefulWidget {
  const SwapSliver({super.key, required this.sliver, this.still = false});
  final Widget sliver;
  final bool still;

  @override
  State<SwapSliver> createState() => _SwapSliverState();
}

class _SwapSliverState extends State<SwapSliver> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: Motion.page);
  late final _a = CurvedAnimation(parent: _c, curve: Motion.glide);
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    widget.still || reduceMotion(context) ? _c.value = 1 : _c.forward();
  }

  @override
  void dispose() {
    _a.dispose();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SliverFadeTransition(
    opacity: _a,
    sliver: _SliverRise(rise: _a, sliver: widget.sliver),
  );
}

class _SliverRise extends SingleChildRenderObjectWidget {
  const _SliverRise({required this.rise, required Widget sliver}) : super(child: sliver);
  final Animation<double> rise;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderSliverRise(rise);

  @override
  void updateRenderObject(BuildContext context, _RenderSliverRise renderObject) => renderObject.rise = rise;
}

class _RenderSliverRise extends RenderProxySliver {
  _RenderSliverRise(this._rise);
  Animation<double> _rise;
  set rise(Animation<double> v) {
    if (v == _rise) return;
    if (attached) {
      _rise.removeListener(markNeedsPaint);
      v.addListener(markNeedsPaint);
    }
    _rise = v;
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _rise.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _rise.removeListener(markNeedsPaint);
    super.detach();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (child != null && geometry!.visible) context.paintChild(child!, offset + Offset(0, 14 * (1 - _rise.value)));
  }
}

/// A large answer to choose: a 21 px title, one short line, and a round tick
/// that draws itself. One of several, or any of several with [multi].
class PickRow extends StatelessWidget {
  const PickRow({
    super.key,
    required this.title,
    this.sub,
    required this.on,
    required this.onTap,
    this.multi = false,
    this.last = false,
  });
  final String title;
  final String? sub;
  final bool on, multi, last;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.pal, t = Theme.of(context).textTheme;
    final fast = motionOf(context, const Duration(milliseconds: 200));
    return Semantics(
      inMutuallyExclusiveGroup: !multi,
      checked: on,
      button: true,
      label: sub == null ? title : '$title. $sub',
      excludeSemantics: true,
      onTap: onTap,
      child: Pressable(
        onTap: onTap,
        dim: 0.55,
        scale: 1,
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: last ? null : Border(bottom: BorderSide(color: p.line)),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 73),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: t.headlineMedium),
                        if (sub != null) ...[const SizedBox(height: 2), Text(sub!, style: t.bodySmall)],
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),
                  AnimatedContainer(
                    duration: fast,
                    width: 30,
                    height: 30,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: on ? p.ink : p.ink.withValues(alpha: 0),
                      border: Border.all(color: on ? p.ink : p.track, width: 2),
                    ),
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(end: on ? 1 : 0),
                      duration: motionOf(context, const Duration(milliseconds: 280)),
                      curve: Motion.glide,
                      builder: (_, v, _) => v == 0
                          ? const SizedBox.shrink()
                          : AppIcon(AppGlyph.check, size: 18, stroke: 3, part: v, color: p.inverse),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Numbered steps, with a hairline between them.
class StepList extends StatelessWidget {
  const StepList(this.steps, {super.key});
  final List<String> steps;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme, p = context.pal;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, s) in steps.indexed)
          DecoratedBox(
            decoration: BoxDecoration(
              border: i == steps.length - 1 ? null : Border(bottom: BorderSide(color: p.line)),
            ),
            child: Padding(
              padding: EdgeInsets.only(top: 12, bottom: i == steps.length - 1 ? 12 : 13),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 34,
                    child: Text('${i + 1}', style: t.titleMedium?.tabular.copyWith(color: p.inkSoft, height: 1.45)),
                  ),
                  Expanded(child: Text(s, style: t.bodyLarge)),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// A list that fades out at its edges, where it slides under what is above
/// and below it.
class EdgeFade extends StatelessWidget {
  const EdgeFade({super.key, this.top = 10, this.bottom = 18, required this.child});
  final double top, bottom;
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(foregroundPainter: _FadePainter(context.pal.bg, top, bottom), child: child);
}

class _FadePainter extends CustomPainter {
  _FadePainter(this.bg, this.top, this.bottom);
  final Color bg;
  final double top, bottom;

  @override
  void paint(Canvas canvas, Size size) {
    void strip(double from, double to) {
      if (from == to) return;
      final box = Rect.fromLTRB(0, math.min(from, to), size.width, math.max(from, to));
      canvas.drawRect(
        box,
        Paint()..shader = ui.Gradient.linear(Offset(0, from), Offset(0, to), [bg, bg.withValues(alpha: 0)]),
      );
    }

    strip(0, top);
    strip(size.height, size.height - bottom);
  }

  @override
  bool shouldRepaint(_FadePainter o) => o.bg != bg || o.top != top || o.bottom != bottom;
}
