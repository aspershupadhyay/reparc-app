import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/chalk.dart';
import '../../core/palette.dart';
import '../../core/tokens.dart';
import '../../domain/methods.dart';

/// How one number is worked out, what it cannot say, and the studies.
class MethodScreen extends StatelessWidget {
  const MethodScreen({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final m = methods.where((m) => m.id == id).firstOrNull;
    if (m == null) return const MethodsScreen();
    Widget part(String title, String body) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionTitle(title, top: Space.xl),
        Text(body, style: t.bodyLarge),
      ],
    );
    return AppPage(
      title: m.title,
      back: true,
      children: [
        PageTitle(m.title, bottom: 0),
        part('How it works', m.how),
        part('What it cannot tell you', m.limits),
        if (m.ownRule)
          part('Our own choice', 'Part of this rule is a careful choice by RepArc, not a published formula.'),
        if (m.sources.isNotEmpty) ...[
          const SectionTitle('Studies', top: Space.xl),
          for (final s in m.sources)
            LineRow(
              title: s.label,
              trail: Icon(LucideIcons.arrowUpRight, size: 18, color: context.pal.inkSoft),
              onTap: () => launchUrl(Uri.parse(s.url), mode: LaunchMode.externalApplication),
            ),
        ],
        const SizedBox(height: Space.xl),
        LineRow(title: 'All methods', chevron: true, last: true, onTap: () => context.push('/how')),
      ],
    );
  }
}

/// Every method in one list.
class MethodsScreen extends StatelessWidget {
  const MethodsScreen({super.key});

  @override
  Widget build(BuildContext context) => AppPage(
    title: 'How it is worked out',
    back: true,
    children: [
      const PageTitle('How it is worked out', sub: 'The formula, its limits, and the studies for each number.'),
      for (final (i, m) in methods.indexed)
        LineRow(
          title: m.title,
          chevron: true,
          last: i == methods.length - 1,
          onTap: () => context.push('/how/${m.id}'),
        ),
      const SizedBox(height: Space.l),
      Text(
        'RepArc is for healthy adults. It is not a medical device and does not find or treat illness.',
        style: Theme.of(context).textTheme.bodySmall,
      ),
    ],
  );
}
