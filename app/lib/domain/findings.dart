/// Plain sentences about a person's own data, worked out on the phone.
///
/// Each finding states what the records say and how many days it rests on.
/// None of them claims that one thing caused another, and none is written
/// when the data is too thin (handbook 6.5).
library;

import '../core/format.dart';
import 'body_trend.dart';
import 'heart.dart';
import 'lifts.dart';
import 'load.dart';
import 'sleep.dart';
import 'stats.dart';
import 'targets.dart' show BodyGoal;

/// The Analytics view a finding opens.
enum InsightView {
  today('Today'),
  training('Training'),
  heart('Heart'),
  sleep('Sleep'),
  food('Food'),
  body('Body');

  const InsightView(this.label);
  final String label;
}

class Finding {
  const Finding(this.text, this.basis, this.view, {this.care = false});
  final String text;

  /// What it rests on, for example "Last 28 days, 11 readings".
  final String basis;
  final InsightView view;

  /// Shown first: it is about staying healthy.
  final bool care;
}

class FindingInput {
  const FindingInput({
    required this.today,
    this.age,
    this.unit = 'kg',
    this.goal,
    this.lifts = const [],
    this.liftDays = 90,
    this.load,
    this.nights = const [],
    this.pace,
    this.proteinHit,
    this.minutes,
    this.strengthDays = 0,
    this.unrated = 0,
    this.workouts = 0,
  });
  final DateTime today;
  final int? age;
  final String unit;
  final BodyGoal? goal;
  final List<LiftLine> lifts;
  final int liftDays;
  final LoadCompare? load;
  final List<SleepNight> nights;
  final WeightPace? pace;

  /// Days at the protein target in the last 7, and days with food logged.
  final (int hit, int days)? proteinHit;

  /// Active minutes in the last 7 days, or null with nothing measured.
  final ActiveMinutes? minutes;
  final int strengthDays;

  /// Workouts in the last 7 days without an effort answer.
  final int unrated;

  /// Workouts and activities in the last 7 days.
  final int workouts;
}

List<Finding> findingsOf(FindingInput i) {
  final out = <Finding>[];
  final u = i.unit;

  if (i.pace case final p? when p.line.isClear) {
    final kg = p.kgPerWeek.abs(), amount = fmtNum(u == 'lb' ? kg / 0.45359237 : kg, maxDecimals: 2);
    final basis = 'Last ${p.line.days} days, ${p.line.points} weigh-ins';
    if (p.percentPerWeek <= -fastLossPercent) {
      out.add(
        Finding(
          'You are losing $amount $u a week. That is over 1% of your weight and can cost muscle. Eat a little more.',
          basis,
          InsightView.body,
          care: true,
        ),
      );
    } else if (p.percentPerWeek < 0) {
      out.add(
        Finding(
          i.goal == BodyGoal.gain
              ? 'Your weight is falling $amount $u a week, and your goal is to gain.'
              : 'Your weight is falling $amount $u a week, a pace that helps keep muscle.',
          basis,
          InsightView.body,
        ),
      );
    } else {
      out.add(
        Finding(
          i.goal == BodyGoal.lose
              ? 'Your weight is rising $amount $u a week, and your goal is to lose.'
              : 'Your weight is rising $amount $u a week.',
          basis,
          InsightView.body,
        ),
      );
    }
  }

  if (i.load?.state == Against.above) {
    final more = ((i.load!.ratio! - 1) * 100).round();
    out.add(
      Finding(
        'This week is $more% heavier than your usual week. Plan an easy day.',
        'Against your 4 weeks before',
        InsightView.training,
        care: true,
      ),
    );
  }

  final sleep = sleepAverage(i.nights, today: i.today, age: i.age);
  if (sleep != null && sleep.nights >= 4) {
    final low = sleepRange(i.age).low.round();
    if (sleep.short * 2 >= sleep.nights) {
      out.add(
        Finding(
          'You slept under $low hours on ${sleep.short} of ${sleep.nights} nights.',
          'Last 7 days',
          InsightView.sleep,
          care: true,
        ),
      );
    } else if (sleep.short == 0) {
      out.add(
        Finding('You slept $low hours or more every night.', '${sleep.nights} nights recorded', InsightView.sleep),
      );
    }
  }

  if (topLift(i.lifts) case final l?) {
    final c = fmtNum(l.change, maxDecimals: l.isWeight ? 1 : 0);
    out.add(
      Finding(
        '${l.name} is up $c ${l.unit}.',
        '${l.byDay.length} days in the last ${i.liftDays}',
        InsightView.training,
      ),
    );
  }

  if (i.proteinHit case (final hit, final days) when days >= 3) {
    out.add(
      Finding(
        hit == 0
            ? 'Protein was under your target on all $days logged days.'
            : hit == days
            ? 'Protein reached your target on every logged day.'
            : 'Protein reached your target on $hit of $days logged days.',
        'Last 7 days',
        InsightView.food,
      ),
    );
  }

  if (i.minutes case final m?) {
    final goal = weeklyMinutesGoal(i.age), left = goal - m.equivalent;
    out.add(
      Finding(
        left <= 0
            ? 'You reached the weekly ${goal.round()} active minutes.'
            : '${left.ceil()} more active minutes reach the weekly ${goal.round()}.',
        'Last 7 days, World Health Organization guide',
        InsightView.heart,
      ),
    );
  }

  if (i.unrated > 0 && i.workouts > 0) {
    out.add(
      Finding(
        i.unrated == 1
            ? 'One workout this week has no effort answer, so your training load is too low.'
            : '${i.unrated} workouts this week have no effort answer, so your training load is too low.',
        '${i.workouts - i.unrated} of ${i.workouts} answered',
        InsightView.training,
      ),
    );
  }
  // Health first, then the rest in the order above.
  return [...out.where((f) => f.care), ...out.where((f) => !f.care)];
}
