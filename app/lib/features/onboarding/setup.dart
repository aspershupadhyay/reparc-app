import '../../data/body_repository.dart';
import '../../data/models.dart';
import '../../data/program_repository.dart';
import '../../data/settings_repository.dart';
import '../../domain/body_trend.dart';
import '../../domain/roadmap.dart';
import '../../domain/targets.dart';

/// Countries where a gym's plates are in pounds.
const _pounds = {'US', 'LR', 'MM'};

/// The weight unit a new user most likely lifts in.
String unitForRegion(String? country) => _pounds.contains(country) ? Units.lb : Units.kg;

/// The answers of setup. Every one can stay empty except the goal, the
/// experience, and the kit, which the plan needs.
class SetupAnswers {
  SetupAnswers({this.unit = Units.kg});

  /// The unit of [weight].
  String unit;
  RoadmapGoal? goal;
  RoadmapLevel? level;
  GymSetup? kit;

  /// The days the user picked, 1 = Monday. Null until they touch one.
  Set<int>? picked;

  /// Days the user has free: their own, or the usual ones for the goal and
  /// the experience.
  Set<int> get days =>
      picked ?? usualWeekdays((goal ?? RoadmapGoal.bodybuilding).defaultDays(level ?? RoadmapLevel.beginner)).toSet();
  List<FocusArea> focus = [];
  Sex? sex;
  int? age;
  double? heightCm;
  double? weight;
  BodyGoal? food;
  Diet? diet;
  Activity? activity;

  bool get daysOk => days.length > 1 && days.length < 7;

  /// The most days a week this goal has a plan for.
  int get mostDays => (goal ?? RoadmapGoal.bodybuilding).dayOptions.last;

  /// Adds or removes an area. A third one replaces the older of the two.
  void toggle(FocusArea a) => focus = focus.contains(a)
      ? [
          for (final f in focus)
            if (f != a) f,
        ]
      : [...focus.skip(focus.length < maxFocus ? 0 : 1), a];

  /// Null until the three answers it needs are there.
  ProgramPlan? get plan => goal == null || level == null || kit == null || !daysOk
      ? null
      : buildProgram(goal: goal!, level: level!, setup: kit!, weekdays: fitWeekdays(goal!, days), focus: focus);

  List<Target> get targets => dailyTargets(profile);

  /// Why a target is not what the user asked for. Null when it is.
  SafetyNote? get note => (age ?? adultAge) < adultAge && profile.isComplete
      ? SafetyNote.minor
      : targets.map((t) => t.note).nonNulls.firstOrNull;

  Profile get profile => Profile(
    sex: sex,
    ageYears: age,
    heightCm: heightCm,
    weightKg: weight == null ? null : toKg(weight!, unit),
    activity: activity,
    goal: food,
    diet: diet,
  );
}

/// Saves everything setup asked for. The plan is followed at once, the
/// weight is the first weigh-in, and food targets show only when they can be
/// worked out.
Future<void> saveSetup(
  SetupAnswers a, {
  required ProgramRepository programs,
  required SettingsRepository settings,
  required BodyRepository body,
}) async {
  final plan = a.plan;
  if (plan == null) throw StateError('Pick a goal, your experience, and what you can use.');
  // All or nothing: a save that fails half way leaves no half-made user.
  await settings.db.transaction(() async {
    await settings.setLoadUnit(a.unit);
    await settings.setDistanceUnit(a.unit == Units.lb ? Units.mi : Units.km);
    await settings.setProfile(a.profile);
    if (a.targets.isNotEmpty) await settings.setTargetsOn(true);
    final w = a.weight;
    if (w != null && w > 0) await body.addWeight(w, a.unit);
    await programs.adopt(plan);
    await settings.setOnboarded();
  });
}
