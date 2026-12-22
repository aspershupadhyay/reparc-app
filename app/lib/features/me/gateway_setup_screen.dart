import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../ai/ai_controller.dart';
import '../../ai/gateway_client.dart';
import '../../core/chalk.dart';
import '../../core/palette.dart';
import '../../core/tokens.dart';
import '../../core/widgets.dart';

/// Guided setup of the owner's own gateway on Vercel (D-018).
///
/// 1. RepArc makes an owner key; the user copies it.
/// 2. Vercel's deploy page asks for it (REPARC_OWNER_KEY) and adds Upstash.
/// 3. The user pastes the new address back here, and RepArc checks it.
class GatewaySetupScreen extends ConsumerStatefulWidget {
  const GatewaySetupScreen({super.key});

  @override
  ConsumerState<GatewaySetupScreen> createState() => _GatewaySetupScreenState();
}

class _GatewaySetupScreenState extends ConsumerState<GatewaySetupScreen> {
  final _address = TextEditingController();
  final _manualKey = TextEditingController();
  String? _key;
  bool _ownKey = false;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    ref.read(aiControllerProvider.notifier).draftOwnerKey().then((k) {
      if (mounted) setState(() => _key = k);
    });
  }

  @override
  void dispose() {
    _address.dispose();
    _manualKey.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    setState(() => (_busy = true, _error = null));
    try {
      final key = _ownKey ? _manualKey.text : _key!;
      await ref.read(aiControllerProvider.notifier).connectGateway(_address.text, key);
      if (!mounted) return;
      showMessage(context, 'Gateway connected.');
      Navigator.of(context).pop();
    } on GatewayException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final t = Theme.of(context).textTheme;
    final tall = OutlinedButton.styleFrom(minimumSize: const Size(minTarget, 56));
    Text soft(String s) => Text(s, style: t.bodyLarge?.copyWith(color: p.inkSoft));

    return AppPage(
      title: 'Your own gateway',
      back: true,
      children: [
        const PageTitle('Your own gateway', sub: 'Three steps, about 5 minutes.'),
        const SizedBox(height: Space.l),
        soft(
          'The gateway is a small web service in your own free Vercel account. Your AI app talks to it over HTTPS, '
          'and it passes each question to RepArc on this phone. Nobody else runs it or holds its key.',
        ),
        const SectionTitle('1. Copy your owner key', bottom: 6),
        if (_ownKey)
          soft('You have a key already. Paste it in step 3.')
        else ...[
          SelectableText(
            _key ?? '…',
            style: TextStyle(fontFamily: 'monospace', fontSize: 13, color: p.ink),
          ),
          const SizedBox(height: Space.m),
          Text(
            'This is the master key of your gateway. Paste it only into Vercel. RepArc keeps it in this phone\'s '
            'secure storage.',
            style: t.bodySmall,
          ),
          const SizedBox(height: Space.l),
          FilledButton(
            onPressed: _key == null
                ? null
                : () async {
                    await Clipboard.setData(ClipboardData(text: _key!));
                    if (context.mounted) showMessage(context, 'Owner key copied.');
                  },
            child: const Text('Copy owner key'),
          ),
        ],
        const SectionTitle('2. Deploy on Vercel', bottom: 6),
        soft(
          'On the Vercel page: sign in (the free Hobby plan is enough), keep the repository private, add the '
          'Upstash Redis store (free plan), paste the key into REPARC_OWNER_KEY, then press Deploy.',
        ),
        const SizedBox(height: Space.l),
        FilledButton(
          onPressed: () => launchUrl(Uri.parse(vercelDeployUrl()), mode: LaunchMode.externalApplication),
          child: const Text('Open Vercel'),
        ),
        const SizedBox(height: Space.s),
        OutlinedButton(
          style: tall,
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: vercelDeployUrl()));
            if (context.mounted) showMessage(context, 'Link copied. Open it on your computer.');
          },
          child: const Text('Copy link for a computer'),
        ),
        const SectionTitle('3. Paste your gateway address', bottom: 6),
        TextField(
          controller: _address,
          keyboardType: TextInputType.url,
          autocorrect: false,
          decoration: const InputDecoration(
            labelText: 'Address from Vercel',
            hintText: 'reparc-gateway-you.vercel.app',
          ),
        ),
        if (_ownKey) ...[
          const SizedBox(height: Space.s),
          TextField(
            controller: _manualKey,
            autocorrect: false,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'Owner key (REPARC_OWNER_KEY from Vercel)'),
          ),
        ],
        if (_error != null) ...[
          const SizedBox(height: Space.m),
          StatusLine(icon: LucideIcons.triangleAlert, text: _error!, color: p.error),
        ],
        const SizedBox(height: Space.l),
        FilledButton(
          onPressed: _busy || _key == null ? null : _connect,
          child: _busy
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('Connect this phone'),
        ),
        const SizedBox(height: Space.s),
        OutlinedButton(
          style: tall,
          onPressed: () => setState(() => _ownKey = !_ownKey),
          child: Text(_ownKey ? 'Use the key shown above' : 'I already have a gateway and its key'),
        ),
        const SizedBox(height: Space.xl),
        Text(
          'The gateway stores no workouts, meals, or health data. Questions and answers wait there encrypted with '
          'your key, for a minute at most. It keeps a list of requests for up to 7 days: the app, the tool, and the '
          'time, never the question or the answer.',
          style: t.bodySmall,
        ),
      ],
    );
  }
}
