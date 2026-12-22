import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart' show Geolocator;
import 'package:go_router/go_router.dart';

import '../app/look_reveal.dart';
import '../core/chalk.dart';
import '../core/clock.dart';
import '../core/format.dart';
import '../core/icons.dart';
import '../core/palette.dart';
import '../core/theme.dart';
import '../core/tokens.dart';
import '../core/widgets.dart';
import '../data/activity_repository.dart';
import '../data/database.dart';
import '../data/models.dart';
import '../data/providers.dart';
import '../domain/track.dart';
import '../features/workout/session_clock.dart';
import 'activity_format.dart';
import 'location_source.dart';
import 'recorder.dart';
import 'route_map.dart';

/// Starts a run, walk, or ride: explains location the first time, asks
/// the phone, then opens the recording screen (handbook 4.14).
Future<void> startActivity(BuildContext context, WidgetRef ref, ActivityKind kind) async {
  final live = ref.read(liveActivityProvider).value;
  if (live != null) {
    unawaited(context.push('/track/${live.id}'));
    return;
  }
  if (ref.read(liveSessionProvider).value != null) {
    showMessage(context, 'Finish the workout in progress first.');
    return;
  }
  final access = await ref.read(recorderProvider.notifier).start(kind);
  if (!context.mounted) return;
  if (access == LocationAccess.allowed) return _open(context, ref);
  final settings = switch (access) {
    LocationAccess.serviceOff => 'Turn on location',
    LocationAccess.deniedForever || LocationAccess.approximate => 'Open settings',
    _ => null,
  };
  final why = switch (access) {
    LocationAccess.serviceOff => 'Location is off for this phone.',
    LocationAccess.approximate =>
      'RepArc has approximate location only. It is hundreds of metres off, so GPS cannot measure distance.',
    LocationAccess.deniedForever => 'Location is not allowed for RepArc.',
    _ => 'Location was not allowed.',
  };
  if (kind == ActivityKind.ride) {
    showMessage(
      context,
      '$why Rides need precise GPS. Nothing was started.',
      actionLabel: settings == null ? null : 'Settings',
      onAction: settings == null ? null : () => ref.read(locationSourceProvider).openSettings(),
    );
    return;
  }
  // Runs and walks can still be measured by steps.
  final choice = await showAppSheet<String>(context, (ctx) {
    final t = Theme.of(ctx).textTheme;
    return SheetBody(
      title: 'No GPS',
      children: [
        Text(why, style: t.bodyLarge?.copyWith(color: ctx.pal.inkSoft)),
        const SizedBox(height: Space.s),
        Text(
          'You can record with steps instead. Distance is an estimate from your steps and height, without a route.',
          style: t.bodyLarge?.copyWith(color: ctx.pal.inkSoft),
        ),
        const SizedBox(height: 22),
        FilledButton(onPressed: () => Navigator.pop(ctx, 'steps'), child: const Text('Record with steps')),
        if (settings != null) ...[
          const SizedBox(height: 10),
          QuietButton(label: settings, expand: true, onTap: () => Navigator.pop(ctx, 'settings')),
        ],
      ],
    );
  });
  if (!context.mounted || choice == null) return;
  if (choice == 'settings') return ref.read(locationSourceProvider).openSettings();
  final ok = await ref.read(recorderProvider.notifier).startWithSteps(kind);
  if (!context.mounted) return;
  if (ok) return _open(context, ref);
  showMessage(
    context,
    'Recording with steps needs the Physical activity permission.',
    actionLabel: 'Settings',
    onAction: Geolocator.openAppSettings,
  );
}

Future<void> _open(BuildContext context, WidgetRef ref) async {
  unawaited(HapticFeedback.mediumImpact());
  final id = ref.read(liveActivityProvider).value?.id ?? (await ref.read(activityRepoProvider).live())?.id;
  if (id != null && context.mounted) unawaited(context.push('/track/$id'));
}

/// The recording screen (handbook 4.14): one large number to read at a
/// glance, black while the clock runs, and the app's own look when paused.
class TrackScreen extends ConsumerStatefulWidget {
  const TrackScreen({super.key, required this.id});
  final String id;

  @override
  ConsumerState<TrackScreen> createState() => _TrackScreenState();
}

class _TrackScreenState extends ConsumerState<TrackScreen> {
  static final _work = buildTheme(Palette.work),
      _light = buildTheme(Palette.light),
      _rest = buildTheme(Palette.restDark);

  /// Set by the button, so the look changes with the tap and not when the
  /// record has been saved.
  bool? _paused;
  bool _busy = false, _left = false;
  int _splits = -1;

  @override
  Widget build(BuildContext context) {
    final detail = ref.watch(activityDetailProvider(widget.id));
    final d = detail.value;
    // Black from the first frame, so the screen does not flash white.
    if (d == null && detail.isLoading) return Scaffold(backgroundColor: Palette.work.bg);
    if (d == null) {
      return AppPage(
        title: 'Recording',
        back: true,
        children: [
          detail.hasError
              ? const EmptyState(title: 'This did not open', body: 'Your records are safe. Go back and open it again.')
              : const EmptyState(title: 'This activity was deleted'),
        ],
      );
    }
    final a = d.activity;
    if (a.status == ActivityStatus.finished && !_left) {
      // Finished from somewhere else, for example a restored backup.
      _left = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) context.go('/workout/activity/${widget.id}');
      });
    }
    final saved = a.status == ActivityStatus.paused;
    if (_paused == saved) _paused = null;
    final paused = _paused ?? saved;
    _markSplit(d, paused: paused);

    final dark = Theme.of(context).brightness == Brightness.dark;
    final look = !paused
        ? _work
        : dark
        ? _rest
        : _light;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: paused && !dark ? SystemUiOverlayStyle.dark : SystemUiOverlayStyle.light,
      child: Theme(
        data: look,
        child: Builder(
          builder: (context) => _Live(
            detail: d,
            paused: paused,
            onToggle: (from) => _toggle(from, a, pause: !paused),
            onFinish: () => _finish(context, d),
          ),
        ),
      ),
    );
  }

  /// One short buzz for each full kilometre or mile, felt without looking.
  void _markSplit(ActivityDetail d, {required bool paused}) {
    final n = wholeSplits(d.stats, ref.read(currentSettingsProvider).distanceUnit).length;
    if (_splits >= 0 && n > _splits && !paused) unawaited(HapticFeedback.heavyImpact());
    _splits = n;
  }

  Future<void> _toggle(BuildContext from, GpsActivity a, {required bool pause}) async {
    if (_busy) return;
    _busy = true;
    unawaited(HapticFeedback.mediumImpact());
    final rec = ref.read(recorderProvider.notifier);
    final write = pause ? rec.pause() : rec.resume(a);
    Future<void> change() async {
      if (mounted) setState(() => _paused = pause);
    }

    final reveal = LookReveal.maybeOf(from);
    try {
      await Future.wait([write, reveal == null ? change() : reveal.run(from, change)]);
    } catch (_) {
      if (mounted) {
        setState(() => _paused = null);
        showMessage(context, pause ? 'Pause did not work. Try again.' : 'Recording did not start again. Try again.');
      }
    } finally {
      _busy = false;
    }
  }

  Future<void> _finish(BuildContext context, ActivityDetail d) async {
    final a = d.activity, settings = ref.read(currentSettingsProvider);
    final kind = a.kind.label.toLowerCase();
    final elapsed = ref.read(activityRepoProvider).elapsed(a);
    final s = d.summary(heightCm: settings.profile.heightCm, elapsed: elapsed), empty = s.metres < 10;
    final (dist, unit) = distanceParts(s.metres, settings.distanceUnit);
    final choice = await showAppSheet<String>(context, (ctx) {
      final t = Theme.of(ctx).textTheme;
      return SheetBody(
        title: empty ? 'No distance yet' : 'Finish this $kind?',
        children: [
          Text(
            empty ? 'Keep going, or end without saving.' : '$dist $unit in ${fmtActivityTime(elapsed)}',
            style: t.bodyLarge?.tabular.copyWith(color: ctx.pal.inkSoft),
          ),
          const SizedBox(height: 22),
          if (empty)
            FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Keep going'))
          else
            FilledButton(onPressed: () => Navigator.pop(ctx, 'save'), child: Text('Save $kind')),
          const SizedBox(height: 10),
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'discard'),
            style: TextButton.styleFrom(foregroundColor: ctx.pal.error),
            child: Text(empty ? 'End without saving' : 'Discard $kind'),
          ),
        ],
      );
    });
    if (!mounted || !context.mounted || choice == null) return;
    final rec = ref.read(recorderProvider.notifier);
    if (choice == 'discard') {
      if (!empty) {
        final sure = await confirmAction(
          context,
          title: 'Discard this $kind?',
          body: 'The route and times are deleted. This cannot be undone.',
          confirmLabel: 'Discard',
          destructive: true,
        );
        if (!sure || !context.mounted) return;
      }
      final gone = await guardedWrite(context, () async {
        await rec.discard(a.id);
        return true;
      });
      if (gone != true || !context.mounted) return;
      context.go('/workout');
      showMessage(context, '${a.kind.label} discarded.');
      return;
    }
    final done = await guardedWrite(context, () async {
      _left = true;
      await rec.finish(a.id, heightCm: settings.profile.heightCm);
      return true;
    });
    if (done != true) {
      _left = false;
      return;
    }
    unawaited(HapticFeedback.heavyImpact());
    if (context.mounted) context.go('/workout/activity/${a.id}');
  }
}

class _Live extends ConsumerWidget {
  const _Live({required this.detail, required this.paused, required this.onToggle, required this.onFinish});
  final ActivityDetail detail;
  final bool paused;
  final ValueChanged<BuildContext> onToggle;
  final VoidCallback onFinish;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.pal;
    final t = Theme.of(context).textTheme;
    final media = MediaQuery.of(context);
    final side = sideFor(media.size.width);
    final settings = ref.watch(currentSettingsProvider), unit = settings.distanceUnit;
    final d = detail, a = d.activity, kind = a.kind;
    final repo = ref.read(activityRepoProvider);
    final sum = d.summary(heightCm: settings.profile.heightCm, elapsed: repo.elapsed(a));
    // Until something is measured, the clock is the number that moves.
    final measured = sum.metres >= 10;
    final (dist, distUnit) = distanceParts(sum.metres, unit);
    final average = paceOrSpeed(
      kind,
      metresPerSec: !measured || sum.moving.inSeconds == 0 ? null : sum.metres / sum.moving.inSeconds,
      unit: unit,
    );
    final now = paused ? null : currentPace(d.stats.used);
    final whole = wholeSplits(d.stats, unit);
    final miles = unit == 'mi';

    String clock() => fmtActivityTime(repo.elapsed(a));
    return Scaffold(
      backgroundColor: p.bg,
      body: Column(
        children: [
          SizedBox(height: math.max(8.0, media.padding.top)),
          _Top(activity: a, paused: paused, fromSteps: sum.fromSteps),
          Expanded(
            child: ListView(
              padding: EdgeInsets.fromLTRB(side, 26, side, 30),
              children: [
                if (measured)
                  _Huge(dist, distUnit == 'm' ? 'Metres' : (miles ? 'Miles' : 'Kilometres'), say: '$dist $distUnit')
                else
                  Ticker1s(builder: (_) => _Huge(clock(), 'Time', say: 'Time ${speakDuration(repo.elapsed(a))}')),
                if (measured)
                  Appear(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 34),
                      child: _Three([
                        _Small.ticking(clock, 'Time'),
                        sum.fromSteps
                            ? _Small(fmtNum(a.steps ?? 0, maxDecimals: 0), 'Steps')
                            : _Small(
                                paceOrSpeed(kind, secPerKm: now, unit: unit).$1,
                                kind.showsSpeed ? 'Speed' : 'Pace',
                                unit: average.$2,
                              ),
                        _Small(average.$1, 'Average', unit: average.$2),
                      ]),
                    ),
                  ),
                if (!sum.fromSteps && measured && d.stats.used.length > 1) ...[
                  const SizedBox(height: 34),
                  RouteView(
                    points: d.stats.used,
                    live: true,
                    height: 210,
                    label: 'The route so far, ${speakDistance(sum.metres, unit)}.',
                  ),
                ],
                if (whole.isNotEmpty && !sum.fromSteps) ...[
                  const SizedBox(height: 26),
                  for (final (i, x) in whole.reversed.indexed)
                    () {
                      final v = paceOrSpeed(
                        kind,
                        metresPerSec: x.time.inMilliseconds == 0 ? null : x.metres / (x.time.inMilliseconds / 1000),
                        unit: unit,
                      );
                      return LineRow(
                        title: '${miles ? 'Mile' : 'Kilometre'} ${x.index}',
                        value: '${v.$1} ${v.$2}',
                        strong: i == 0,
                        last: i == whole.length - 1,
                      );
                    }(),
                ],
              ],
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: p.line)),
            ),
            child: Padding(
              padding: EdgeInsets.fromLTRB(side, 20, side, math.max(24, media.padding.bottom + Space.s)),
              child: Row(
                children: [
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(minimumSize: const Size(minTarget, 56)),
                    onPressed: onFinish,
                    child: const Text('Finish'),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Builder(
                      builder: (button) => FilledButton(
                        onPressed: () => onToggle(button),
                        child: Text(paused ? 'Continue' : 'Pause', style: t.labelLarge?.copyWith(color: p.onAction)),
                      ),
                    ),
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

/// The name, and one quiet line about what is being measured.
class _Top extends ConsumerWidget {
  const _Top({required this.activity, required this.paused, required this.fromSteps});
  final GpsActivity activity;
  final bool paused, fromSteps;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final rec = ref.watch(recorderProvider), kind = activity.kind;
    // Worked out again each second, so the search time and a stale fix show.
    String status() {
      if (paused) return 'Paused';
      if (!activity.usesGps) return 'Steps only, no GPS';
      if (rec.lost) return 'GPS lost. Is location on?';
      final clock = ref.read(clockProvider)().toUtc();
      final meanwhile = rec.counting ? '. Steps count until then' : '';
      return switch (GpsSignal.of(rec.lastFix, kind, clock)) {
        GpsSignal.good => fromSteps ? 'GPS ready. Distance from steps so far' : GpsSignal.good.label,
        GpsSignal.weak =>
          'Weak GPS, ±${rec.lastFix!.accuracy.round()} m. Needs ±${kind.maxAccuracy.round()} m$meanwhile',
        GpsSignal.none =>
          rec.since == null || clock.difference(rec.since!).inSeconds < 30
              ? GpsSignal.none.label
              : 'Still no GPS. Go outside, away from tall buildings$meanwhile',
      };
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconButton(
            tooltip: 'Minimise. Recording goes on',
            icon: const AppIcon(AppGlyph.down, size: 24),
            onPressed: () => context.canPop() ? context.pop() : context.go('/workout'),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Column(
                children: [
                  Text(activity.name, textAlign: TextAlign.center, style: t.titleMedium),
                  Ticker1s(
                    builder: (_) => Semantics(
                      liveRegion: true,
                      child: Text(status(), textAlign: TextAlign.center, style: t.bodySmall),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: minTarget),
        ],
      ),
    );
  }
}

/// The number the screen is about.
class _Huge extends StatelessWidget {
  const _Huge(this.value, this.label, {required this.say});
  final String value, label, say;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Semantics(
      label: say,
      excludeSemantics: true,
      child: Column(
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              maxLines: 1,
              textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3),
              style: t.displayLarge?.sized(76, em: -0.05, height: 1).tabular,
            ),
          ),
          const SizedBox(height: 10),
          Text(label, style: t.bodySmall),
        ],
      ),
    );
  }
}

/// Three numbers side by side, or one under another with large text.
class _Three extends StatelessWidget {
  const _Three(this.items);
  final List<_Small> items;

  @override
  Widget build(BuildContext context) => MediaQuery.textScalerOf(context).scale(10) > 14
      ? Column(
          children: [
            for (final (i, x) in items.indexed) ...[if (i > 0) const SizedBox(height: Space.l), x],
          ],
        )
      : Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (i, x) in items.indexed) ...[if (i > 0) const SizedBox(width: Space.m), Expanded(child: x)],
          ],
        );
}

class _Small extends StatelessWidget {
  const _Small(String this.value, this.label, {this.unit}) : read = null;

  /// A clock: only this number is built again each second.
  const _Small.ticking(String Function() this.read, this.label) : value = null, unit = null;

  final String? value;
  final String Function()? read;
  final String label;
  final String? unit;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    // The unit stands with the name, so the three numbers keep one size.
    Widget number(String v) => Semantics(
      label: '$label: $v ${unit ?? ''}'.trim(),
      excludeSemantics: true,
      child: Column(
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(v, style: t.headlineSmall?.tabular),
          ),
          const SizedBox(height: 2),
          Text(unit == null ? label : '$label $unit', textAlign: TextAlign.center, style: t.bodySmall),
        ],
      ),
    );
    return read == null ? number(value!) : Ticker1s(builder: (_) => number(read!()));
  }
}
