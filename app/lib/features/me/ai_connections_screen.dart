import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../ai/ai_controller.dart';
import '../../ai/gateway_client.dart';
import '../../core/chalk.dart';
import '../../core/palette.dart';
import '../../core/tokens.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../data/settings_repository.dart';

/// Me → AI connections (handbook 10.3, D-018, D-019).
///
/// Two ways in, both off until the user turns one on:
/// - On this Wi-Fi: an MCP server on the phone for AI apps on the same network.
/// - Online: the user's own gateway on Vercel, for AI apps anywhere.
/// The user chooses each data category. AI changes arrive as proposals.
class AiConnectionsScreen extends ConsumerStatefulWidget {
  const AiConnectionsScreen({super.key});

  @override
  ConsumerState<AiConnectionsScreen> createState() => _AiConnectionsScreenState();
}

class _AiConnectionsScreenState extends ConsumerState<AiConnectionsScreen> {
  GatewayState? _gateway;
  String? _gatewayError;
  Timer? _refresh;

  @override
  void initState() {
    super.initState();
    unawaited(_loadGateway());
    // Sign-in requests appear while the user waits on this screen.
    _refresh = Timer.periodic(const Duration(seconds: 4), (_) => _loadGateway());
  }

  @override
  void dispose() {
    _refresh?.cancel();
    super.dispose();
  }

  Future<void> _loadGateway() async {
    final api = await ref.read(aiControllerProvider.notifier).api();
    if (api == null) return;
    try {
      final s = await api.state();
      if (mounted) setState(() => (_gateway = s, _gatewayError = null));
    } on GatewayException catch (e) {
      if (mounted) setState(() => _gatewayError = e.message);
    }
  }

  Future<void> _copy(String text, String what) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) showMessage(context, '$what copied.');
  }

  Future<Duration?> _pickDuration(String title) => showAppSheet<Duration>(
    context,
    (context) => _DurationSheet(title: title),
  );

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final ai = ref.watch(aiControllerProvider);
    final settings = ref.watch(currentSettingsProvider);
    final contract = ref.watch(toolContractProvider).value;
    final pending = ref.watch(pendingProposalsProvider).value ?? const [];

    return AppPage(
      title: 'AI connections',
      back: true,
      children: [
        const PageTitle(
          'AI connections',
          sub: 'Off until you turn one on. An AI app gets only the data you switch on.',
        ),
        if (pending.isNotEmpty) ...[
          const SectionTitle('Waiting for your review', top: Space.xl),
          for (final pr in pending)
            LineRow(
              title: pr.kind == ProposalKind.workoutPlan
                  ? 'Workout plan from ${pr.client}'
                  : 'Meal plan from ${pr.client}',
              sub: pr.summary.length > 120 ? '${pr.summary.substring(0, 117)}…' : pr.summary,
              strong: true,
              chevron: true,
              last: pr == pending.last,
              onTap: () => context.push('/me/ai/proposal/${pr.id}'),
            ),
        ],
        SectionTitle('What the AI may use', top: pending.isEmpty ? Space.xl : Space.section),
        for (final scope in aiScopeNames)
          SwitchRow(
            title: _scopeTitle(scope),
            sub: _scopeHint(scope) ?? contract?.scopes[scope] ?? '',
            value: settings.aiScopes.contains(scope),
            onChanged: (v) => ref.read(settingsRepoProvider).setAiScope(scope, v),
            last: scope == aiScopeNames.last,
          ),
        const SizedBox(height: Space.s),
        Text(
          'The exercise library and an overview of what you share are always available. '
          'Plans the AI sends wait for your approval. It cannot change or delete records.',
          style: t.bodySmall,
        ),
        const SectionTitle('On this Wi-Fi'),
        _Wifi(ai: ai, onCopy: _copy, pickDuration: _pickDuration),
        const SectionTitle('Online, through your own gateway'),
        _Online(
          ai: ai,
          gateway: _gateway,
          error: _gatewayError,
          onCopy: _copy,
          pickDuration: _pickDuration,
          reload: _loadGateway,
        ),
        const SectionTitle('Without a connection'),
        LineRow(
          title: 'Share a file or import a plan',
          sub: 'Export chosen data for any AI app or the desktop MCP server, and paste back a plan',
          chevron: true,
          last: true,
          onTap: () => context.push('/me/ai/file'),
        ),
        if (ai.activity.isNotEmpty) ...[
          const SectionTitle('Activity on this phone'),
          for (final (i, e) in ai.activity.take(15).indexed)
            LineRow(
              title: e.tool.replaceAll('_', ' '),
              sub: '${e.client} · ${e.via == 'wifi' ? 'Wi-Fi' : 'online'}${e.ok ? '' : ' · refused'}',
              value: DateFormat.jm().format(e.at),
              last: i == ai.activity.take(15).length - 1,
            ),
          const SizedBox(height: Space.s),
          Text(
            'Only the app, the tool, and the time are kept, in memory, until you close RepArc. '
            'Requests and answers are never logged.',
            style: t.bodySmall,
          ),
        ],
      ],
    );
  }
}

/// The state of a connection in a few words, and one line about it.
class _State extends StatelessWidget {
  const _State(this.title, this.text);
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Semantics(
      liveRegion: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: t.titleMedium),
          Text(text, style: t.bodySmall),
        ],
      ),
    );
  }
}

ButtonStyle get _tall => OutlinedButton.styleFrom(minimumSize: const Size(minTarget, 56));

String _scopeTitle(String scope) => switch (scope) {
  'gym' => 'Workouts',
  'meal' => 'Meals',
  'health' => 'Health data',
  'plans' => 'Plan suggestions',
  _ => scope,
};

/// What each switch shares, said to the user. (The contract's own wording
/// is written for the AI.)
String? _scopeHint(String scope) => switch (scope) {
  'gym' => 'Workouts, sets, exercise history, personal records, and plans',
  'meal' => 'Meals, foods, and nutrition totals',
  'health' => 'Steps, distance, active energy, and body weight you allowed from Apple Health or Health Connect',
  'plans' => 'Let the AI send workout and meal plans for you to approve',
  _ => null,
};

String _until(DateTime? until) => until == null ? '' : 'On until ${DateFormat.jm().format(until)}';

class _Wifi extends ConsumerWidget {
  const _Wifi({required this.ai, required this.onCopy, required this.pickDuration});
  final AiState ai;
  final Future<void> Function(String, String) onCopy;
  final Future<Duration?> Function(String) pickDuration;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.pal;
    final t = Theme.of(context).textTheme;
    final ctl = ref.read(aiControllerProvider.notifier);
    final url = ai.wifiUrl;
    final key = ai.wifiKey;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _State(
          ai.wifiOn ? 'Open to this network' : 'Off',
          ai.wifiOn ? _until(ai.wifiUntil) : 'For AI apps on a computer on the same Wi-Fi.',
        ),
        if (ai.wifiError != null) ...[
          const SizedBox(height: Space.m),
          StatusLine(icon: LucideIcons.triangleAlert, text: ai.wifiError!, color: p.warning),
        ],
        if (ai.wifiOn && url != null && key != null) ...[
          const SizedBox(height: Space.s),
          _CopyRow(label: 'Server address', value: url, onCopy: () => onCopy(url, 'Address')),
          _CopyRow(label: 'Access key', value: key, secret: true, onCopy: () => onCopy(key, 'Key')),
          const SizedBox(height: Space.l),
          Text('Copy the setup for your AI app', style: t.titleMedium),
          const SizedBox(height: Space.m),
          Wrap(
            spacing: Space.s,
            runSpacing: Space.s,
            children: [
              for (final (name, snippet) in wifiSnippets(url, key))
                QuietButton(label: name, onTap: () => onCopy(snippet, '$name setup')),
            ],
          ),
          const SizedBox(height: Space.l),
          Text(
            'Keep RepArc open; the screen stays on while access is on. Cloud apps such as claude.ai and ChatGPT '
            'cannot reach a phone on your Wi-Fi. Use the online gateway for those.',
            style: t.bodySmall,
          ),
          const SizedBox(height: Space.m),
          StatusLine(
            icon: LucideIcons.triangleAlert,
            text:
                'Inside your network the connection is not encrypted. Use it only on Wi-Fi you trust, such as home. '
                'On public Wi-Fi, use the online gateway (HTTPS).',
            color: p.warning,
          ),
          const SizedBox(height: Space.l),
          FilledButton(onPressed: ctl.stopWifi, child: const Text('Turn off')),
          const SizedBox(height: Space.s),
          OutlinedButton(
            style: _tall,
            onPressed: () async {
              final ok = await confirmAction(
                context,
                title: 'Make a new key?',
                body: 'AI apps that use the current key stop working until you paste the new one.',
                confirmLabel: 'New key',
              );
              if (ok) await ctl.rotateWifiKey();
            },
            child: const Text('New key'),
          ),
        ] else ...[
          const SizedBox(height: Space.l),
          FilledButton(
            onPressed: () async {
              final d = await pickDuration('Open to this Wi-Fi for');
              if (d != null) await ctl.startWifi(d);
            },
            child: const Text('Turn on'),
          ),
        ],
      ],
    );
  }
}

/// Copy-ready setup for common MCP clients that run on a computer.
List<(String, String)> wifiSnippets(String url, String key) => [
  ('Claude Code', 'claude mcp add --transport http reparc $url --header "Authorization: Bearer $key"'),
  (
    'Codex',
    '# ~/.codex/config.toml\n[mcp_servers.reparc]\nurl = "$url"\nhttp_headers = { "Authorization" = "Bearer $key" }',
  ),
  (
    'Cursor / VS Code',
    '{\n  "mcpServers": {\n    "reparc": {\n      "type": "http",\n      "url": "$url",\n      "headers": { "Authorization": "Bearer $key" }\n    }\n  }\n}',
  ),
  (
    'Claude Desktop',
    '{\n  "mcpServers": {\n    "reparc": {\n      "command": "npx",\n      "args": ["-y", "mcp-remote", "$url", "--allow-http", "--header", "Authorization:Bearer $key"]\n    }\n  }\n}',
  ),
];

class _Online extends ConsumerWidget {
  const _Online({
    required this.ai,
    required this.gateway,
    required this.error,
    required this.onCopy,
    required this.pickDuration,
    required this.reload,
  });

  final AiState ai;
  final GatewayState? gateway;
  final String? error;
  final Future<void> Function(String, String) onCopy;
  final Future<Duration?> Function(String) pickDuration;
  final Future<void> Function() reload;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.pal;
    final t = Theme.of(context).textTheme;
    final ctl = ref.read(aiControllerProvider.notifier);
    final mcp = ai.onlineMcpUrl;

    if (ai.gatewayUrl == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Works with AI apps anywhere, including claude.ai and ChatGPT. The gateway runs in your own free Vercel '
            'account, and only you hold its key. It keeps no copy of your records. Setup takes about 5 minutes.',
            style: t.bodyLarge?.copyWith(color: p.inkSoft),
          ),
          const SizedBox(height: Space.l),
          FilledButton(
            onPressed: () => context.push('/me/ai/setup'),
            child: const OneLine('Set up my gateway'),
          ),
        ],
      );
    }

    final status = switch (ai.relay) {
      RelayStatus.online => ('Connected. AI apps can ask now.', p.success, LucideIcons.circleCheck),
      RelayStatus.connecting => ('Connecting…', p.inkSoft, LucideIcons.loader),
      RelayStatus.retrying => (
        ai.relayMessage ?? 'Connection problem. Retrying.',
        p.warning,
        LucideIcons.triangleAlert,
      ),
      RelayStatus.stopped => (
        ai.relayMessage ?? 'Off. AI apps get "phone not connected".',
        ai.relayMessage == null ? p.inkSoft : p.error,
        LucideIcons.circlePause,
      ),
    };
    final apps = gateway?.apps ?? const <GatewayApp>[];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _State(ai.gatewayUrl!.host, ai.onlineOn ? _until(ai.onlineUntil) : 'Your gateway'),
        const SizedBox(height: Space.m),
        StatusLine(icon: status.$3, text: status.$1, color: status.$2),
        if (error != null) ...[
          const SizedBox(height: Space.s),
          StatusLine(icon: LucideIcons.triangleAlert, text: error!, color: p.warning),
        ],
        if (mcp != null)
          _CopyRow(label: 'MCP address for your AI app', value: mcp, onCopy: () => onCopy(mcp, 'MCP address')),
        const SizedBox(height: Space.l),
        ai.onlineOn
            ? FilledButton(onPressed: ctl.stopOnline, child: const Text('Turn off'))
            : FilledButton(
                onPressed: () async {
                  final d = await pickDuration('Allow online access for');
                  if (d != null) await ctl.startOnline(d);
                },
                child: const Text('Turn on'),
              ),
        const SizedBox(height: Space.m),
        Text(
          'In your AI app, add a custom connector or remote MCP server with this address. A browser page shows a '
          '4-letter code. Approve the same code here. Keep RepArc open while the AI works.',
          style: t.bodySmall,
        ),
        for (final r in gateway?.requests ?? const <SignInRequest>[]) ...[
          SectionTitle(
            '${r.client} wants to connect',
            sub: 'Approve only if your browser shows this code and you started this.',
          ),
          const SizedBox(height: Space.l),
          Semantics(
            label: 'Code ${r.match.split('').join(' ')}',
            child: ExcludeSemantics(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(r.match, style: t.displayLarge?.copyWith(letterSpacing: 8)),
              ),
            ),
          ),
          const SizedBox(height: Space.l),
          FilledButton(
            onPressed: () async {
              final api = await ctl.api();
              try {
                await api?.decide(r.id, approve: true);
                if (context.mounted) showMessage(context, '${r.client} is connected.');
              } on GatewayException catch (e) {
                if (context.mounted) showMessage(context, e.message);
              }
              await reload();
            },
            child: const Text('Approve'),
          ),
          const SizedBox(height: Space.s),
          OutlinedButton(
            style: _tall,
            onPressed: () async {
              final api = await ctl.api();
              await api?.decide(r.id, approve: false);
              await reload();
            },
            child: const Text('Deny'),
          ),
        ],
        const SectionTitle('AI apps with access'),
        if (apps.isEmpty) const LineRow(title: 'None yet', sub: 'Apps you approve appear here'),
        for (final a in apps)
          LineRow(
            title: a.name,
            sub: a.lastUsedAt == null
                ? 'Not used yet'
                : 'Last used ${DateFormat.MMMd().add_jm().format(a.lastUsedAt!)}',
            trail: TextButton(
              style: TextButton.styleFrom(foregroundColor: p.error),
              onPressed: () async {
                final ok = await confirmAction(
                  context,
                  title: 'Remove ${a.name}?',
                  body: 'It loses access at once. You can connect it again later.',
                  confirmLabel: 'Remove',
                  destructive: true,
                );
                if (!ok) return;
                final api = await ctl.api();
                await api?.revoke(a.id);
                await reload();
              },
              child: Text('Remove', semanticsLabel: 'Remove ${a.name}'),
            ),
          ),
        LineRow(
          title: 'Create a key',
          sub: 'For an AI app that cannot sign in through a browser',
          chevron: true,
          onTap: () async {
            final name = await promptText(
              context,
              title: 'Name this key',
              label: 'For example: Codex on laptop',
              confirmLabel: 'Create',
            );
            if (name == null || name.trim().isEmpty) return;
            final api = await ctl.api();
            try {
              final key = await api!.createKey(name.trim());
              await reload();
              if (context.mounted) await _showKey(context, key, ai.onlineMcpUrl!);
            } on GatewayException catch (e) {
              if (context.mounted) showMessage(context, e.message);
            }
          },
        ),
        LineRow(
          title: 'Forget this gateway',
          chevron: true,
          last: true,
          onTap: () async {
            final ok = await confirmAction(
              context,
              title: 'Forget this gateway?',
              body:
                  'This phone stops using it. The Vercel project stays in your Vercel account until you delete it there. '
                  'You need the owner key from Vercel to connect again.',
              confirmLabel: 'Forget',
              destructive: true,
            );
            if (ok) await ctl.forgetGateway();
          },
        ),
      ],
    );
  }

  Future<void> _showKey(BuildContext context, String key, String mcp) => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Copy this key now'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('RepArc shows it only once. Give your AI app the address and this header:'),
          const SizedBox(height: Space.s),
          SelectableText(
            '$mcp\nAuthorization: Bearer $key',
            style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Clipboard.setData(ClipboardData(text: key)),
          child: const Text('Copy key'),
        ),
        TextButton(
          onPressed: () => Clipboard.setData(ClipboardData(text: '$mcp/$key')),
          child: const Text('Copy secret link'),
        ),
        FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Done')),
      ],
    ),
  );
}

/// An address or a key, and a tap that copies it. A key shows only its ends.
class _CopyRow extends StatelessWidget {
  const _CopyRow({required this.label, required this.value, required this.onCopy, this.secret = false});
  final String label;
  final String value;
  final VoidCallback onCopy;
  final bool secret;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final t = Theme.of(context).textTheme;
    final shown = secret ? '${value.substring(0, 8)}••••••••${value.substring(value.length - 4)}' : value;
    return Pressable(
      onTap: onCopy,
      label: 'Copy $label',
      scale: 1,
      dim: 0.55,
      child: Container(
        constraints: const BoxConstraints(minHeight: 56),
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: p.line)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: t.bodySmall),
                  Text(
                    shown,
                    style: t.bodyMedium?.copyWith(fontFamily: 'monospace'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 14),
            Text('Copy', style: t.labelMedium),
          ],
        ),
      ),
    );
  }
}

class _DurationSheet extends StatelessWidget {
  const _DurationSheet({required this.title});
  final String title;

  @override
  Widget build(BuildContext context) {
    String label(Duration d) =>
        d.inMinutes < 60 ? '${d.inMinutes} minutes' : '${d.inHours} hour${d.inHours == 1 ? '' : 's'}';
    return SheetBody(
      title: title,
      children: [
        Text(
          'Access turns off by itself after this time. You can turn it off sooner.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: Space.xs),
        for (final d in accessDurations)
          LineRow(
            title: label(d),
            chevron: true,
            last: d == accessDurations.last,
            onTap: () => Navigator.pop(context, d),
          ),
      ],
    );
  }
}
