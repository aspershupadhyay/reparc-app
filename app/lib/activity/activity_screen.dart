import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/chalk.dart';
import '../core/charts.dart';
import '../core/clock.dart';
import '../core/dates.dart';
import '../core/format.dart';
import '../core/tokens.dart';
import '../core/widgets.dart';
import '../data/activity_repository.dart';
import '../data/database.dart';
import '../data/providers.dart';
import '../domain/efforts.dart';
import '../domain/heart.dart';
import '../domain/load.dart';
import '../domain/track.dart';
import '../features/analytics/insight_data.dart';
import '../features/analytics/parts.dart';
import '../features/workout/effort_sheet.dart';
import 'activity_format.dart';
import 'route_map.dart';

/// A saved run, walk, or ride (handbook 4.14).
class ActivityScreen extends ConsumerWidget {
  const ActivityScreen({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = ref.watch(activityDetailProvider(id));
    final d = detail.value;
    if (d != null) return _Activity(d, onOptions: () => _options(context, ref, d.activity));
    return AppPage(
      title: 'Activity',
      back: true,
      children: [
        if (detail.hasError)
          const EmptyState(title: 'This did not open', body: 'Your records are safe. Go back and open it again.')
        else if (!detail.isLoading)
          const EmptyState(title: 'This activity was deleted'),
      ],
    );
  }

  Future<void> _options(BuildContext context, WidgetRef ref, GpsActivity a) async {
    final choice = await showAppSheet<String>(
      context,
      (ctx) => SheetBody(
        title: a.name,
        children: [
          LineRow(title: 'Rename', onTap: () => Navigator.pop(ctx, 'rename')),
          LineRow(title: 'Delete', last: true, onTap: () => Navigator.pop(ctx, 'delete')),
        ],
      ),
    );
    if (choice == null || !context.mounted) return;
    final repo = ref.read(activityRepoProvider);
    if (choice == 'rename') {
      final name = await promptText(context, title: 'Rename', label: 'Name', initial: a.name);
      if (name != null && context.mounted) await guardedWrite(context, () => repo.rename(a.id, name));
      return;
    }
    final sure = await confirmAction(
      context,
      title: 'Delete ${a.name}?',
      body: 'The route, distance, and times are deleted from this phone. This cannot be undone.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!sure || !context.mounted) return;
    final gone = await guardedWrite(context, () async {
      await repo.delete(a.id);
      return true;
    });
    if (gone != true || !context.mounted) return;
    context.canPop() ? context.pop() : context.go('/workout');
    showMessage(context, '${a.kind.label} deleted.');
  }
}

/// What the page works out from the points. It is worked out once for a
/// track, not on every build.
class _Work {
  _Work(ActivityDetail d, {required this.metres})
    : used = d.stats.used,
      samples = trackSamples(d.stats.used, d.activity.kind, total: d.stats.distance),
      efforts = d.activity.kind != ActivityKind.run
          ? const []
          : [
              for (final target in effortDistances) ?bestEffort(d.stats.used, target, total: d.stats.distance),
            ];

  final List<TrackPoint> used;
  final List<TrackSample> samples;
  final double metres;

  /// Runs only: a best time says little about a walk, and wind and drafting
  /// decide a ride.
  final List<BestEffort> efforts;

  late final race = raceTimes(efforts);

  /// One effort as long as the run repeats the numbers at the top.
  bool get showsEfforts => efforts.length > 1 || efforts.isNotEmpty && efforts.first.metres < metres * 0.97;
}

class _Activity extends ConsumerStatefulWidget {
  const _Activity(this.d, {required this.onOptions});
  final ActivityDetail d;
  final VoidCallback onOptions;

  @override
  ConsumerState<_Activity> createState() => _ActivityState();
}

class _ActivityState extends ConsumerState<_Activity> {
  late _Work _work = _Work(widget.d, metres: widget.d.stats.distance);

  @override
  void didUpdateWidget(_Activity old) {
    super.didUpdateWidget(old);
    if (old.d.points.length != widget.d.points.length || old.d.activity.id != widget.d.activity.id) {
      _work = _Work(widget.d, metres: widget.d.stats.distance);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final settings = ref.watch(currentSettingsProvider);
    final unit = settings.distanceUnit, miles = unit == 'mi';
    final d = widget.d, a = d.activity, s = d.stats, kind = a.kind;
    final repo = ref.read(activityRepoProvider);
    final elapsed = repo.elapsed(a);
    final sum = d.summary(heightCm: settings.profile.heightCm, elapsed: elapsed);

    // The day and the time where the person was, not where the phone is now.
    final day = localDayOfInstant(a.startedAt, a.utcOffsetMinutes);
    final local = a.startedAt.toUtc().add(Duration(minutes: a.utcOffsetMinutes));
    final thisYear = ref.read(clockProvider)().year == day.year;
    final when = '${fmtDate(day)}${thisYear ? '' : ' ${day.year}'}, ${fmtTime(local)}';

    final (dist, distUnit) = distanceParts(sum.metres, unit);
    final average = sum.metres < 10 || sum.moving.inSeconds == 0 ? null : sum.metres / sum.moving.inSeconds;
    final pace = paceOrSpeed(kind, metresPerSec: average, unit: unit);
    final energy = sum.fromSteps || !settings.showEnergy
        ? null
        : activityEnergy(kind, metres: sum.metres, moving: sum.moving, weightKg: settings.profile.weightKg);

    final whole = wholeSplits(s, unit);
    double speedOf(TrackSplit x) => x.time.inMilliseconds == 0 ? 0 : x.metres / (x.time.inMilliseconds / 1000);
    TrackSplit? fastest;
    for (final x in whole) {
      if (fastest == null || speedOf(x) > speedOf(fastest)) fastest = x;
    }

    final more = [
      // The clock with stops and pauses, when there were any.
      if ((elapsed - sum.moving).inSeconds >= 10)
        LineRow(title: 'From start to finish', value: fmtActivityTime(elapsed)),
      if (!sum.fromSteps) ...[
        if (s.elevationGain case final up?)
          LineRow(title: 'Climb', value: 'About ${heightParts(up, unit).$1} ${heightParts(up, unit).$2}'),
        if (s.maxSpeed case final v?)
          LineRow(
            title: 'Fastest 10 seconds',
            value: () {
              final x = paceOrSpeed(kind, metresPerSec: v, unit: unit);
              return '${x.$1} ${x.$2}';
            }(),
          ),
      ],
      if (energy != null)
        LineRow(
          title: 'Energy',
          sub: 'An estimate',
          value: 'About ${fmtNum((energy / 10).round() * 10, maxDecimals: 0)} kcal',
          chevron: true,
          onTap: () => context.push('/how/burn'),
        ),
    ];

    return AppPage(
      title: a.name,
      back: true,
      actions: [HeadButton(icon: LucideIcons.ellipsis, label: 'Activity options', onTap: widget.onOptions)],
      children: [
        PageTitle(a.name, sub: when, bottom: 26),
        FactRow([
          Fact(dist, 'Distance', unit: distUnit),
          Fact(fmtActivityTime(sum.moving), sum.fromSteps ? 'Time' : 'Moving time'),
          sum.fromSteps
              ? Fact(fmtNum(a.steps ?? 0, maxDecimals: 0), 'Steps')
              : Fact(pace.$1, kind.showsSpeed ? 'Speed' : 'Pace', unit: pace.$2),
        ]),
        if (sum.fromSteps)
          Padding(
            padding: const EdgeInsets.only(top: Space.l),
            child: Text(
              'Estimated from ${fmtNum(a.steps ?? 0, maxDecimals: 0)} steps and your height. '
              'GPS did not measure this one.',
              style: t.bodySmall,
            ),
          )
        else if (s.used.length > 1) ...[
          const SizedBox(height: 26),
          RouteView(points: s.used, label: 'The route, ${speakDistance(sum.metres, unit)}.'),
        ],
        const SizedBox(height: 26),
        LineRow(
          title: 'How hard was it?',
          value: a.effort == null ? 'Add' : '${a.effort} of 10, ${effortWords[a.effort!].toLowerCase()}',
          chevron: true,
          last: true,
          onTap: () => _rate(a),
        ),
        if (!sum.fromSteps && _work.samples.length > 7)
          _Along(work: _work, activity: a, unit: unit, average: average, climb: s.elevationGain),
        if (whole.isNotEmpty && s.splits.length > 1 && !sum.fromSteps) ...[
          SectionTitle(
            'Splits',
            sub: '${kind.showsSpeed ? 'Speed' : 'Pace'} for each ${miles ? 'mile' : 'kilometre'}',
            bottom: Space.s,
          ),
          for (final x in s.splits)
            MeterRow(
              label: whole.contains(x)
                  ? '${x.index}'
                  : '${distanceParts(x.metres, miles ? unit : 'km').$1} ${miles ? 'mi' : 'km'}',
              sub: identical(x, fastest) && whole.length > 1 ? 'Fastest' : null,
              value: fastest == null || speedOf(fastest) <= 0 ? 0 : speedOf(x) / speedOf(fastest),
              text: paceOrSpeed(kind, metresPerSec: speedOf(x), unit: unit).$1,
              labelWidth: 60,
              textWidth: 48,
              semanticLabel: [
                whole.contains(x)
                    ? '${miles ? 'Mile' : 'Kilometre'} ${x.index}'
                    : 'Last ${speakDistance(x.metres, unit)}',
                () {
                  final v = paceOrSpeed(kind, metresPerSec: speedOf(x), unit: unit);
                  return '${v.$1} ${v.$2}';
                }(),
                if (identical(x, fastest) && whole.length > 1) 'fastest',
              ].join(', '),
            ),
        ],
        if (_work.showsEfforts) ...[
          const SectionTitle('Best efforts', sub: 'The fastest stretch without a pause'),
          for (final (i, e) in _work.efforts.indexed)
            LineRow(
              title: effortName(e.metres),
              sub: 'From ${fmtPlace(e.startMetre, unit)}',
              value: fmtActivityTime(e.time),
              last: i == _work.efforts.length - 1,
            ),
        ],
        if (_work.race case final r?) ...[
          SectionTitle(
            'Predicted times',
            sub:
                'If this ${effortName(r.from.metres).toLowerCase()} was as hard as you can run, '
                'and you train for the distance.',
            action: const HowMark('race'),
          ),
          for (final (i, (metres, time)) in r.times.indexed)
            LineRow(
              title: effortName(metres),
              value: 'About ${fmtAbout(time)}',
              last: i == r.times.length - 1,
            ),
        ],
        if (a.endedAt case final end?)
          _Heart(activity: a, end: end, metres: sum.fromSteps ? null : sum.metres, moving: sum.moving),
        if (more.isNotEmpty) const SectionTitle('Details'),
        ...more,
        if (a.note != null) ...[const SizedBox(height: Space.l), Text(a.note!, style: t.bodyMedium)],
        const SizedBox(height: Space.l),
        Text(
          sum.fromSteps ? 'Recorded on this phone.' : 'Measured with GPS. The route stays on this phone.',
          style: t.bodySmall,
        ),
        const HowLink('route'),
      ],
    );
  }

  Future<void> _rate(GpsActivity a) async {
    final v = await showEffortSheet(context, now: a.effort);
    if (v == null || !mounted) return;
    await guardedWrite(context, () => ref.read(activityRepoProvider).setEffort(a.id, v));
  }
}

enum _Line { pace, height, heart }

/// Pace, height, or heart rate along the way, read with a finger.
class _Along extends ConsumerStatefulWidget {
  const _Along({
    required this.work,
    required this.activity,
    required this.unit,
    required this.average,
    required this.climb,
  });
  final _Work work;
  final GpsActivity activity;
  final String unit;
  final double? average;
  final double? climb;

  @override
  ConsumerState<_Along> createState() => _AlongState();
}

class _AlongState extends ConsumerState<_Along> {
  _Line _line = _Line.pace;

  /// The chart's axis is time in whole hours. Here one hour is one metre.
  static final _zero = DateTime.utc(2000);
  static DateTime _x(double metres) => _zero.add(Duration(hours: metres.round()));
  String _place(DateTime d) {
    final m = d.difference(_zero).inHours.toDouble();
    return m == 0 ? 'Start' : fmtPlace(m, widget.unit);
  }

  @override
  Widget build(BuildContext context) {
    final samples = widget.work.samples, unit = widget.unit, a = widget.activity;
    final beats = a.endedAt == null
        ? const <Beat>[]
        : ref.watch(beatsProvider((a.startedAt.toUtc(), a.endedAt!.toUtc()))).value ?? const <Beat>[];
    final measured = a.endedAt != null && beatCoverage(beats, a.startedAt, a.endedAt!) >= minBeatCoverage;
    final heights = [for (final s in samples) ?s.altitude];
    // Under 5 m of difference the line would be GPS noise.
    final hills =
        heights.length > samples.length / 2 &&
        heights.reduce((a, b) => a > b ? a : b) - heights.reduce((a, b) => a < b ? a : b) >= 5;
    final lines = [_Line.pace, if (hills) _Line.height, if (measured) _Line.heart];
    final line = lines.contains(_line) ? _line : _Line.pace;
    final speed = a.kind.showsSpeed;
    final first = heights.firstOrNull ?? 0;

    final chart = switch (line) {
      _Line.pace => ReadChart(
        key: const ValueKey(_Line.pace),
        top: 0,
        kind: ChartKind.line,
        points: [for (final s in samples) ChartPoint(_x(s.metres), s.speed)],
        format: (v) => paceOrSpeed(a.kind, metresPerSec: v, unit: unit).$1,
        day: _place,
        value: paceOrSpeed(a.kind, metresPerSec: widget.average, unit: unit).$1,
        unit: paceOrSpeed(a.kind, metresPerSec: 1, unit: unit).$2,
        caption: 'Average. Higher is faster',
      ),
      _Line.height => ReadChart(
        key: const ValueKey(_Line.height),
        top: 0,
        kind: ChartKind.line,
        points: [
          for (final s in samples)
            ChartPoint(_x(s.metres), s.altitude == null ? null : s.altitude! - first, note: 'from the start'),
        ],
        format: (v) => '${v >= 0.5 ? '+' : ''}${heightParts(v, unit).$1}',
        day: _place,
        value: widget.climb == null ? null : heightParts(widget.climb!, unit).$1,
        unit: heightParts(0, unit).$2,
        caption: 'Climbed in all, an estimate',
      ),
      _Line.heart => ReadChart(
        key: const ValueKey(_Line.heart),
        top: 0,
        kind: ChartKind.line,
        points: [for (final s in samples) ChartPoint(_x(s.metres), _rateAt(beats, s.at))],
        format: (v) => fmtNum(v, maxDecimals: 0),
        day: _place,
        value: fmtNum(beats.fold(0.0, (x, b) => x + b.bpm) / beats.length, maxDecimals: 0),
        unit: 'bpm',
        caption: 'Average. Highest ${fmtNum(beats.map((b) => b.bpm).reduce((x, y) => x > y ? x : y), maxDecimals: 0)}',
      ),
    };
    String name(_Line l) => switch (l) {
      _Line.pace => speed ? 'Speed' : 'Pace',
      _Line.height => 'Height',
      _Line.heart => 'Heart rate',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (lines.length == 1)
          SectionTitle(name(line), bottom: Space.s)
        else
          Padding(
            padding: const EdgeInsets.only(top: Space.section),
            child: TextTabs<_Line>(
              values: lines,
              selected: line,
              label: name,
              onChanged: (v) => setState(() => _line = v),
            ),
          ),
        SwapView(child: chart),
      ],
    );
  }

  /// The average of the readings within half a minute of [at].
  static double? _rateAt(List<Beat> beats, DateTime at) {
    var lo = 0, hi = beats.length;
    final from = at.subtract(const Duration(seconds: 30)), to = at.add(const Duration(seconds: 30));
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      beats[mid].at.isBefore(from) ? lo = mid + 1 : hi = mid;
    }
    var sum = 0.0, n = 0;
    for (var i = lo; i < beats.length && !beats[i].at.isAfter(to); i++) {
      sum += beats[i].bpm;
      n++;
    }
    return n == 0 ? null : sum / n;
  }
}

/// Zones and metres for each heartbeat, when the health store has readings
/// for most of the activity.
class _Heart extends ConsumerWidget {
  const _Heart({required this.activity, required this.end, required this.metres, required this.moving});
  final GpsActivity activity;
  final DateTime end;

  /// Null when steps gave the distance: an estimate over an estimate.
  final double? metres;
  final Duration moving;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final beats = ref.watch(beatsProvider((activity.startedAt.toUtc(), end.toUtc()))).value ?? const <Beat>[];
    if (beatCoverage(beats, activity.startedAt, end) < minBeatCoverage) return const SizedBox.shrink();
    // The same highest rate as in Analytics, so the zones agree.
    final max = ref.watch(heartProvider(84)).value?.max;
    final zones = max == null ? const <HeartZone, Duration>{} : zoneTimes(beats, max.bpm, end: end);
    final longest = zones.values.fold(1, (a, d) => d.inSeconds > a ? d.inSeconds : a);
    final perBeat = metres == null ? null : metresPerBeat(metres: metres!, moving: moving, beats: beats);
    // Each part is its own stop for a screen reader.
    return Semantics(
      explicitChildNodes: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (max != null && zones.isNotEmpty) ...[
            const SectionTitle('Heart rate zones', action: HowMark('zones'), bottom: Space.s),
            for (final z in HeartZone.values.reversed)
              MeterRow(
                label: z.label,
                sub: '${z.range(max.bpm).$1}–${z.range(max.bpm).$2} bpm',
                value: (zones[z] ?? Duration.zero).inSeconds / longest,
                text: '${(zones[z] ?? Duration.zero).inMinutes} min',
                labelWidth: 96,
                textWidth: 62,
              ),
          ],
          if (perBeat != null) ...[
            const SectionTitle('Metres for each heartbeat', action: HowMark('efficiency'), bottom: 10),
            BigNumber(
              value: fmtNum(perBeat, maxDecimals: 2),
              unit: 'm',
              caption: 'More at the same effort means the work costs less.',
            ),
          ],
        ],
      ),
    );
  }
}
