import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/brand.dart';
import '../../core/palette.dart';
import '../../core/theme.dart';
import '../../core/tokens.dart';
import '../../core/widgets.dart';

/// One lift on the card: "Back squat", "82.5 kg × 6".
typedef BestLift = ({String name, String text});

/// "New best: Back squat 82.5 kg × 6".
String bestLine(BestLift b) => 'New best: ${b.name} ${b.text}';

/// A card with the new bests, to share as a picture. It holds only the
/// lifts shown: no account and no other data.
Future<void> showBestCard(BuildContext context, List<BestLift> bests) =>
    showAppSheet<void>(context, (_) => _BestCard(bests: bests));

class _BestCard extends StatefulWidget {
  const _BestCard({required this.bests});
  final List<BestLift> bests;

  @override
  State<_BestCard> createState() => _BestCardState();
}

class _BestCardState extends State<_BestCard> {
  final _card = GlobalKey();
  bool _sharing = false;

  Future<void> _share() async {
    setState(() => _sharing = true);
    try {
      final box = _card.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await box.toImage(pixelRatio: 3);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      final path = '${(await getTemporaryDirectory()).path}/reparc-new-best.png';
      await File(path).writeAsBytes(bytes!.buffer.asUint8List());
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(path, mimeType: 'image/png')],
          text: widget.bests.map(bestLine).join('\n'),
        ),
      );
    } catch (_) {
      if (mounted) showMessage(context, 'Not shared. Try again.');
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    const p = Palette.work;
    final t = Theme.of(context).textTheme, n = widget.bests.length;
    return SheetBody(
      children: [
        RepaintBoundary(
          key: _card,
          child: Container(
            padding: const EdgeInsets.fromLTRB(24, 28, 24, 22),
            decoration: BoxDecoration(color: p.bg, borderRadius: Radii.large),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  n == 1 ? 'New best' : '$n new bests',
                  style: t.titleMedium?.copyWith(color: p.inkSoft),
                ),
                const SizedBox(height: 18),
                for (final b in widget.bests) ...[
                  Text(b.text, style: t.displayLarge?.tabular.copyWith(color: p.ink)),
                  Text(b.name, style: t.bodyLarge?.copyWith(color: p.ink)),
                  const SizedBox(height: 18),
                ],
                CustomPaint(
                  size: const Size(74, 18),
                  painter: WordmarkPainter(color: p.ink),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        FilledButton(onPressed: _sharing ? null : _share, child: const Text('Share picture')),
      ],
    );
  }
}
