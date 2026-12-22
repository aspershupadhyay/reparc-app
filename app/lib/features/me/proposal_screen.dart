import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../ai/ai_controller.dart';
import '../../core/chalk.dart';
import '../../core/dates.dart';
import '../../core/format.dart';
import '../../core/tokens.dart';
import '../../core/widgets.dart';
import '../../data/database.dart';
import '../../data/models.dart';
import '../../data/providers.dart';

/// Review of a plan an AI app sent (handbook 10.4, D-019). Nothing is
/// saved until the user taps Approve.
class ProposalScreen extends ConsumerWidget {
  const ProposalScreen({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(proposalProvider(id));
    return AppPage(
      title: 'Review plan',
      back: true,
      children: value.when(
        loading: () => const [SizedBox(height: 240)],
        error: (_, _) => [
          EmptyState(
            title: 'This plan could not be loaded',
            body: 'Nothing was changed.',
            action: FilledButton(
              onPressed: () => ref.invalidate(proposalProvider(id)),
              child: const Text('Try again'),
            ),
          ),
        ],
        data: (p) => p == null ? const [EmptyState(title: 'This proposal no longer exists')] : _review(context, ref, p),
      ),
    );
  }

  List<Widget> _review(BuildContext context, WidgetRef ref, AiProposal p) {
    final t = Theme.of(context).textTheme;
    final payload = jsonDecode(p.payload) as Map<String, dynamic>;
    final repo = ref.read(proposalRepoProvider);
    final isPlan = p.kind == ProposalKind.workoutPlan;
    return [
      PageTitle(
        '${isPlan ? 'Workout plan' : 'Meal plan'} from ${p.client}',
        sub:
            'Sent ${DateFormat.MMMd().add_jm().format(p.createdAt.toLocal())} '
            '${p.via == 'wifi' ? 'over Wi-Fi' : 'online'}',
      ),
      const SizedBox(height: Space.l),
      Text(p.summary, style: t.bodyLarge),
      const SizedBox(height: Space.m),
      Text(
        isPlan
            ? 'Approving adds these as new plans in Workout. Your existing plans and history do not change.'
            : 'Approving adds these as planned meals, marked as AI estimates. Check the values; AI can be wrong. '
                  'Nothing counts as eaten until you mark it.',
        style: t.bodySmall,
      ),
      if (isPlan)
        for (final plan in (payload['plans'] as List).cast<Map<String, dynamic>>()) ...[
          SectionTitle(plan['name'] as String, sub: plan['note'] as String?),
          for (final (i, e) in (plan['exercises'] as List).cast<Map<String, dynamic>>().indexed)
            LineRow(
              title: e['name'] as String,
              sub: e['note'] as String?,
              value: _target(e),
              last: i == (plan['exercises'] as List).length - 1,
            ),
        ]
      else
        ..._meals(
          (payload['meals'] as List).cast<Map<String, dynamic>>(),
          energy: ref.watch(currentSettingsProvider.select((s) => s.showEnergy)),
        ),
      const SizedBox(height: Space.xxl),
      if (p.status == ProposalStatus.pending) ...[
        FilledButton(
          onPressed: () async {
            final ok = await guardedWrite(
              context,
              () => repo.approve(p.id),
              success: isPlan ? 'Plan saved in Workout → Plan. Tap Follow to use it.' : 'Meals added to your plan.',
            );
            if (ok != null && context.mounted) context.pop();
          },
          child: const Text('Approve'),
        ),
        const SizedBox(height: Space.s),
        OutlinedButton(
          style: OutlinedButton.styleFrom(minimumSize: const Size(minTarget, 56)),
          onPressed: () async {
            await guardedWrite(context, () => repo.decline(p.id), success: 'Declined. Nothing was saved.');
            if (context.mounted) context.pop();
          },
          child: const Text('Decline'),
        ),
      ] else
        StatusLine(
          icon: p.status == ProposalStatus.approved ? LucideIcons.circleCheck : LucideIcons.circleX,
          text: p.status == ProposalStatus.approved ? 'You approved this.' : 'You declined this.',
        ),
    ];
  }

  static String _target(Map<String, dynamic> e) {
    final sets = e['sets'], reps = e['reps'];
    if (sets != null && reps != null) return '$sets × $reps';
    if (sets != null) return '$sets sets';
    if (reps != null) return '$reps reps';
    return '';
  }

  static List<Widget> _meals(List<Map<String, dynamic>> meals, {required bool energy}) {
    final byDay = <String, List<Map<String, dynamic>>>{};
    for (final m in meals) {
      (byDay[m['date'] as String] ??= []).add(m);
    }
    String amount(Object? v, String unit) => v == null ? '' : '${(v as num).round()} $unit';
    return [
      for (final day in byDay.keys.toList()..sort()) ...[
        SectionTitle(DateFormat.MMMEd().format(parseDayKey(day))),
        for (final (i, m) in byDay[day]!.indexed)
          LineRow(
            title: m['name'] as String,
            sub: [
              _slot(m['slot'] as String),
              if (m['amount'] != null) '${m['amount']} ${m['unit'] ?? 'serving'}',
              amount(m['protein_g'], 'g protein'),
              amount(m['carbs_g'], 'g carbs'),
              amount(m['fat_g'], 'g fat'),
            ].where((s) => s.isNotEmpty).join(' · '),
            // Hidden calories stay hidden here too.
            value: !energy
                ? null
                : m['energy_kcal'] == null
                ? missingText
                : amount(m['energy_kcal'], 'kcal'),
            last: i == byDay[day]!.length - 1,
          ),
      ],
    ];
  }

  static String _slot(String s) => s[0].toUpperCase() + s.substring(1);
}
