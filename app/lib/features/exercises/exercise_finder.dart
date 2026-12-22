import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/chalk.dart';
import '../../core/charts.dart';
import '../../core/icons.dart';
import '../../core/motion.dart';
import '../../core/palette.dart';
import '../../core/tokens.dart';
import '../../core/widgets.dart';
import '../../data/database.dart';
import '../../data/providers.dart';
import '../../domain/analytics.dart' show PersonalRecord;
import '../../domain/plates.dart';
import '../../domain/targets.dart';
import '../workout/exercise_form.dart';
import 'body3d/clay_body.dart';
import 'catalog/model.dart';
import 'library/library.dart';
import 'muscle_map.dart';
import 'rig/anatomy.dart';

/// The person's heaviest completed set for each built-in exercise.
final bestByCatalogProvider = Provider.autoDispose<Map<String, String>>((ref) {
  final unit = ref.watch(currentSettingsProvider.select((s) => s.loadUnit));
  final out = <String, String>{};
  for (final r in ref.watch(recordsProvider).value ?? const <PersonalRecord>[]) {
    final load = r.source.set.load, id = r.source.exercise.catalogId ?? r.source.exercise.id;
    if (load == null || load <= 0) continue;
    // A lift logged in both units shows the one in use now.
    if (out.containsKey(id) && r.source.set.loadUnit != unit) continue;
    out[id] = '${plateText(load)} ${r.source.set.loadUnit ?? unit} best';
  }
  return out;
});

/// Finds an exercise three ways: tap a muscle on the 3D body, pick a body
/// area, or search. The list below always shows the answer (handbook 4.10).
///
/// A sliver, so hundreds of rows cost nothing until they are on screen.
class ExerciseFinder extends ConsumerStatefulWidget {
  const ExerciseFinder({
    super.key,
    this.area = BodyArea.chest,
    this.muscle,
    this.search = false,
    this.onPick,
    this.onPickOwn,
  });
  final BodyArea area;
  final Muscle? muscle;

  /// Opens with the search field ready, without the body.
  final bool search;

  /// Set to choose an exercise instead of opening its page. The body is left
  /// out, so the list is in reach.
  final ValueChanged<Move>? onPick;

  /// Gets the id of one of the person's own exercises.
  final ValueChanged<String>? onPickOwn;

  bool get picking => onPick != null;

  @override
  ConsumerState<ExerciseFinder> createState() => _ExerciseFinderState();
}

class _ExerciseFinderState extends ConsumerState<ExerciseFinder> {
  late BodyArea _area = widget.muscle?.area ?? widget.area;
  late Muscle? _muscle = widget.muscle;
  final _q = TextEditingController();

  /// Half turns the user asked for with the button.
  int _turns = 0;

  static bool _behind(BodyArea a) => a == BodyArea.back || a == BodyArea.glutes;

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  void _show(BodyArea a, [Muscle? m]) => setState(() {
    _area = a;
    _muscle = m;
    _q.clear();
  });

  List<Move> _found(ExerciseLibrary lib) {
    final place = ref.watch(placeProvider);
    final q = _q.text.trim();
    bool fits(Move m) => place == null || place.fits(m);
    if (q.isNotEmpty) return lib.search(q, within: lib.moves.where(fits));
    final muscles = _muscle == null ? areaMuscles[_area]! : [_muscle!];
    final picked = [
      for (final m in muscles) ...lib.essentialsFor(m).where((x) => fits(x) && muscles.contains(x.target)),
    ];
    final seen = {for (final m in picked) m.catalogId};
    final rest = [
      for (final m in lib.moves)
        if (muscles.contains(m.target) && fits(m) && seen.add(m.catalogId)) m,
    ];
    // Strength first; stretches and jumps last.
    int rank(Move m) => m.coached != null ? 0 : (m.kind == MoveKind.strength ? 1 : (m.kind == MoveKind.power ? 2 : 3));
    final ranks = {for (final m in rest) m: rank(m)};
    rest.sort((a, b) => ranks[a]! != ranks[b]! ? ranks[a]! - ranks[b]! : a.name.compareTo(b.name));
    return [...picked, ...rest];
  }

  Future<void> _new() async {
    final id = await showExerciseForm(context, initialName: _q.text.trim());
    if (id != null && mounted) widget.onPickOwn?.call(id);
  }

  Future<void> _where() async {
    final now = ref.read(placeProvider);
    final v = await showAppSheet<String>(
      context,
      (context) => SheetBody(
        title: 'Where do you train?',
        children: [
          for (final (i, (id, name, sub)) in const [
            ('any', 'Anywhere', 'Every exercise'),
            ('gym', 'At a gym', 'Bars, machines, cables and dumbbells'),
            ('home', 'At home', 'Your body and small equipment'),
          ].indexed)
            LineRow(
              title: name,
              sub: sub,
              last: i == 2,
              strong: (now?.name ?? 'any') == id,
              trail: (now?.name ?? 'any') == id ? const AppIcon(AppGlyph.check, size: 20) : null,
              onTap: () => Navigator.pop(context, id),
            ),
        ],
      ),
    );
    if (v != null) ref.read(placeProvider.notifier).set(Place.values.asNameMap()[v]);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme, p = context.pal;
    final lib = ref.watch(libraryProvider).value;
    final female = ref.watch(currentSettingsProvider.select((s) => s.profile.sex == Sex.female));
    final best = ref.watch(bestByCatalogProvider);
    final side = sideFor(MediaQuery.sizeOf(context).width);
    final q = _q.text.trim(), place = ref.watch(placeProvider);
    final moves = lib == null ? const <Move>[] : _found(lib);
    final own = [
      for (final e in ref.watch(exercisesProvider).value ?? const <Exercise>[])
        if (e.catalogId == null && (q.isEmpty || e.name.toLowerCase().contains(q.toLowerCase()))) e,
    ];
    final title = q.isNotEmpty ? null : (_muscle?.label ?? _area.short);

    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!widget.search && !widget.picking)
                Bleed(
                  by: side,
                  child: SizedBox(
                    height: 372,
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: ClayBody(
                            female: female,
                            label: 'Muscle map. Drag to turn, tap a muscle',
                            yaw: (_behind(_area) ? math.pi - 0.4 : -0.4) + _turns * math.pi,
                            cy: 0.92,
                            ch: 1.92,
                            lit: {
                              for (final m in areaMuscles[_area]!) m: _muscle == null || _muscle == m ? 1.0 : 0.22,
                            },
                            onPick: (m) => _show(m.area, m),
                          ),
                        ),
                        Positioned(
                          right: side,
                          bottom: 8,
                          child: PillButton(
                            label: 'Turn',
                            glyph: AppGlyph.turn,
                            onTap: () => setState(() => _turns++),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              if (!widget.picking) const SizedBox(height: 12),
              TextTabs<BodyArea>(
                values: BodyArea.values,
                selected: _area,
                label: (a) => a.short,
                bleed: side,
                bottom: 10,
                onChanged: _show,
              ),
              FindField(
                controller: _q,
                autofocus: widget.search,
                hint: lib == null ? 'Search exercises' : 'Search ${lib.moves.length} exercises',
                onChanged: (_) => setState(() {}),
                trailing: IconButton(
                  tooltip: 'Where do you train?',
                  onPressed: _where,
                  icon: Icon(
                    LucideIcons.slidersHorizontal,
                    size: 20,
                    color: place == null ? p.inkSoft : p.ink,
                  ),
                ),
              ),
              if (title != null)
                Padding(
                  padding: const EdgeInsets.only(top: 19, bottom: 2),
                  child: Semantics(header: true, child: Text(title, style: t.titleLarge)),
                )
              else if (moves.isEmpty && own.isEmpty && lib != null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  child: Text('Nothing matches “$q”.', style: t.bodyLarge?.copyWith(color: p.inkSoft)),
                ),
            ],
          ),
        ),
        SliverList.builder(
          itemCount: moves.length,
          itemBuilder: (context, i) {
            final m = moves[i];
            final row = LineRow(
              title: m.name,
              sub: m.equipKind.label,
              value: best[m.catalogId],
              last: i == moves.length - 1,
              trail: widget.picking ? const AppIcon(AppGlyph.plus, size: 20) : null,
              onTap: () => widget.picking ? widget.onPick!(m) : context.push(m.route),
            );
            return i < 12 ? _Rise(key: ValueKey((title, place, i)), child: row) : row;
          },
        ),
        if (!widget.picking || widget.onPickOwn != null)
          SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (own.isNotEmpty || q.isEmpty) const SectionTitle('Your own'),
                for (final (i, e) in own.indexed)
                  LineRow(
                    title: exerciseTitle(e),
                    sub: e.equipment,
                    value: best[e.id],
                    last: i == own.length - 1,
                    trail: widget.picking ? const AppIcon(AppGlyph.plus, size: 20) : null,
                    onTap: () => widget.picking ? widget.onPickOwn!(e.id) : context.push('/workout/exercise/${e.id}'),
                  ),
                const SizedBox(height: 14),
                Align(
                  alignment: Alignment.centerLeft,
                  child: QuietButton(label: q.isEmpty ? 'New exercise' : 'New: $q', glyph: AppGlyph.plus, onTap: _new),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Lifts a row in when the list changes: 8 px in 260 ms.
class _Rise extends StatefulWidget {
  const _Rise({super.key, required this.child});
  final Widget child;

  @override
  State<_Rise> createState() => _RiseState();
}

class _RiseState extends State<_Rise> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 260));
  bool _on = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_on) return;
    _on = true;
    reduceMotion(context) ? _c.value = 1 : _c.forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    child: widget.child,
    builder: (_, child) {
      final v = Motion.glide.transform(_c.value);
      return Opacity(
        opacity: v,
        child: Transform.translate(offset: Offset(0, 8 * (1 - v)), child: child),
      );
    },
  );
}

/// The finder on its own page, for a link to one area or muscle.
class ExercisesPage extends StatelessWidget {
  const ExercisesPage({super.key, this.area = BodyArea.chest, this.muscle, this.search = false});
  final BodyArea area;
  final Muscle? muscle;
  final bool search;

  @override
  Widget build(BuildContext context) => AppPage(
    title: 'Exercises',
    back: true,
    slivers: [ExerciseFinder(area: area, muscle: muscle, search: search)],
  );
}
