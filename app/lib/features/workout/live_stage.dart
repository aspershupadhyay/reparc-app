import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/chalk.dart';
import '../../core/clock.dart';
import '../../core/format.dart';
import '../../core/icons.dart';
import '../../core/motion.dart';
import '../../core/palette.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../data/settings_repository.dart';
import '../../data/workout_repository.dart';
import '../../domain/plates.dart';
import 'guide_controller.dart';
import 'live_clock.dart';
import 'live_set.dart';
import 'loaded_bar.dart';
import 'ring_clock.dart';
import 'session_clock.dart';

/// The top row of the live workout: leave, the workout and its time, pause.
class LiveHead extends ConsumerWidget {
  const LiveHead({super.key, required this.detail, required this.onLeave});
  final SessionDetail detail;
  final VoidCallback onLeave;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme, s = detail.session;
    final paused = s.status == SessionStatus.paused;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 10, 8, 0),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Leave. The workout keeps running.',
            onPressed: onLeave,
            icon: const AppIcon(AppGlyph.down),
          ),
          Expanded(
            child: Semantics(
              button: true,
              label: '${s.name}. Rename',
              excludeSemantics: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () async {
                  final name = await promptText(context, title: 'Rename workout', label: 'Name', initial: s.name);
                  if (name != null && context.mounted) {
                    await guardedWrite(context, () => ref.read(workoutRepoProvider).renameSession(s.id, name));
                  }
                },
                child: MediaQuery.withClampedTextScaling(
                  maxScaleFactor: 1.3,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        s.name,
                        style: t.titleMedium?.copyWith(height: 1.25),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      SessionClock(
                        sessionId: s.id,
                        style: t.bodySmall!.weight(FontWeight.w600).tabular,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: paused ? 'Continue workout' : 'Pause workout',
            onPressed: () => guardedWrite(context, () => ref.read(guideProvider.notifier).setPaused(s.id, !paused)),
            icon: AppIcon(paused ? AppGlyph.play : AppGlyph.pause),
          ),
        ],
      ),
    );
  }
}

/// The clock inside the loaded bar.
class LiveStage extends ConsumerStatefulWidget {
  const LiveStage({super.key, required this.detail, required this.live, required this.onTap});
  final SessionDetail detail;

  /// The set the dials show, or the last one when everything is done.
  final LiveSet? live;

  /// Opens the plates, for a bar.
  final VoidCallback? onTap;

  static double heightFor(double screen) => (screen * 0.25).clamp(128.0, 200.0);

  @override
  ConsumerState<LiveStage> createState() => _LiveStageState();
}

class _LiveStageState extends ConsumerState<LiveStage> with TickerProviderStateMixin {
  /// The bar opens to make room for the clock.
  late final _open = AnimationController(vsync: this, duration: const Duration(milliseconds: 780));

  /// The bar shakes a little when it goes back on the rack.
  late final _shake = AnimationController(vsync: this, duration: const Duration(milliseconds: 620));
  late final _part = AnimationController(vsync: this);
  final _face = ValueNotifier<LiveClock?>(null);
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    // Often enough for the ring to glide, and far cheaper than every frame.
    _timer = Timer.periodic(const Duration(milliseconds: 125), (_) => _tick());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_open.isDismissed) reduceMotion(context) ? _open.value = 1 : _open.forward();
    _tick(jump: true);
  }

  @override
  void didUpdateWidget(LiveStage old) {
    super.didUpdateWidget(old);
    if (widget.detail.completedSets > old.detail.completedSets && !reduceMotion(context)) _shake.forward(from: 0);
    _tick();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _open.dispose();
    _shake.dispose();
    _part.dispose();
    _face.dispose();
    super.dispose();
  }

  void _tick({bool jump = false}) {
    if (!mounted) return;
    final live = widget.live;
    final now = liveClock(
      widget.detail,
      ref.read(guideProvider),
      next: nextSet(widget.detail) ?? (live == null || live.set.completed ? null : (live.view, live.set)),
      guided: ref.read(currentSettingsProvider).guideOn,
      now: ref.read(clockProvider)().toUtc(),
    );
    if (now != _face.value) {
      // Never while the tree is being built: the first face is set before
      // anything listens, later ones come from the timer.
      _face.value = now;
    }
    if (jump || reduceMotion(context) || (now.part - _part.value).abs() < 0.02) {
      if (!_part.isAnimating) _part.value = now.part;
    } else if (!_part.isAnimating) {
      _part.animateTo(now.part, duration: const Duration(milliseconds: 420), curve: Curves.easeOut);
    }
  }

  static const _drop = [0.0, 9.0, -5.0, 3.0, -1.5, 0.0], _tilt = [0.0, 0.7, -0.5, 0.3, -0.1, 0.0];

  static double _along(List<double> k, double t) {
    final x = t * (k.length - 1), i = math.min(x.floor(), k.length - 2);
    return k[i] + (k[i + 1] - k[i]) * Curves.easeOut.transform(x - i);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme, p = context.pal, live = widget.live;
    final screen = MediaQuery.sizeOf(context).height - MediaQuery.paddingOf(context).vertical;
    final height = LiveStage.heightFor(screen);
    final clock = t.displayLarge!.sized((screen * 0.052).clamp(32.0, 42.0), em: -0.04, height: 1.05).tabular;
    return SizedBox(
      height: height,
      child: LayoutBuilder(
        builder: (context, box) {
          // The picture is 390 × 168 and keeps its shape.
          final k = math.min(box.maxWidth / 390, height / 168);
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onTap,
            child: Center(
              child: SizedBox(
                width: 390 * k,
                height: 168 * k,
                child: AnimatedBuilder(
                  animation: _open,
                  builder: (context, _) {
                    final u = Curves.easeOutQuart.transform(((_open.value * 780 - 160) / 620).clamp(0.0, 1.0));
                    final inside = (u * 2 - 1).clamp(0.0, 1.0);
                    return Stack(
                      alignment: Alignment.center,
                      clipBehavior: Clip.none,
                      children: [
                        if (live != null)
                          AnimatedBuilder(
                            animation: _shake,
                            builder: (_, child) => Transform.translate(
                              offset: Offset(0, _along(_drop, _shake.value) * k),
                              child: Transform.rotate(
                                angle: _along(_tilt, _shake.value) * math.pi / 180,
                                child: child,
                              ),
                            ),
                            child: RepaintBoundary(child: _kit(live, k, u, p, t)),
                          ),
                        if (inside > 0) ...[
                          Opacity(
                            opacity: inside,
                            child: ClockRings(
                              done: [
                                for (final e in widget.detail.exercises)
                                  for (final s in e.sets)
                                    if (s.completed || !e.item.skipped) s.completed,
                              ],
                              part: _part,
                              scale: k,
                            ),
                          ),
                          Opacity(
                            opacity: inside,
                            child: ValueListenableBuilder(
                              valueListenable: _face,
                              builder: (_, f, _) => Semantics(
                                label: f?.spoken,
                                excludeSemantics: true,
                                child: SizedBox(
                                  width: 112 * k,
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          f?.label ?? '',
                                          style: t.labelSmall!
                                              .weight(FontWeight.w600)
                                              .sized(13, height: 1.45)
                                              .copyWith(color: p.ink),
                                          textScaler: TextScaler.noScaling,
                                        ),
                                        Text(f?.time ?? '', style: clock, textScaler: TextScaler.noScaling),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    );
                  },
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _kit(LiveSet live, double k, double open, Palette p, TextTheme t) {
    if (live.kind != LoadKind.none) {
      return LoadedBar(
        kind: live.kind,
        unit: live.unit,
        load: live.bar ?? emptyBarOf(ref.watch(currentSettingsProvider), live),
        weight: live.load,
        effort: live.effort,
        gap: 172 * k * open,
        height: 168 * k,
      );
    }
    // No kit to draw: what was done last time, and what to beat.
    final i = live.view.sets.where((x) => x.setType != SetType.warmup).toList().indexWhere((x) => x.id == live.set.id);
    final last = live.memory?.last ?? const [];
    final before = i < 0 || last.isEmpty ? null : last[math.min(i, last.length - 1)].reps;
    final now = live.showsReps ? live.reps : null;
    if (now == null && before == null) return const SizedBox.shrink();
    Widget side(String value, String label) => SizedBox(
      width: 100 * k,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            value,
            style: t.headlineSmall!.sized(30 * k, em: -1 / 30, height: 1.1).tabular,
            textScaler: TextScaler.noScaling,
          ),
          Text(label, style: t.bodySmall!.sized(13 * k, height: 1.3), textScaler: TextScaler.noScaling),
        ],
      ),
    );
    return Opacity(
      opacity: open,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          side(before == null ? '–' : '$before', 'last time'),
          side(now == null ? '–' : '$now', before == null ? 'to do' : 'to beat'),
        ],
      ),
    );
  }
}

/// The exercise, and one line about the weight: the plates on each side, or
/// the kit. A tap opens the plates or the guide.
class LiveTitle extends StatelessWidget {
  const LiveTitle({super.key, required this.name, required this.line, required this.onTap});
  final String name;
  final String? line;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            header: true,
            liveRegion: true,
            // The name comes in from the side when another exercise is next.
            child: AnimatedSwitcher(
              duration: motionOf(context, const Duration(milliseconds: 300)),
              reverseDuration: Duration.zero,
              transitionBuilder: (child, a) => FadeTransition(
                opacity: a,
                child: AnimatedBuilder(
                  animation: a,
                  child: child,
                  builder: (_, child) => Transform.translate(
                    offset: Offset(30 * (1 - Curves.easeOutCubic.transform(a.value)), 0),
                    child: child,
                  ),
                ),
              ),
              child: Text(
                name,
                key: ValueKey(name),
                style: t.titleLarge,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
          if (line case final line?)
            Pressable(
              onTap: onTap,
              label: line,
              scale: 1,
              dim: 0.55,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 36),
                child: Center(
                  widthFactor: 1,
                  heightFactor: 1,
                  child: Text(line, style: t.bodySmall, textAlign: TextAlign.center),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The bar with nothing on it, while the weight is not known.
BarLoad? emptyBarOf(AppSettings settings, LiveSet live) {
  if (!live.kind.hasPlates) return null;
  final bar = settings.barFor(live.kind, live.unit);
  return BarLoad(bar: bar, perSide: const [], total: bar, missing: 0);
}

/// One line about the kit: "Each side 15 + 1.25", "Set the pin".
String kitLine(LiveSet live, AppSettings settings) {
  final kit = live.equipment?.trim() ?? '';
  return switch (live.kind) {
    LoadKind.barbell || LoadKind.ezBar => barText(live.bar ?? emptyBarOf(settings, live)!, live.unit),
    LoadKind.dumbbell => kit.toLowerCase().startsWith('dumbbells') ? 'One dumbbell in each hand' : 'One dumbbell',
    LoadKind.stack => 'Set the pin',
    LoadKind.none when live.set.setType == SetType.warmup => 'Warm-up',
    LoadKind.none when kit.isEmpty || kit == 'other' => 'How to do it',
    LoadKind.none => '${kit[0].toUpperCase()}${kit.substring(1)}',
  };
}

/// "47.5 kg × 8", "12 reps", "40 s", or a dash.
String setLine(SetEntryLine v) {
  if (v.sec case final sec?) return sec < 60 ? '$sec s' : fmtClock(Duration(seconds: sec));
  final load = v.load, reps = v.reps;
  if (load != null && load > 0) {
    return [fmtWithUnit(load, v.unit, maxDecimals: 2), if (reps != null) '$reps'].join(' × ');
  }
  return reps == null ? '–' : '$reps rep${reps == 1 ? '' : 's'}';
}

/// The values one line of the ledger shows.
typedef SetEntryLine = ({double? load, String? unit, int? reps, int? sec});
