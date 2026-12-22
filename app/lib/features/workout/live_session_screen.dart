import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/chalk.dart';
import '../../core/clock.dart';
import '../../core/flood.dart';
import '../../core/palette.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../data/workout_repository.dart';
import '../exercises/exercise_page.dart' show showHowTo;
import '../home/home_screen.dart' show freshWorkoutProvider;
import 'exercise_picker.dart';
import 'guide_controller.dart';
import 'live_clock.dart';
import 'live_end.dart';
import 'live_list.dart';
import 'live_set.dart';
import 'live_stage.dart';
import 'plate_sheet.dart';
import 'set_dock.dart';

/// The live workout, full screen (handbook 3.4 and 4.15). Black while you
/// lift, light while you rest; the new colour floods out from the button.
///
/// Leaving this screen does not end the workout. The tab bar shows a bar
/// that comes back here.
class LiveSessionScreen extends ConsumerStatefulWidget {
  const LiveSessionScreen({super.key, required this.id});
  final String id;

  @override
  ConsumerState<LiveSessionScreen> createState() => _LiveSessionScreenState();
}

final _looks = <Palette, ThemeData>{};
ThemeData _look(Palette p) => _looks[p] ??= buildTheme(p);

class _LiveSessionScreenState extends ConsumerState<LiveSessionScreen> {
  final _main = GlobalKey(), _stage = GlobalKey(), _title = GlobalKey(), _dock = GlobalKey();
  final _scroll = ScrollController();
  Timer? _timer;

  /// Shown while the workout is being saved, and after it.
  SessionDetail? _held;
  bool _ended = false;
  bool _resting = false;
  String? _exercise;

  @override
  void initState() {
    super.initState();
    // With the guide off a rest ends by the clock alone.
    _timer = Timer.periodic(const Duration(milliseconds: 500), (_) {
      final d = ref.read(sessionProvider(widget.id)).value;
      if (d != null && _restNow(d) != _resting) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  WorkoutRepository get _repo => ref.read(workoutRepoProvider);
  GuideController get _guide => ref.read(guideProvider.notifier);
  LiveDraftController get _draft => ref.read(liveDraftProvider.notifier);

  bool _restNow(SessionDetail d) => isResting(
    d,
    ref.read(guideProvider),
    guided: ref.read(currentSettingsProvider).guideOn,
    now: ref.read(clockProvider)().toUtc(),
  );

  /// Where a new colour starts: the button that was tapped, else the clock.
  Offset _from(Size size) {
    if (_ended) return Offset(size.width / 2, size.height - 60);
    final box = (LastTouch.recent == null ? _stage : _main).currentContext?.findRenderObject();
    return box is RenderBox && box.hasSize ? box.localToGlobal(box.size.center(Offset.zero)) : size.center(Offset.zero);
  }

  void _leave() => context.canPop() ? context.pop() : context.go('/home');

  @override
  Widget build(BuildContext context) {
    final value = ref.watch(sessionProvider(widget.id));
    ref
      ..watch(guideProvider)
      ..watch(currentSettingsProvider);
    final d = _held ?? value.value;
    if (_ended) {
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (popped, _) => popped ? null : context.go('/home'),
        child: Flood(
          id: 'end',
          from: _from,
          child: LiveEnd(id: widget.id, onHome: () => context.go('/home')),
        ),
      );
    }
    if (d == null) {
      return value.isLoading ? const ColoredBox(color: Colors.black) : const _Gone('This workout was deleted');
    }
    if (_held == null && !d.session.status.isLive) return _Gone('This workout is saved', id: widget.id);
    _resting = _restNow(d);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final look = !_resting
        ? Palette.work
        : dark
        ? Palette.restDark
        : Palette.light;
    return PopScope(
      canPop: _held == null,
      child: Flood(
        id: _resting,
        from: _from,
        child: AnnotatedRegion(
          value: barsOn(look),
          child: Theme(
            data: _look(look),
            child: Builder(builder: (context) => _live(context, d)),
          ),
        ),
      ),
    );
  }

  Widget _live(BuildContext context, SessionDetail d) {
    final focus = focusSet(d, ref.watch(guideProvider), ref.watch(liveDraftProvider));
    // Every set is done: the last one stays on the bar.
    final last = focus ?? lastDoneSet(d);
    final live = last == null ? null : watchLiveSet(ref, last);
    final settings = ref.watch(currentSettingsProvider);
    if (_exercise != live?.view.item.id) {
      _exercise = live?.view.item.id;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) _scroll.jumpTo(0);
      });
    }
    final media = MediaQuery.of(context);
    final stageHeight = LiveStage.heightFor(media.size.height - media.padding.vertical);
    final onKit = live == null
        ? null
        : live.kind.hasPlates
        ? () => showPlates(this.context, live)
        : () => _howTo(live.view);
    final stage = LiveStage(key: _stage, detail: d, live: live, onTap: onKit);
    final title = LiveTitle(
      key: _title,
      name: live?.view.exercise.name ?? 'Add an exercise to start',
      line: live == null ? null : kitLine(live, settings),
      onTap: onKit,
    );
    final ledger = LiveLedger(
      detail: d,
      current: live?.view,
      focus: focus?.$2,
      actions: LiveActions(
        howTo: _howTo,
        swap: _swap,
        addSet: (e) => _write(() => _repo.addSetLike(e.item.id)),
        skip: _skip,
        goTo: (e) => _goTo(d, e),
        addExercise: () => _add(d),
        finish: () => _early(d),
      ),
    );
    final text = media.textScaler.scale(10) / 10;
    final head = LiveHead(detail: d, onLeave: _leave);
    final dock = SetDock(
      key: _dock,
      mainKey: _main,
      detail: d,
      live: focus == null ? null : live,
      resting: _resting,
      onFinish: () => _finish(d),
      onAddExercise: () => _add(d),
    );
    Widget page(double height) {
      // On its side, over the keyboard, there is no room for a fixed part.
      if (height < 330 * math.max(1, text * 0.9)) {
        return SingleChildScrollView(
          controller: _scroll,
          child: Column(
            children: [
              head,
              stage,
              title,
              const SizedBox(height: 10),
              dock,
              Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), child: ledger),
            ],
          ),
        );
      }
      return Column(
        children: [
          head,
          Expanded(
            child: LayoutBuilder(
              // The bar and the name stay while the sets scroll. On a small
              // screen or with large text all of it scrolls.
              builder: (context, box) => box.maxHeight < stageHeight + 80 * text + 110
                  ? SingleChildScrollView(
                      controller: _scroll,
                      child: Column(
                        children: [
                          stage,
                          title,
                          Padding(padding: const EdgeInsets.fromLTRB(20, 8, 20, 12), child: ledger),
                        ],
                      ),
                    )
                  : Column(
                      children: [
                        stage,
                        title,
                        Expanded(
                          child: EdgeFade(
                            child: SingleChildScrollView(
                              controller: _scroll,
                              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                              child: ledger,
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
          ),
          dock,
        ],
      );
    }

    return Scaffold(
      body: Padding(
        padding: EdgeInsets.only(top: media.padding.top),
        child: LayoutBuilder(builder: (context, box) => page(box.maxHeight)),
      ),
    );
  }

  Future<T?> _write<T>(Future<T> Function() f) => guardedWrite(context, f);

  void _howTo(SessionExerciseView e) => showHowTo(context, name: e.exercise.name, catalogId: e.exercise.catalogId);

  Future<void> _swap(SessionExerciseView e) async {
    final id = await swapExercise(context, ref, e.exercise.catalogId);
    if (id == null || !mounted) return;
    _draft.drop();
    await _write(() async {
      await _repo.swapSessionExercise(e.item.id, id);
      await _guide.orderChanged();
    });
  }

  Future<void> _skip(SessionExerciseView e) async {
    _draft.drop();
    await _write(() async {
      await _repo.setSkipped(e.item.id, true);
      await _guide.orderChanged();
    });
    if (!mounted) return;
    showMessage(
      context,
      '${e.exercise.name} skipped',
      actionLabel: 'Undo',
      onAction: () => _write(() async {
        await _repo.setSkipped(e.item.id, false);
        await _guide.orderChanged();
      }),
    );
  }

  /// Does another exercise now, or opens a finished one to correct it.
  Future<void> _goTo(SessionDetail d, SessionExerciseView e) async {
    if (e.sets.isNotEmpty && e.completedSets == e.sets.length) {
      if (!isWarmupMove(e)) _draft.edit(e.sets.firstWhere((s) => s.setType != SetType.warmup).id);
      return;
    }
    if (ref.read(liveDraftProvider).editId != null) _draft.close('');
    unawaited(HapticFeedback.selectionClick());
    await _write(() async {
      await _repo.doNext(d.session.id, e.item.id);
      await _guide.orderChanged();
    });
  }

  Future<void> _add(SessionDetail d) async {
    final id = await pickExercise(context);
    if (id == null || !mounted) return;
    await _write(() => _repo.addExerciseWithSets(d.session.id, id));
  }

  /// Saves the workout and shows what changed.
  Future<void> _finish(SessionDetail d) async {
    setState(() => _held = d);
    try {
      await _repo.end(d.session.id, finished: true);
    } catch (_) {
      if (mounted) setState(() => _held = null);
      rethrow;
    }
    await _guide.stop();
    if (ref.read(currentSettingsProvider).guideOn) _guide.workoutSaved();
    // The end screen names a new best at once, not a moment later.
    try {
      await Future.wait([
        for (final e in d.exercises) ref.read(exerciseHistoryProvider(e.exercise.id).future),
      ]).timeout(const Duration(seconds: 2));
    } catch (_) {
      // It fills in when the history arrives.
    }
    if (!mounted) return;
    ref.read(freshWorkoutProvider.notifier).saved(d.session.id);
    unawaited(HapticFeedback.heavyImpact());
    setState(() => _ended = true);
  }

  Future<void> _early(SessionDetail d) async {
    final n = d.completedSets;
    final total = d.exercises.fold(0, (a, e) => a + (e.item.skipped ? e.completedSets : e.sets.length));
    final choice = await showAppSheet<String>(
      context,
      (context) => SheetBody(
        title: n > 0 ? 'Finish with $n of $total sets?' : 'Leave this workout?',
        children: [
          Text(
            n > 0 ? 'The sets you did are saved.' : 'No set is done yet, so nothing is saved.',
            style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: context.pal.inkSoft),
          ),
          const SizedBox(height: 20),
          if (n > 0) ...[
            FilledButton(onPressed: () => Navigator.pop(context, 'save'), child: const Text('Finish and save')),
            const SizedBox(height: 10),
            QuietButton(
              label: 'Throw it away',
              height: 52,
              expand: true,
              onTap: () => Navigator.pop(context, 'drop'),
            ),
          ] else
            FilledButton(onPressed: () => Navigator.pop(context, 'drop'), child: const Text('Leave')),
        ],
      ),
    );
    if (choice == null || !mounted) return;
    if (choice == 'save') {
      await _write(() => _finish(d));
      return;
    }
    // Nothing logged means nothing to lose: no second question.
    final sure =
        n == 0 ||
        await confirmAction(
          context,
          title: 'Throw this workout away?',
          body: 'This deletes the $n set${n == 1 ? '' : 's'} you did. You cannot undo this.',
          confirmLabel: 'Delete',
          destructive: true,
        );
    if (!sure || !mounted) return;
    setState(() => _held = d);
    final done = await _write(() async {
      await _repo.deleteSession(d.session.id);
      await _guide.stop();
      return true;
    });
    if (!mounted) return;
    if (done != true) return setState(() => _held = null);
    context.canPop() ? context.pop() : context.go('/home');
  }
}

/// The workout is not running any more.
class _Gone extends StatelessWidget {
  const _Gone(this.message, {this.id});
  final String message;
  final String? id;

  @override
  Widget build(BuildContext context) => AppPage(
    title: 'Workout',
    back: true,
    onBack: () => context.canPop() ? context.pop() : context.go('/workout'),
    children: [
      PageTitle(message),
      const SizedBox(height: 24),
      FilledButton(
        onPressed: () => context.go(id == null ? '/workout' : '/workout/session/$id'),
        child: Text(id == null ? 'Go to Workout' : 'See the workout'),
      ),
    ],
  );
}
