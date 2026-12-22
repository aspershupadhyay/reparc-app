import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/chalk.dart';
import '../../core/widgets.dart';
import '../../data/providers.dart';
import '../../health/health_service.dart';
import '../analytics/connect.dart';
import '../workout/lock_alerts.dart';
import 'motion.dart';
import 'questions.dart';

/// Every health type the app reads. Writing is asked for later, in Me.
final healthReads = [
  for (final f in HealthFeature.values)
    if (!f.writes) f,
];

/// What this phone can still allow. A row the phone cannot answer is not
/// shown.
typedef AccessNeeds = ({bool health, bool alerts});

/// Looks once, before the page opens, so it never jumps.
final accessNeedsProvider = FutureProvider.autoDispose<AccessNeeds>((ref) async {
  final health = ref.read(healthSourceProvider), alerts = ref.read(lockAlertsProvider);
  final (h, a) = await (health.availability(), alerts.allowed()).wait;
  return (health: h != HealthAvailability.unsupported, alerts: !a);
});

/// The one page that asks for access, after the questions. Nothing opens by
/// itself: a tap on a row opens the phone's own question for it, once.
class AccessPage extends ConsumerStatefulWidget {
  const AccessPage(this.needs, {super.key});
  final AccessNeeds needs;

  @override
  ConsumerState<AccessPage> createState() => _AccessPageState();
}

class _AccessPageState extends ConsumerState<AccessPage> {
  bool _alerts = false, _alertsAsked = false, _healthAsked = false, _busy = false;

  Future<void> _once(Future<void> Function() ask) async {
    if (_busy) return;
    unawaited(HapticFeedback.selectionClick());
    setState(() => _busy = true);
    await ask();
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _health(bool on) => _once(() async {
    if (on) {
      final repo = ref.read(settingsRepoProvider);
      for (final f in healthReads) {
        await repo.setHealth(f.name, false);
      }
      return;
    }
    await connectHealth(context, ref, healthReads, quiet: true);
    _healthAsked = true;
  });

  Future<void> _askAlerts() => _once(() async {
    if (_alerts) {
      showMessage(context, 'You can switch alerts off in the phone\'s settings.');
      return;
    }
    _alerts = await ref.read(lockAlertsProvider).askPermission();
    _alertsAsked = true;
  });

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(currentSettingsProvider);
    final name = ref.watch(healthSourceProvider).platformName;
    final reads = healthReads.where((f) => settings.health.contains(f.name)).length;
    final rows = [
      if (widget.needs.health)
        PickRow(
          title: 'Sleep, heart and steps',
          sub: _healthAsked && reads == 0
              ? 'Not allowed. You can turn it on later in Me.'
              : reads > 0 && reads < healthReads.length
              ? '$reads of ${healthReads.length} types allowed. The rest are in Me.'
              : 'For readiness, heart zones and your day. Read from $name, never changed.',
          on: reads > 0,
          multi: true,
          onTap: () => _health(reads > 0),
        ),
      if (widget.needs.alerts)
        PickRow(
          title: 'Alerts when a rest ends',
          sub: _alertsAsked && !_alerts
              ? 'Not allowed. You can turn it on later in the phone\'s settings.'
              : 'A sound in a workout, also with the screen locked. No other alerts.',
          on: _alerts,
          multi: true,
          onTap: _askAlerts,
        ),
    ];
    return Question(
      title: 'What may RepArc use?',
      sub: 'Pick what you want. None of it is needed.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 14),
          for (final (i, r) in rows.indexed) Arrive.row(i, child: r),
        ],
      ),
    );
  }
}
