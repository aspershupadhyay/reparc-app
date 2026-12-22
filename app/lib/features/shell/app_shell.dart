import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/chalk.dart';
import '../../core/icons.dart';
import '../../core/motion.dart';
import '../../core/palette.dart';
import '../../core/theme.dart';
import '../../core/tokens.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../workout/guide_controller.dart';
import '../../activity/recorder.dart';
import '../../health/health_sync.dart';
import '../../core/distribution.dart';
import '../../updates/update_controller.dart';
import '../workout/session_clock.dart';
import '../exercises/body3d/body_model.dart';
import '../exercises/library/library.dart';

class _Tab {
  const _Tab(this.label, this.icon);
  final String label;
  final AppGlyph icon;
}

const _tabs = [
  _Tab('Home', AppGlyph.home),
  _Tab('Workout', AppGlyph.workout),
  _Tab('Meal', AppGlyph.meal),
  _Tab('Analytics', AppGlyph.analytics),
  _Tab('Me', AppGlyph.me),
];

/// Loads the exercise list, the food list, and the body map's mesh once
/// the first frame is on screen, so Exercises, Add food, and the body map
/// open at once instead of with a spinner. A failure here is ignored: each
/// screen shows its own error if it still cannot load.
final warmUpProvider = FutureProvider<void>((ref) async {
  await SchedulerBinding.instance.endOfFrame;
  try {
    await Future.wait([ref.watch(libraryProvider.future), ref.watch(foodLibraryProvider.future), BodyMesh.load()]);
  } catch (_) {}
});

/// Five persistent tabs. Each tab keeps its own navigation and scroll state.
class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.shell});
  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final live = ref.watch(liveSessionProvider).value;
    ref.watch(warmUpProvider);
    // Health write-back runs only while a write feature is on (D-020).
    if (ref.watch(currentSettingsProvider).health.any((h) => h.startsWith('write'))) ref.watch(healthSyncProvider);
    // The once-a-day update check (D-029). It only reads release data.
    // Google Play delivers its own updates (handbook 17.10).
    if (!playBuild) ref.watch(autoUpdateCheckProvider);
    // The guided workout ticks while a workout is live (handbook 4.13).
    if (live != null) ref.read(guideProvider.notifier).attach();
    // A run, walk, or ride that was recording when the app closed goes on
    // (handbook 4.14).
    final activity = ref.watch(liveActivityProvider).value;
    if (activity != null) {
      // After the frame: starting GPS changes the recorder's state, which
      // must not happen while the tree builds.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) unawaited(ref.read(recorderProvider.notifier).attach(activity));
      });
    }
    return Scaffold(
      // The page scrolls under the bar.
      extendBody: true,
      body: shell,
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (live != null && shell.currentIndex > 1)
            _LiveBar(sessionId: live.id, paused: live.status == SessionStatus.paused),
          _TabBar(
            index: shell.currentIndex,
            onSelect: (i) {
              // A message belongs to the screen it came from.
              if (i != shell.currentIndex) ScaffoldMessenger.of(context).hideCurrentSnackBar();
              shell.goBranch(i, initialLocation: i == shell.currentIndex);
            },
          ),
        ],
      ),
    );
  }
}

/// Persistent control that returns the user to the active workout.
class _LiveBar extends StatelessWidget {
  const _LiveBar({required this.sessionId, required this.paused});
  final String sessionId;
  final bool paused;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final p = context.pal;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.m, 0, Space.m, 14),
      child: Pressable(
        onTap: () => context.push('/live/$sessionId'),
        label: paused ? 'Workout paused. Continue workout' : 'Workout in progress. Continue workout',
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.symmetric(horizontal: 18),
          decoration: BoxDecoration(
            color: p.ink,
            borderRadius: Radii.large,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.47),
                blurRadius: 28,
                spreadRadius: -12,
                offset: const Offset(0, 12),
              ),
            ],
          ),
          child: Row(
            children: [
              _Pulse(color: p.inverse, on: !paused),
              const SizedBox(width: Space.m),
              Expanded(
                child: Text(
                  paused ? 'Paused' : 'Workout running',
                  style: t.titleMedium?.copyWith(color: p.inverse),
                ),
              ),
              SessionClock(
                sessionId: sessionId,
                style: t.titleMedium!.tabular.copyWith(color: p.inverse),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A dot that breathes while the workout runs.
class _Pulse extends StatefulWidget {
  const _Pulse({required this.color, required this.on});
  final Color color;
  final bool on;

  @override
  State<_Pulse> createState() => _PulseState();
}

class _PulseState extends State<_Pulse> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 800));

  void _sync() {
    if (widget.on && !reduceMotion(context)) {
      if (!_c.isAnimating) _c.repeat(reverse: true);
    } else {
      _c.value = 0;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(_Pulse old) {
    super.didUpdateWidget(old);
    _sync();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: Tween(begin: 1.0, end: 0.25).animate(CurvedAnimation(parent: _c, curve: Curves.easeInOut)),
    child: Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(color: widget.color, shape: BoxShape.circle),
    ),
  );
}

/// Five tabs. The line on top slides to the one that is open, and labels
/// always show.
class _TabBar extends StatelessWidget {
  const _TabBar({required this.index, required this.onSelect});
  final int index;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final p = context.pal;
    final below = math.max(18.0, MediaQuery.viewPaddingOf(context).bottom);
    return Frost(
      opacity: 0.86,
      blur: 20,
      edge: Alignment.topCenter,
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.3,
        child: Stack(
          children: [
            Positioned(
              left: 6,
              right: 6,
              top: 0,
              height: 2.5,
              child: AnimatedAlign(
                duration: motionOf(context, const Duration(milliseconds: 420)),
                curve: Motion.glide,
                alignment: Alignment(-1 + 2 * index / (_tabs.length - 1), 0),
                child: FractionallySizedBox(
                  widthFactor: 1 / _tabs.length,
                  child: Center(
                    child: Container(
                      width: 28,
                      decoration: BoxDecoration(
                        color: p.ink,
                        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(3)),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(6, 8, 6, below),
              child: Row(
                children: [
                  for (final (i, tab) in _tabs.indexed)
                    Expanded(
                      child: _TabButton(
                        tab: tab,
                        on: i == index,
                        label: '${tab.label}, tab ${i + 1} of ${_tabs.length}',
                        style: t.labelSmall!,
                        onTap: () {
                          if (i != index) HapticFeedback.selectionClick();
                          onSelect(i);
                        },
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TabButton extends StatefulWidget {
  const _TabButton({
    required this.tab,
    required this.on,
    required this.label,
    required this.style,
    required this.onTap,
  });
  final _Tab tab;
  final bool on;
  final String label;
  final TextStyle style;
  final VoidCallback onTap;

  @override
  State<_TabButton> createState() => _TabButtonState();
}

class _TabButtonState extends State<_TabButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final duration = motionOf(context, Motion.standard);
    return Semantics(
      selected: widget.on,
      button: true,
      label: widget.label,
      excludeSemantics: true,
      onTap: widget.onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _down = true),
        onTapUp: (_) => setState(() => _down = false),
        onTapCancel: () => setState(() => _down = false),
        onTap: widget.onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedScale(
                scale: _down ? 0.86 : 1,
                duration: duration,
                curve: Motion.glide,
                child: TweenAnimationBuilder<Color?>(
                  duration: duration,
                  tween: ColorTween(end: widget.on ? p.ink : p.inkSoft),
                  builder: (_, c, _) => AppIcon(widget.tab.icon, size: 24, color: c),
                ),
              ),
              const SizedBox(height: 3),
              AnimatedDefaultTextStyle(
                duration: duration,
                style: widget.on
                    ? widget.style.weight(FontWeight.w600).copyWith(color: p.ink)
                    : widget.style.copyWith(color: p.inkSoft),
                child: Text(widget.tab.label, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The five tabs' pages. A change of tab cross-fades and moves a little the
/// way the tab bar moves. Tabs that are not open keep their state, but do
/// not paint, run animations, or take part in focus.
class TabStage extends StatefulWidget {
  const TabStage({super.key, required this.index, required this.children});
  final int index;
  final List<Widget> children;

  @override
  State<TabStage> createState() => _TabStageState();
}

class _TabStageState extends State<TabStage> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: Motion.page, value: 1)
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed && _old != null) setState(() => _old = null);
    });
  int? _old;
  int _dir = 1;

  @override
  void didUpdateWidget(TabStage old) {
    super.didUpdateWidget(old);
    if (old.index == widget.index) return;
    _dir = (widget.index - old.index).sign;
    if (reduceMotion(context)) {
      _old = null;
      _c.value = 1;
    } else {
      _old = old.index;
      _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: context.pal.bg,
    child: Stack(
      fit: StackFit.expand,
      children: [
        for (final (i, child) in widget.children.indexed)
          _Side(
            // The page that leaves is under the one that arrives.
            key: ValueKey(i),
            animation: _c,
            role: i == widget.index
                ? _Role.current
                : i == _old
                ? _Role.leaving
                : _Role.hidden,
            dir: _dir,
            child: child,
          ),
      ],
    ),
  );
}

enum _Role { current, leaving, hidden }

class _Side extends StatelessWidget {
  const _Side({super.key, required this.animation, required this.role, required this.dir, required this.child});
  final Animation<double> animation;
  final _Role role;
  final int dir;
  final Widget child;

  @override
  Widget build(BuildContext context) => Offstage(
    offstage: role == _Role.hidden,
    child: TickerMode(
      enabled: role == _Role.current,
      child: ExcludeFocus(
        excluding: role != _Role.current,
        child: IgnorePointer(
          ignoring: role != _Role.current,
          child: AnimatedBuilder(
            animation: animation,
            child: RepaintBoundary(child: child),
            builder: (_, child) {
              final t = animation.value;
              final (double opacity, double dx) = switch (role) {
                _Role.current => (Curves.easeOut.transform(t), 34.0 * dir * (1 - Motion.glide.transform(t))),
                _Role.leaving => ((1 - t * 2.1).clamp(0.0, 1.0), -24.0 * dir * Curves.easeOut.transform(t)),
                _Role.hidden => (1, 0),
              };
              return Opacity(
                opacity: opacity,
                child: Transform.translate(offset: Offset(dx, 0), child: child),
              );
            },
          ),
        ),
      ),
    ),
  );
}
