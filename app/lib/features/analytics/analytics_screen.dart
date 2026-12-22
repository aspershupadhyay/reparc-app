import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/chalk.dart';
import '../../domain/findings.dart';
import 'views/body_view.dart';
import 'views/food_view.dart';
import 'views/heart_view.dart';
import 'views/sleep_view.dart';
import 'views/today_view.dart';
import 'views/training_view.dart';

/// The view Analytics shows. Other screens set it before they open the tab.
class AnalyticsView extends Notifier<InsightView> {
  @override
  InsightView build() => InsightView.today;
  void show(InsightView v) => state = v;
}

final analyticsViewProvider = NotifierProvider<AnalyticsView, InsightView>(AnalyticsView.new);

/// The person's own data in six views (handbook 6). Each opens with one
/// plain sentence, then the chart behind it, then the details. Every number
/// links to how it is worked out.
class AnalyticsScreen extends ConsumerStatefulWidget {
  const AnalyticsScreen({super.key});

  @override
  ConsumerState<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends ConsumerState<AnalyticsScreen> {
  int _dir = 1;

  @override
  Widget build(BuildContext context) {
    final view = ref.watch(analyticsViewProvider);
    ref.listen(analyticsViewProvider, (a, b) => _dir = (a?.index ?? 0) <= b.index ? 1 : -1);
    return AppPage(
      title: 'Analytics',
      children: [
        TextTabs<InsightView>(
          values: InsightView.values,
          selected: view,
          label: (v) => v.label,
          bleed: sideFor(MediaQuery.sizeOf(context).width),
          onChanged: ref.read(analyticsViewProvider.notifier).show,
        ),
        SwapView(
          dir: _dir,
          child: KeyedSubtree(
            key: ValueKey(view),
            child: switch (view) {
              InsightView.today => const TodayView(),
              InsightView.training => const TrainingView(),
              InsightView.heart => const HeartView(),
              InsightView.sleep => const SleepView(),
              InsightView.food => const FoodView(),
              InsightView.body => const BodyView(),
            },
          ),
        ),
      ],
    );
  }
}
