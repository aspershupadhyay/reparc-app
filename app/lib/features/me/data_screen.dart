import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/chalk.dart';
import '../../core/clock.dart';
import '../../core/dates.dart';
import '../../core/palette.dart';
import '../../core/tokens.dart';
import '../../core/widgets.dart';
import '../../data/providers.dart';
import 'app_updates_screen.dart';

/// Export and delete local records (handbook 7.6).
class DataScreen extends ConsumerStatefulWidget {
  const DataScreen({super.key});

  @override
  ConsumerState<DataScreen> createState() => _DataScreenState();
}

class _DataScreenState extends ConsumerState<DataScreen> {
  bool _busy = false;

  Future<void> _export() async {
    setState(() => _busy = true);
    try {
      final info = await ref.read(packageInfoProvider.future);
      final json = await ref.read(dataControlsProvider).exportJson(appVersion: '${info.version}+${info.buildNumber}');
      final dir = await getTemporaryDirectory();
      final day = dayKey(ref.read(clockProvider)());
      final file = File('${dir.path}/reparc-export-$day.json');
      await file.writeAsString(json, flush: true);
      if (!mounted) return;
      final box = context.findRenderObject() as RenderBox?;
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'application/json')],
          subject: 'RepArc export $day',
          sharePositionOrigin: box == null ? null : box.localToGlobal(Offset.zero) & box.size,
        ),
      );
    } catch (_) {
      if (mounted) showMessage(context, 'Export failed. Your records are not changed. Try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteAll() async {
    final first = await confirmAction(
      context,
      title: 'Delete all records?',
      body:
          'This deletes every workout, plan, exercise, meal, food, and setting on this phone. '
          'RepArc has no other copy. Export first if you want to keep them.',
      confirmLabel: 'Continue',
      destructive: true,
    );
    if (!first || !mounted) return;
    final typed = await promptText(
      context,
      title: 'Type DELETE to confirm',
      label: 'Type DELETE',
      confirmLabel: 'Delete all',
    );
    if (!mounted) return;
    if (typed?.trim() != 'DELETE') {
      if (typed != null) showMessage(context, 'Nothing deleted. The text did not match.');
      return;
    }
    await guardedWrite(context, () => ref.read(dataControlsProvider).deleteAll(), success: 'All records deleted.');
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final p = context.pal;
    Widget text(String s) => Text(s, style: t.bodyLarge?.copyWith(color: p.inkSoft));
    return AppPage(
      title: 'Export or delete',
      back: true,
      children: [
        const PageTitle('Export or delete'),
        const SectionTitle('Export a copy', top: Space.xl),
        text(
          'One JSON file with all your records, units, times, and sources. It is not encrypted: '
          'anyone who gets it can read your records.',
        ),
        const SizedBox(height: Space.l),
        FilledButton(onPressed: _busy ? null : _export, child: Text(_busy ? 'Preparing export' : 'Export my records')),
        const SizedBox(height: Space.s),
        // One link instead of a second explanation (platform design audit,
        // 2026-11-09).
        LineRow(
          title: 'Encrypted backup file',
          chevron: true,
          last: true,
          onTap: () => context.push('/me/backup'),
        ),
        const SectionTitle('Delete everything'),
        text(
          'Removes every record from this phone. You cannot undo this. '
          'Copies you exported earlier are not affected.',
        ),
        const SizedBox(height: Space.l),
        // Red words on the quiet button: it is a choice, never the main one.
        OutlinedButton(
          onPressed: _busy ? null : _deleteAll,
          style: OutlinedButton.styleFrom(foregroundColor: p.error, minimumSize: const Size(minTarget, 56)),
          child: const Text('Delete all records'),
        ),
      ],
    );
  }
}
