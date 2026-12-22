import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/chalk.dart';
import '../../core/charts.dart';
import '../../core/dates.dart';
import '../../core/format.dart';
import '../../core/palette.dart';
import '../../core/theme.dart';
import '../../core/tokens.dart';
import '../../core/widgets.dart';

/// The time a chart covers. Rolling days that end today, named by their
/// length, so they are not read as a calendar week or month.
enum Span {
  week(7, '7 days'),
  month(30, '30 days'),
  quarter(90, '90 days'),
  year(365, '1 year');

  const Span(this.days, this.label);
  final int days;
  final String label;

  /// Past a month, one bar a week reads better than one a day.
  bool get weekly => days > 31;
}

class SpanTabs extends StatelessWidget {
  const SpanTabs({super.key, required this.span, required this.onChanged, this.values = Span.values});
  final Span span;
  final List<Span> values;
  final ValueChanged<Span> onChanged;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 18),
    child: PillTabs<Span>(values: values, selected: span, label: (s) => s.label, onChanged: onChanged),
  );
}

/// The range every Analytics view shares, so a change in one holds in the
/// next.
class AnalyticsSpan extends Notifier<Span> {
  @override
  Span build() => Span.quarter;
  void show(Span v) => state = v;
}

final analyticsSpanProvider = NotifierProvider<AnalyticsSpan, Span>(AnalyticsSpan.new);

/// 7, 30, or 90 days, under a view's first chart.
class RangeTabs extends ConsumerWidget {
  const RangeTabs({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => SpanTabs(
    span: ref.watch(analyticsSpanProvider),
    values: const [Span.week, Span.month, Span.quarter],
    onChanged: ref.read(analyticsSpanProvider.notifier).show,
  );
}

/// What the page found, as one plain sentence. It is the largest text in the
/// view, so the answer comes before the chart.
class Headline extends StatelessWidget {
  const Headline(this.text, {super.key, this.sub});
  final String text;
  final String? sub;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(header: true, child: Text(text, style: t.displaySmall)),
        if (sub != null) ...[
          const SizedBox(height: Space.s),
          Text(sub!, style: t.bodyLarge?.copyWith(color: context.pal.inkSoft)),
        ],
      ],
    );
  }
}

/// Opens how a number is worked out, with its limits and sources.
class HowLink extends StatelessWidget {
  const HowLink(this.id, {super.key, this.label = 'How this is worked out'});
  final String id;
  final String label;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: Pressable(
      onTap: () => context.push('/how/$id'),
      label: label,
      dim: 0.5,
      scale: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: minTarget),
        child: Align(
          alignment: Alignment.centerLeft,
          widthFactor: 1,
          child: Text(
            label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: context.pal.inkSoft,
              decoration: TextDecoration.underline,
              decorationColor: context.pal.bar,
            ),
          ),
        ),
      ),
    ),
  );
}

/// The same, as a quiet mark beside a section title.
class HowMark extends StatelessWidget {
  const HowMark(this.id, {super.key});
  final String id;

  @override
  Widget build(BuildContext context) => IconButton(
    onPressed: () => context.push('/how/$id'),
    tooltip: 'How this is worked out',
    icon: Icon(LucideIcons.info, size: 18, color: context.pal.inkSoft),
  );
}

/// A small fact: a number over its name. Three of them make a row.
class Fact extends StatelessWidget {
  const Fact(this.value, this.label, {super.key, this.unit, this.small = false});

  /// A 16 px number, for facts that support a big one.
  final bool small;
  final String value;
  final String? unit;
  final String label;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Semantics(
      label: '$label: $value ${unit ?? ''}'.trim(),
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Roll(value, style: small ? t.titleMedium! : t.headlineSmall!),
                if (unit != null)
                  Text(
                    ' $unit',
                    style: small
                        ? t.titleMedium
                        : t.bodyLarge?.weight(FontWeight.w500).copyWith(color: context.pal.inkSoft),
                  ),
              ],
            ),
          ),
          SizedBox(height: small ? 0 : 2),
          Text(label, style: t.bodySmall),
        ],
      ),
    );
  }
}

/// Facts side by side, or one under another with large text.
class FactRow extends StatelessWidget {
  const FactRow(this.facts, {super.key});
  final List<Fact> facts;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.textScalerOf(context).scale(10) > 14) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final f in facts)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.m),
              child: f,
            ),
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, f) in facts.indexed) ...[if (i > 0) const SizedBox(width: 18), Expanded(child: f)],
      ],
    );
  }
}

/// A view with nothing to show yet: what will be here, and the way to get it.
class NothingYet extends StatelessWidget {
  const NothingYet({super.key, required this.title, required this.body, this.action, this.onAction});
  final String title;
  final String body;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Headline(title, sub: body),
      if (action != null) ...[
        const SizedBox(height: 22),
        FilledButton(onPressed: onAction, child: Text(action!)),
      ],
    ],
  );
}

/// One point a day from [from] to [to], or one a week when [weekly]. A week
/// is the average of its days with data, or their total when [sum].
List<ChartPoint> seriesOf(
  Map<DateTime, double> byDay,
  DateTime from,
  DateTime to, {
  bool weekly = false,
  bool sum = false,
  bool zeroDays = false,
}) {
  if (!weekly) {
    return [
      for (var d = from; !d.isAfter(to); d = addDays(d, 1)) ChartPoint(d, byDay[d] ?? (zeroDays ? 0 : null)),
    ];
  }
  final out = <ChartPoint>[];
  // Whole weeks that end today; a part week at the start would look low.
  for (var end = to; !addDays(end, -6).isBefore(from); end = addDays(end, -7)) {
    final v = [for (var i = 6; i >= 0; i--) ?byDay[addDays(end, -i)]];
    out.add(
      ChartPoint(
        end,
        v.isEmpty
            ? (zeroDays ? 0 : null)
            : sum
            ? v.reduce((a, b) => a + b)
            : v.reduce((a, b) => a + b) / v.length,
        note: sum ? null : 'average day',
      ),
    );
  }
  return out.reversed.toList();
}

/// "Today", "Yesterday", or "3 Mar".
String Function(DateTime) dayWords(DateTime today) =>
    (d) => d == today
    ? 'Today'
    : d == addDays(today, -1)
    ? 'Yesterday'
    : fmtDayMonth(d);

/// "Last 7 days" or "Week to 3 Mar".
String Function(DateTime) weekWords(DateTime today) =>
    (d) => d == today ? 'Last 7 days' : 'Week to ${fmtDayMonth(d)}';

/// Minutes since noon back to a clock time.
String clockOf(BuildContext context, double afterNoon) {
  final m = (afterNoon.round() + 12 * 60) % (24 * 60);
  return MaterialLocalizations.of(context).formatTimeOfDay(
    TimeOfDay(hour: m ~/ 60, minute: m % 60),
    alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
  );
}

double maxOf(Iterable<double> v, [double least = 0]) => v.fold(least, math.max);
