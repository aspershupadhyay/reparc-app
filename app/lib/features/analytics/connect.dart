import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/chalk.dart';
import '../../core/tokens.dart';
import '../../core/widgets.dart';
import '../../data/providers.dart';
import '../../health/health_service.dart';
import '../me/health_screen.dart' show healthTodayProvider;

/// Asks the phone for [features] with one system sheet, and switches on what
/// was allowed. Returns the types that are on now. [quiet] leaves a refusal
/// to the page, for a page that says it itself.
Future<Set<HealthFeature>> connectHealth(
  BuildContext context,
  WidgetRef ref,
  List<HealthFeature> features, {
  bool quiet = false,
}) async {
  final health = ref.read(healthSourceProvider), repo = ref.read(settingsRepoProvider);
  try {
    if (await health.availability() == HealthAvailability.needsInstall) {
      if (!context.mounted) return const {};
      showMessage(
        context,
        'Android needs the ${health.platformName} app first.',
        actionLabel: 'Install',
        onAction: health.install,
      );
      return const {};
    }
    final granted = await health.requestAll(features);
    for (final f in granted) {
      await repo.setHealth(f.name, true);
    }
    ref.invalidate(healthTodayProvider);
    if (granted.isEmpty && !quiet && context.mounted) {
      showMessage(context, 'Nothing was allowed. You can change this in ${health.platformName}.');
    }
    return granted.toSet();
  } catch (_) {
    if (context.mounted) showMessage(context, '${health.platformName} could not open. Try again.');
    return const {};
  }
}

/// Where the values go, in one sentence. Only steps, distance, energy, and
/// weight can reach an AI app, and only one the user connected.
String sharedWithAi(List<HealthFeature> features) => !features.any((f) => f.aiReadable)
    ? 'It never leaves this phone.'
    : 'It stays on this phone, unless you connect an AI app and share it.';

/// The place for data that is not connected yet. It asks here, in the view
/// that needs it, and says what the person gets.
class ConnectBlock extends ConsumerStatefulWidget {
  const ConnectBlock({super.key, required this.features, required this.title, this.body, this.first = false});
  final List<HealthFeature> features;
  final String title;
  final String? body;

  /// The view has nothing else to show, so this is its main content.
  final bool first;

  @override
  ConsumerState<ConnectBlock> createState() => _ConnectBlockState();
}

class _ConnectBlockState extends ConsumerState<ConnectBlock> {
  bool _busy = false;

  Future<void> _connect() async {
    setState(() => _busy = true);
    await connectHealth(context, ref, widget.features);
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final name = ref.watch(healthSourceProvider).platformName;
    final what = [for (final f in widget.features) f.label.toLowerCase()].join(', ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(widget.title, sub: widget.body, top: widget.first ? 0 : Space.section, bottom: Space.l),
        widget.first
            ? FilledButton(onPressed: _busy ? null : _connect, child: Text('Connect $name'))
            : OutlinedButton(onPressed: _busy ? null : _connect, child: Text('Connect $name')),
        const SizedBox(height: Space.s),
        Text('Reads $what. ${sharedWithAi(widget.features)}', style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}
