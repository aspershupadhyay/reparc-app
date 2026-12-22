import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/chalk.dart';
import '../../core/charts.dart';
import '../../core/format.dart';
import '../../core/motion.dart';
import '../../core/palette.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/database.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../data/workout_repository.dart';
import '../../domain/analytics.dart';
import '../../domain/load.dart';
import '../../domain/plates.dart';
import '../../domain/targets.dart' show Sex;
import '../analytics/parts.dart';
import '../exercises/body3d/clay_body.dart';
import '../exercises/library/library.dart';
import '../exercises/lit.dart';
import 'effort_sheet.dart';
import 'live_set.dart';
import 'loaded_bar.dart';
import 'next_up.dart';
import 'record_moment.dart';
import 'session_detail_screen.dart';

/// The end of a workout: the heaviest bar swings and settles, then what was
/// new and what was done.
class LiveEnd extends ConsumerWidget {
  const LiveEnd({super.key, required this.id, required this.onHome});
  final String id;
  final VoidCallback onHome;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(sessionProvider(id)).value;
    final p = context.pal, t = Theme.of(context).textTheme, media = MediaQuery.of(context);
    if (d == null) return ColoredBox(color: p.bg);
    final settings = ref.watch(currentSettingsProvider), library = ref.watch(libraryProvider).value;
    final sets = recordsOf(d), work = workingSets(sets), volume = volumeOf(sets);
    final best = ref.watch(newBestsProvider(id)).value ?? const {};
    final done = [
      for (final e in d.exercises)
        if (e.completedSets > 0) e,
    ];
    final reps = work.fold(0, (a, r) => a + (r.set.reps ?? 0));
    final minutes = math.max(1, (SessionSummary(d.session, 0, 0).duration ?? Duration.zero).inMinutes);
    final top = _heaviestBar(done, best, library);
    final newest = [
      for (final e in done)
        if (best.contains(e.exercise.id)) e,
    ];
    final title = switch (newest.length) {
      0 => 'Done and saved',
      1 => 'New best: ${_low(newest.single.exercise.name)}',
      final n => '$n new bests',
    };
    final week = ref.watch(weekPlanProvider);
    final lit = litFor([for (final e in done) e.exercise.catalogId], library);
    return Scaffold(
      backgroundColor: p.bg,
      floatingActionButtonLocation: FloatingActionButtonLocation.endTop,
      floatingActionButton: newest.isEmpty
          ? null
          : SafeArea(
              child: IconButton(
                tooltip: 'Share',
                onPressed: () => showBestCard(context, [
                  for (final e in newest) (name: e.exercise.name, text: bestSetText(e.sets)),
                ]),
                icon: const Icon(LucideIcons.share, size: 22),
              ),
            ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: ListView(
              padding: EdgeInsets.fromLTRB(20, 70 + media.padding.top * 0.5, 20, 30),
              children: [
                if (top != null)
                  Bleed(
                    child: _Swing(set: top.$2, kind: top.$1),
                  )
                else if (lit.isNotEmpty)
                  Bleed(
                    child: SizedBox(
                      height: 300,
                      child: ClayBody(
                        female: settings.profile.sex == Sex.female,
                        label: 'Muscles worked',
                        lit: lit,
                        yaw: -0.5,
                        cy: 0.91,
                        ch: 1.94,
                      ),
                    ),
                  ),
                const SizedBox(height: 26),
                Semantics(
                  header: true,
                  liveRegion: true,
                  child: Text(title, style: t.displaySmall),
                ),
                const SizedBox(height: 6),
                Text(
                  [
                    '${d.session.name}.',
                    if (week.planned > 0) '${week.done} of ${math.max(week.planned, week.slots.length)} this week.',
                  ].join(' '),
                  style: t.bodyLarge?.copyWith(color: p.inkSoft),
                ),
                const SizedBox(height: 28),
                _CountUp([
                  ('$minutes', minutes == 1 ? 'Minute' : 'Minutes'),
                  ('${work.isEmpty ? sets.length : work.length}', 'Sets'),
                  if (volume.counted > 0)
                    (
                      fmtNum(volume.inUnit(settings.loadUnit), maxDecimals: 0),
                      '${settings.loadUnit} lifted',
                    )
                  else if (reps > 0)
                    ('$reps', 'Reps'),
                ]),
                const SizedBox(height: 10),
                // One tap that makes the training load real (handbook 5).
                LineRow(
                  title: 'How hard was it?',
                  value: d.session.effort == null
                      ? 'Rate it'
                      : '${d.session.effort} of 10, ${effortWords[d.session.effort!.clamp(0, 10)].toLowerCase()}',
                  strong: d.session.effort == null,
                  onTap: () async {
                    final v = await showEffortSheet(context, now: d.session.effort);
                    if (v == null || !context.mounted) return;
                    await guardedWrite(context, () => ref.read(workoutRepoProvider).setSessionEffort(id, v));
                  },
                ),
                for (final (i, e) in done.indexed)
                  LineRow(
                    title: e.exercise.name,
                    sub: setsText(e.sets),
                    trail: best.contains(e.exercise.id)
                        ? Text('New best', style: t.bodySmall?.weight(FontWeight.w700).copyWith(color: p.ink))
                        : null,
                    last: i == done.length - 1,
                  ),
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(20, 8, 20, math.max(24, media.padding.bottom + 8)),
            child: FilledButton(onPressed: onHome, child: const Text('Back to Home')),
          ),
        ],
      ),
    );
  }

  static String _low(String s) => s.isEmpty ? s : '${s[0].toLowerCase()}${s.substring(1)}';

  /// The heaviest set on a bar, from an exercise with a new best if there
  /// is one.
  static (LoadKind, SetEntry)? _heaviestBar(
    List<SessionExerciseView> done,
    Set<String> best,
    ExerciseLibrary? library,
  ) {
    (LoadKind, SetEntry)? found;
    for (final e in [...done.where((e) => best.contains(e.exercise.id)), ...done]) {
      final kind = loadKindOf(equipmentOf(e.exercise, library));
      if (!kind.hasPlates || found != null) continue;
      for (final s in e.sets) {
        if (s.completed && s.load != null && (found == null || s.load! > found.$2.load!)) found = (kind, s);
      }
    }
    return found;
  }
}

/// "82.5 kg × 6": the heaviest set, else the most reps.
String bestSetText(List<SetEntry> sets) {
  final done = sets.where((s) => s.completed && s.setType != SetType.warmup).toList()
    ..sort((a, b) {
      final l = (b.load ?? 0).compareTo(a.load ?? 0);
      return l != 0 ? l : (b.reps ?? 0).compareTo(a.reps ?? 0);
    });
  final s = done.firstOrNull;
  if (s == null) return missingText;
  if (s.load == null || s.load == 0) return s.reps == null ? missingText : '${s.reps} reps';
  return [fmtWithUnit(s.load, s.loadUnit, maxDecimals: 2), if (s.reps != null) '${s.reps}'].join(' × ');
}

/// The bar comes down, swings, and stays a little bent.
class _Swing extends ConsumerStatefulWidget {
  const _Swing({required this.kind, required this.set});
  final LoadKind kind;
  final SetEntry set;

  @override
  ConsumerState<_Swing> createState() => _SwingState();
}

class _SwingState extends ConsumerState<_Swing> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1500));
  Timer? _wait;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_wait != null || _c.value > 0) return;
    if (reduceMotion(context)) {
      _c.value = 1;
    } else {
      _wait = Timer(const Duration(milliseconds: 300), () {
        if (mounted) _c.forward();
      });
    }
  }

  @override
  void dispose() {
    _wait?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(currentSettingsProvider), unit = widget.set.loadUnit ?? s.loadUnit;
    final load = loadBar(widget.set.load!, bar: s.barFor(widget.kind, unit), plates: s.platesFor(unit));
    return AnimatedBuilder(
      animation: _c,
      builder: (_, _) {
        final p = _c.value, b = 4 + 6 * math.sin(p * 9) * math.exp(-p * 4.5) * (1 - p);
        return LoadedBar(kind: widget.kind, unit: unit, load: load, bend: math.max(0, b * math.min(1, p * 5)));
      },
    );
  }
}

/// Three numbers that roll up from zero once the screen is open.
class _CountUp extends StatefulWidget {
  const _CountUp(this.facts);
  final List<(String, String)> facts;

  @override
  State<_CountUp> createState() => _CountUpState();
}

class _CountUpState extends State<_CountUp> {
  bool _on = false;
  Timer? _t;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_on || _t != null) return;
    if (reduceMotion(context)) {
      _on = true;
      return;
    }
    _t = Timer(const Duration(milliseconds: 380), () {
      if (!mounted) return;
      setState(() => _on = true);
      HapticFeedback.selectionClick();
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FactRow([
    for (final (value, label) in widget.facts) Fact(_on ? value : value.replaceAll(RegExp(r'\d'), '0'), label),
  ]);
}
