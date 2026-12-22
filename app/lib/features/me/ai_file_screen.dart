import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/chalk.dart';
import '../../core/clock.dart';
import '../../core/dates.dart';
import '../../core/format.dart';
import '../../core/palette.dart';
import '../../core/tokens.dart';
import '../../core/widgets.dart';
import '../../data/data_controls.dart';
import '../../data/meal_repository.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../mcp/reparc_tools.dart';
import '../meal/meal_style.dart';
import 'app_updates_screen.dart';

/// Me → AI connections → Share a file (handbook 10.10).
///
/// RepArc has no background AI access. The user chooses what to share,
/// makes an export, and gives it to an AI app: either through the local MCP
/// server (tool/mcp/server.dart) or by attaching the file to a chat. Plans
/// an AI writes come back through Import, with a preview and approval.
class AiFileScreen extends ConsumerStatefulWidget {
  const AiFileScreen({super.key});

  @override
  ConsumerState<AiFileScreen> createState() => _AiFileScreenState();
}

class _AiFileScreenState extends ConsumerState<AiFileScreen> {
  // Routes show where the user lives and trains, so they start off.
  final _scopes = {...DataControls.allScopes}..remove('activity');
  bool _busy = false;

  Future<void> _export() async {
    setState(() => _busy = true);
    try {
      final info = await ref.read(packageInfoProvider.future);
      final json = await ref
          .read(dataControlsProvider)
          .exportJson(appVersion: '${info.version}+${info.buildNumber}', scopes: _scopes);
      final dir = await getTemporaryDirectory();
      final day = dayKey(ref.read(clockProvider)());
      final file = File('${dir.path}/reparc-ai-export-$day.json');
      await file.writeAsString(json, flush: true);
      if (!mounted) return;
      final box = context.findRenderObject() as RenderBox?;
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'application/json')],
          subject: 'RepArc data for AI ($day)',
          sharePositionOrigin: box == null ? null : box.localToGlobal(Offset.zero) & box.size,
        ),
      );
    } catch (_) {
      if (mounted) showMessage(context, 'Export failed. Nothing was shared. Try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _copy(String text, String what) {
    Clipboard.setData(ClipboardData(text: text));
    showMessage(context, '$what copied.');
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final t = Theme.of(context).textTheme;
    const config =
        '{\n  "mcpServers": {\n    "reparc": {\n      "command": "/path/to/reparc-mcp",\n'
        '      "args": ["/path/to/reparc-ai-export.json"]\n    }\n  }\n}';
    final roadmapPrompt =
        'Write a training plan for me in this exact JSON format, and nothing else. '
        'Start every day with warm-up items.\n\n'
        '${const JsonEncoder.withIndent(' ').convert(importFormats['roadmap'])}';
    final mealPrompt =
        'Write one day of meals for me in this exact JSON format, and nothing else. Use values per 100 g from '
        'a food database and name the source. Leave out values you do not know.\n\n'
        '${const JsonEncoder.withIndent(' ').convert(importFormats['mealPlan'])}';
    final tall = OutlinedButton.styleFrom(minimumSize: const Size(minTarget, 56));
    Text soft(String s) => Text(s, style: t.bodyLarge?.copyWith(color: p.inkSoft));
    Widget scope(String key, String title, String body, {bool last = false}) => SwitchRow(
      title: title,
      sub: body,
      value: _scopes.contains(key),
      onChanged: (v) => setState(() => v ? _scopes.add(key) : _scopes.remove(key)),
      last: last,
    );
    return AppPage(
      title: 'Share a file or import a plan',
      back: true,
      children: [
        const PageTitle(
          'Share a file or import a plan',
          sub: 'No live connection. RepArc sends nothing by itself.',
        ),
        const SectionTitle('1. Choose what to share', top: Space.xl),
        scope('workout', 'Workouts', 'Sessions, sets, exercises, and your roadmap'),
        scope('meal', 'Meals', 'Foods, amounts, and nutrients'),
        scope('body', 'Body and goals', 'Profile, targets, weight, and daily check-ins'),
        scope(
          'activity',
          'Runs, walks, and rides',
          'GPS routes: where you went. Off unless you turn it on',
          last: true,
        ),
        const SectionTitle('2. Make the file', bottom: 6),
        soft('The AI app and its provider will receive what is in the file. Check their privacy terms.'),
        const SizedBox(height: Space.l),
        FilledButton(
          onPressed: _busy || _scopes.isEmpty ? null : _export,
          child: Text(_busy ? 'Preparing' : 'Export for AI'),
        ),
        const SectionTitle('3. Give it to an AI app', bottom: 6),
        soft('Attach the export file to a chat in any AI app and ask your question.'),
        const SizedBox(height: Space.l),
        Text('With MCP (Claude Desktop, and other MCP apps)', style: t.titleMedium),
        const SizedBox(height: Space.xs),
        Text(
          'Build the RepArc MCP server once on your computer: in the project\'s app folder, run\n'
          'dart compile exe tool/mcp/server.dart -o reparc-mcp\n'
          'Then add it to your AI app\'s MCP settings with the path to your export file:',
          style: t.bodySmall,
        ),
        const SizedBox(height: Space.m),
        SelectableText(
          config,
          style: t.bodySmall?.copyWith(fontFamily: 'monospace', color: p.ink),
        ),
        const SizedBox(height: Space.l),
        OutlinedButton(
          style: tall,
          onPressed: () => _copy(config, 'Settings'),
          child: const Text('Copy settings'),
        ),
        const SectionTitle('Ask AI for a plan', bottom: 6),
        soft(
          'Copy a prompt that tells the AI the exact format RepArc can import. Paste the answer back with '
          'Import a plan.',
        ),
        LineRow(title: 'Plan prompt', value: 'Copy', onTap: () => _copy(roadmapPrompt, 'Plan prompt')),
        LineRow(
          title: 'Meal plan prompt',
          value: 'Copy',
          last: true,
          onTap: () => _copy(mealPrompt, 'Meal plan prompt'),
        ),
        const SizedBox(height: Space.l),
        OutlinedButton(
          style: tall,
          onPressed: () => showAppSheet<void>(context, (_) => const _ImportSheet()),
          child: const Text('Import a plan'),
        ),
        const SectionTitle(
          'What an AI can read',
          sub:
              'The tools only read. An AI cannot change a record, and its plans are saved only after you see a '
              'preview and approve it. Remove access by deleting the file.',
        ),
        for (final (i, tool) in reparcTools.indexed)
          LineRow(
            title: _sentence(tool.name.replaceAll('_', ' ')),
            // The first sentence. The rest is written for the AI.
            sub: tool.description.split('. ').first,
            last: i == reparcTools.length - 1,
          ),
      ],
    );
  }
}

String _sentence(String s) => s[0].toUpperCase() + s.substring(1);

/// Paste a plan, check it, preview it, then approve.
class _ImportSheet extends ConsumerStatefulWidget {
  const _ImportSheet();

  @override
  ConsumerState<_ImportSheet> createState() => _ImportSheetState();
}

class _ImportSheetState extends ConsumerState<_ImportSheet> {
  final _text = TextEditingController();
  List<String> _problems = const [];
  Map<String, Object?>? _plan;
  bool _saving = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _check() {
    var raw = _text.text.trim();
    // AI answers often wrap JSON in a code fence.
    final fence = RegExp(r'```(?:json)?\s*([\s\S]*?)```').firstMatch(raw);
    if (fence != null) raw = fence.group(1)!.trim();
    Object? json;
    try {
      json = jsonDecode(raw);
    } catch (_) {
      setState(() {
        _plan = null;
        _problems = ['This is not valid JSON. Copy the whole answer from the AI.'];
      });
      return;
    }
    final kind = json is Map ? json['kind'] : null;
    final problems = switch (kind) {
      'reparc-roadmap' => roadmapProblems(json),
      'reparc-meal-plan' => mealPlanProblems(json),
      _ => ['kind must be "reparc-roadmap" or "reparc-meal-plan".'],
    };
    setState(() {
      _problems = problems;
      _plan = problems.isEmpty ? (json! as Map).cast<String, Object?>() : null;
    });
  }

  Future<void> _approve() async {
    final plan = _plan!;
    setState(() => _saving = true);
    bool? ok;
    if (plan['kind'] == 'reparc-roadmap') {
      ok = await guardedWrite(context, () async {
        // Saved, not followed. The user follows it from the plan page (handbook 4.12).
        await ref.read(programRepoProvider).create(roadmapFromProposal(plan), name: 'Plan from AI');
        return true;
      }, success: 'Plan saved. Find it in Workout → Plan, and tap Follow to use it.');
    } else {
      final repo = ref.read(mealRepoProvider);
      final slots = await repo.allSlots();
      if (!mounted) return;
      final day = plan['day'] is String && _validDay(plan['day']! as String)
          ? plan['day']! as String
          : dayKey(dayOf(ref.read(clockProvider)()));
      String slotFor(String kind) => slots.firstWhere((s) => slotKind(s) == kind, orElse: () => slots.first).id;
      ok = await guardedWrite(context, () async {
        for (final m in (plan['meals']! as List).cast<Map<Object?, Object?>>()) {
          for (final f in (m['foods']! as List).cast<Map<Object?, Object?>>()) {
            final per = (f['per100g']! as Map).cast<String, Object?>();
            double? v(String k) => (per[k] as num?)?.toDouble();
            await repo.addEntry(
              day: day,
              slotId: slotFor(m['slot']! as String),
              food: FoodValues(
                name: f['name']! as String,
                servingAmount: 100,
                servingUnit: 'g',
                energyKcal: v('kcal'),
                proteinG: v('protein'),
                carbsG: v('carbs'),
                fatG: v('fat'),
                fiberG: v('fiber'),
                sugarG: v('sugar'),
                sodiumMg: v('sodium'),
                isEstimate: true,
                source: 'AI suggestion${f['source'] is String ? ': ${f['source']}' : ''}',
                note: m['name'] as String?,
              ),
              amount: (f['grams']! as num).toDouble(),
              amountUnit: 'g',
              status: MealStatus.planned,
            );
          }
        }
        return true;
      }, success: 'Added to $day as planned. Values are marked as estimates.');
    }
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok == true) Navigator.pop(context);
  }

  static bool _validDay(String s) {
    try {
      parseDayKey(s);
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final t = Theme.of(context).textTheme;
    final plan = _plan;

    Widget part(String title, List<String> lines) => Padding(
      padding: const EdgeInsets.only(top: Space.m),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: t.titleMedium),
          for (final l in lines) Text(l, style: t.bodySmall),
        ],
      ),
    );

    return SheetBody(
      title: 'Import a plan',
      children: [
        Text('Paste the JSON an AI wrote. Nothing is saved until you approve.', style: t.bodySmall),
        const SizedBox(height: Space.m),
        TextField(
          controller: _text,
          minLines: 4,
          maxLines: 10,
          decoration: const InputDecoration(labelText: 'Plan JSON', alignLabelWithHint: true),
          onChanged: (_) => setState(() => _plan = null),
        ),
        const SizedBox(height: Space.m),
        OutlinedButton(
          style: OutlinedButton.styleFrom(minimumSize: const Size(minTarget, 56)),
          onPressed: _check,
          child: const Text('Check'),
        ),
        for (final pr in _problems)
          Padding(
            padding: const EdgeInsets.only(top: Space.s),
            child: StatusLine(icon: LucideIcons.circleAlert, text: pr, color: p.error),
          ),
        if (plan != null) ...[
          const SectionTitle('Preview', top: Space.xl),
          if (plan['kind'] == 'reparc-roadmap')
            for (final d in roadmapFromProposal(plan).days)
              part(d.name, [for (final it in d.items) '${it.kind.label}: ${it.name}  ${it.target}'])
          else
            for (final m in (plan['meals']! as List).cast<Map<Object?, Object?>>())
              part('${m['slot']}: ${m['name'] ?? ''}', [
                for (final f in (m['foods']! as List).cast<Map<Object?, Object?>>())
                  '${f['name']} · ${fmtNum(f['grams'] as num?)} g',
              ]),
          const SizedBox(height: Space.l),
          FilledButton(
            onPressed: _saving ? null : _approve,
            child: Text(
              plan['kind'] == 'reparc-roadmap' ? 'Approve and save this plan' : 'Approve and add as planned',
            ),
          ),
        ],
      ],
    );
  }
}
