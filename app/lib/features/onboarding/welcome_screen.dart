import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/chalk.dart';
import '../../core/icons.dart';
import '../../core/motion.dart';
import '../../core/palette.dart';
import '../../core/theme.dart';
import '../../core/tokens.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../domain/roadmap.dart';
import 'access.dart';
import 'bars.dart';
import 'motion.dart';
import 'questions.dart';
import 'ready.dart';
import 'setup.dart';

/// Setup covers the app like a sheet of its own, and slides up when it is
/// done: Home is already there under it.
class SetupPage<T> extends Page<T> {
  const SetupPage({super.key, required this.child});
  final Widget child;

  @override
  Route<T> createRoute(BuildContext context) => PageRouteBuilder<T>(
    settings: this,
    fullscreenDialog: true,
    transitionDuration: Duration.zero,
    reverseTransitionDuration: motionOf(context, const Duration(milliseconds: 620)),
    pageBuilder: (_, _, _) => child,
    transitionsBuilder: (_, v, _, child) => SlideTransition(
      position: v.drive(
        Tween(begin: const Offset(0, -1), end: Offset.zero).chain(
          CurveTween(curve: const Cubic(0.6, 0, 0.15, 1).flipped),
        ),
      ),
      child: child,
    ),
  );
}

/// First-run setup (handbook 3.15): seven questions that load a bar, one
/// page for access, and the plan. Every answer can be changed later in Me.
class WelcomeScreen extends ConsumerStatefulWidget {
  const WelcomeScreen({super.key});

  @override
  ConsumerState<WelcomeScreen> createState() => _WelcomeScreenState();
}

/// -1 is the first page, 0 to 6 the questions, then access, then the plan.
const _hello = -1, _access = 7, _ready = 8;

class _WelcomeScreenState extends ConsumerState<WelcomeScreen> {
  late final SetupAnswers _a = SetupAnswers(
    unit: ref.read(currentSettingsProvider).loadUnit == Units.lb
        ? Units.lb
        : unitForRegion(ref.read(phoneRegionProvider).value),
  );
  int _at = _hello;
  bool _back = false, _saving = false;
  ProgramPlan? _plan;
  AccessNeeds? _needs;

  @override
  void initState() {
    super.initState();
    // The region comes from the phone's radio, a moment after the start.
    unawaited(
      ref.read(phoneRegionProvider.future).then((c) {
        if (mounted && _a.weight == null && unitForRegion(c) == Units.lb) setState(() => _a.unit = Units.lb);
      }),
    );
  }

  void _go(int to) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _back = to < _at;
      _at = to;
    });
  }

  /// One answer was enough. The tick is seen first, then the plate goes on.
  void _soon() {
    final at = _at;
    if (reduceMotion(context)) return;
    Future.delayed(const Duration(milliseconds: 360), () {
      if (mounted && _at == at) _next();
    });
  }

  Future<void> _next() async {
    if (_at < 6) return _go(_at + 1);
    if (_at == _access) return _go(_ready);
    if (_saving) return;
    setState(() => _saving = true);
    final saved = await guardedWrite(context, () async {
      await saveSetup(
        _a,
        programs: ref.read(programRepoProvider),
        settings: ref.read(settingsRepoProvider),
        body: ref.read(bodyRepoProvider),
      );
      return true;
    });
    AccessNeeds? needs;
    if (saved == true && mounted) {
      try {
        needs = await ref.read(accessNeedsProvider.future);
      } catch (_) {
        // The phone gave no answer. Each feature asks again when it is used.
      }
    }
    if (!mounted) return;
    setState(() => _saving = false);
    if (saved != true) return;
    _plan = _a.plan;
    _needs = needs;
    _go(needs != null && (needs.health || needs.alerts) ? _access : _ready);
  }

  Future<void> _skip() async {
    await guardedWrite(context, () => ref.read(settingsRepoProvider).setOnboarded());
    if (mounted) _leave();
  }

  void _leave() => context.canPop() ? context.pop() : context.go('/home');

  /// The phone's own Back. The answers are saved after the last question, so
  /// from there on it only goes forward.
  void _onBack() {
    switch (_at) {
      case _hello:
        SystemNavigator.pop();
      case _access:
        _go(_ready);
      case _ready:
        _leave();
      default:
        _go(_at - 1);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Kept alive from the first page, so the answer is there in time.
    ref.listen(accessNeedsProvider, (_, _) {});
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (did, _) {
        if (!did) _onBack();
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: barsOn(context.pal),
        child: Scaffold(
          body: StepSwitcher(
            id: _at == _hello || _at == _ready ? _at : 0,
            back: _back,
            leaveBy: 60,
            leaveIn: const Duration(milliseconds: 260),
            child: switch (_at) {
              _hello => _Hello(onStart: () => _go(0), onSkip: _skip),
              _ready => ReadyPage(plan: _plan!, targets: _a.targets, note: _a.note, onDone: _leave),
              _ => _questions(context),
            },
          ),
        ),
      ),
    );
  }

  Widget _questions(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top, t = Theme.of(context).textTheme;
    final asking = _at < _access;
    final edge = sideFor(MediaQuery.sizeOf(context).width) - Space.gutter;
    return Column(
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(6 + edge, top > 12 ? top : 12, 14 + edge, 0),
          child: SizedBox(
            height: 80,
            child: Row(
              children: [
                SizedBox(
                  width: 48,
                  child: asking
                      ? IconButton(
                          tooltip: 'Back',
                          onPressed: _saving ? null : () => _go(_at - 1),
                          icon: const AppIcon(AppGlyph.back, size: 24),
                        )
                      : null,
                ),
                Expanded(
                  child: SleeveBar(
                    plates: _at,
                    label: asking ? 'Question ${_at + 1} of 7' : 'All seven plates are on',
                  ),
                ),
                SizedBox(
                  width: 52,
                  child: asking
                      ? TextButton(
                          onPressed: _saving ? null : _skip,
                          style: TextButton.styleFrom(padding: EdgeInsets.zero),
                          child: Text(
                            'Skip',
                            style: t.bodySmall,
                            textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.4),
                          ),
                        )
                      : null,
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: StepSwitcher(
            id: _at,
            back: _back,
            child: asking ? questionAt(_at, _a, changed: () => setState(() {}), answered: _soon) : AccessPage(_needs!),
          ),
        ),
        SetupFooter(
          child: FilledButton(
            onPressed: _saving || (asking && !answeredAt(_at, _a)) ? null : _next,
            child: Text(switch (_at) {
              6 => 'Build my plan',
              3 when _a.focus.isEmpty => 'Nothing extra',
              _ => 'Continue',
            }),
          ),
        ),
      ],
    );
  }
}

class _Hello extends StatelessWidget {
  const _Hello({required this.onStart, required this.onSkip});
  final VoidCallback onStart, onSkip;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme, p = context.pal;
    final side = sideFor(MediaQuery.sizeOf(context).width), pad = MediaQuery.paddingOf(context);
    return Column(
      children: [
        Expanded(
          child: LayoutBuilder(
            builder: (context, box) => EdgeFade(
              top: 0,
              bottom: 16,
              child: SingleChildScrollView(
                padding: EdgeInsets.only(top: pad.top, bottom: 16),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: math.max(0, box.maxHeight - pad.top - 16)),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: maxColumn),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const WelcomeBar(),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(Space.gutter, 38, Space.gutter, 0),
                            child: Semantics(
                              header: true,
                              child: Text(
                                'Seven questions.\nSeven plates.',
                                style: t.displaySmall!.sized(42, em: -0.032, height: 1.1),
                                // Large already: more would break the words.
                                textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.25),
                              ),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(Space.gutter, 12, Space.gutter, 0),
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 318),
                                child: Text(
                                  'Each answer loads the bar. At the end you have a training plan and food targets made for you.',
                                  style: t.bodyLarge?.copyWith(color: p.inkSoft),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(side, 0, side, pad.bottom > 28 ? pad.bottom : 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FilledButton(onPressed: onStart, child: const Text('Load the first plate')),
              const SizedBox(height: 4),
              TextButton(onPressed: onSkip, child: const Text('Skip for now')),
            ],
          ),
        ),
      ],
    );
  }
}
