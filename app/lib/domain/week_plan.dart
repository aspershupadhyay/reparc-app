/// The week as the plan sees it: which workouts are done, which one is next,
/// and when (handbook 4.12).
library;

import '../core/dates.dart';
import 'roadmap.dart';

/// One planned workout of this week, or an extra one that was done.
class WeekSlot {
  const WeekSlot({required this.weekday, this.sessionId, this.planDay, this.planned = true});

  /// 1 = Monday. The day it was done, else the day it is planned. Null when
  /// the plan has no weekdays and it is still to do.
  final int? weekday;

  /// The saved workout, when it is done.
  final String? sessionId;

  /// The plan day that comes on this slot, when it is still to do.
  final int? planDay;
  final bool planned;

  bool get done => sessionId != null;
}

class WeekPlan {
  const WeekPlan({required this.slots, required this.next, required this.when, required this.today});

  final List<WeekSlot> slots;

  /// The plan day to do next, or null without a plan.
  final int? next;

  /// "Today", "Tomorrow", "Friday", "Missed on Monday", "Next Monday", or
  /// null when the plan has no weekdays.
  final String? when;

  /// The next workout is planned for today.
  final bool today;

  int get done => slots.where((s) => s.done).length;
  int get planned => slots.where((s) => s.planned).length;

  /// Every planned workout of the week is done.
  bool get finished => planned > 0 && !slots.any((s) => !s.done);
}

const weekdayNames = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
String weekdayShort(int wd) => weekdayNames[wd - 1].substring(0, 3);

/// Puts the finished workouts of this week onto the planned days.
///
/// - Each workout takes its own weekday first, then the nearest open day, so
///   Monday's workout done on Tuesday is not a missed Monday.
/// - Workouts beyond the plan are extra slots.
/// - Days before the plan started are not part of the week.
WeekPlan weekPlanOf({
  required ProgramPlan? plan,
  required int nextDay,
  required DateTime today,
  required List<({String id, DateTime day})> done,
  DateTime? since,
}) {
  final monday = addDays(dayOf(today), 1 - today.weekday);
  final sessions = [
    for (final d in done)
      if (!dayOf(d.day).isBefore(monday) && dayOf(d.day).isBefore(addDays(monday, 7))) (id: d.id, wd: d.day.weekday),
  ]..sort((a, b) => a.wd.compareTo(b.wd));
  final days = plan == null || plan.days.isEmpty ? 0 : plan.days.length;
  final planned = days == 0 ? const <int>[] : ([...plan!.weekdays]..sort());

  if (planned.isEmpty) {
    // No weekdays: one slot for each plan day, in order.
    final open = days - sessions.length;
    return WeekPlan(
      slots: [
        for (final (i, s) in sessions.indexed) WeekSlot(weekday: s.wd, sessionId: s.id, planned: i < days),
        for (var i = 0; i < open; i++) WeekSlot(weekday: null, planDay: (nextDay + i) % days),
      ],
      next: days == 0 ? null : nextDay % days,
      when: null,
      today: days > 0,
    );
  }

  final from = since == null || dayOf(since).isBefore(monday) ? 1 : dayOf(since).difference(monday).inDays + 1;
  var open = [
    for (final wd in planned)
      if (wd >= from || sessions.any((s) => s.wd == wd)) wd,
  ];
  // The plan starts next week: show that week, empty.
  final nextWeek = open.isEmpty;
  if (nextWeek) open = [...planned];

  final taken = <int, ({String id, int wd})>{};
  final left = <({String id, int wd})>[];
  for (final s in sessions) {
    !nextWeek && open.contains(s.wd) && !taken.containsKey(s.wd) ? taken[s.wd] = s : left.add(s);
  }
  final extra = <({String id, int wd})>[];
  for (final s in left) {
    final free = nextWeek
        ? const <int>[]
        : [
            for (final wd in open)
              if (!taken.containsKey(wd)) wd,
          ];
    if (free.isEmpty) {
      extra.add(s);
      continue;
    }
    free.sort((a, b) => (a - s.wd).abs() != (b - s.wd).abs() ? (a - s.wd).abs() - (b - s.wd).abs() : a - b);
    taken[free.first] = s;
  }

  // What is still open takes the plan's next days in order, today first and
  // a missed day last.
  final todo = [
    for (final wd in open)
      if (!taken.containsKey(wd)) wd,
  ];
  final ahead = nextWeek
      ? todo
      : [
          for (final wd in todo)
            if (wd >= today.weekday) wd,
        ];
  final missed = nextWeek
      ? const <int>[]
      : [
          for (final wd in todo)
            if (wd < today.weekday) wd,
        ];
  final dayFor = {
    for (final (i, wd) in [...ahead, ...missed].indexed) wd: (nextDay + i) % days,
  };

  final slots = [
    for (final wd in open)
      if (taken[wd] case final s?)
        WeekSlot(weekday: s.wd, sessionId: s.id)
      else
        WeekSlot(weekday: wd, planDay: dayFor[wd]),
    for (final s in extra) WeekSlot(weekday: s.wd, sessionId: s.id, planned: false),
  ]..sort((a, b) => a.weekday!.compareTo(b.weekday!));

  final String when;
  if (nextWeek || todo.isEmpty) {
    when = 'Next ${weekdayNames[planned.first - 1]}';
  } else if (ahead.isNotEmpty) {
    when = switch (ahead.first - today.weekday) {
      0 => 'Today',
      1 => 'Tomorrow',
      _ => weekdayNames[ahead.first - 1],
    };
  } else {
    when = 'Missed on ${weekdayNames[missed.first - 1]}';
  }
  return WeekPlan(slots: slots, next: nextDay % days, when: when, today: when == 'Today');
}
