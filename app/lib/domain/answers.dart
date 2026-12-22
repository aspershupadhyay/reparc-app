import 'roadmap.dart';
import 'targets.dart';

/// The words of the setup questions, used again in Me.

/// One answer: its name, and a line that explains it.
typedef Answer = ({String title, String? sub});

/// What the user trains for, in everyday words.
Answer goalAnswer(RoadmapGoal g) => switch (g) {
  RoadmapGoal.bodybuilding => (title: 'Build muscle', sub: 'More size across the whole body'),
  RoadmapGoal.strength => (title: 'Get stronger', sub: 'Heavier squat, bench, deadlift and press'),
  RoadmapGoal.aesthetic => (title: 'Look balanced', sub: 'Shoulders, chest and back, with a lean waist'),
  RoadmapGoal.leanFit => (title: 'Get lean and fit', sub: 'Full-body strength with short cardio'),
  RoadmapGoal.calisthenics => (title: 'Master my bodyweight', sub: 'Push-ups to dips, rows to pull-ups'),
};

/// The order the goals are asked in.
const goalOrder = [
  RoadmapGoal.bodybuilding,
  RoadmapGoal.strength,
  RoadmapGoal.aesthetic,
  RoadmapGoal.leanFit,
  RoadmapGoal.calisthenics,
];

Answer levelAnswer(RoadmapLevel l) => switch (l) {
  RoadmapLevel.beginner => (title: 'New to it', sub: 'Less than 6 months of steady training'),
  RoadmapLevel.intermediate => (title: 'Some experience', sub: '6 months to 2 years'),
  RoadmapLevel.advanced => (title: 'Experienced', sub: 'More than 2 years'),
};

Answer setupAnswer(GymSetup s) => switch (s) {
  GymSetup.fullGym => (title: 'A full gym', sub: 'Barbells, racks, cables and machines'),
  GymSetup.dumbbells => (title: 'Dumbbells and a bench', sub: 'And a bar for pull-ups'),
  GymSetup.home => (title: 'No weights', sub: 'Your body, a band, and a bar or a sturdy table'),
};

Answer foodGoalAnswer(BodyGoal g) => switch (g) {
  BodyGoal.lose => (title: 'Lose fat', sub: 'About 20% under what you burn'),
  BodyGoal.maintain => (title: 'Stay the same', sub: 'Eat what you burn'),
  BodyGoal.gain => (title: 'Build muscle', sub: 'About 10% over what you burn'),
};

Answer dietAnswer(Diet d) => switch (d) {
  Diet.nonVeg => (title: 'Everything', sub: 'Meat, fish, eggs, dairy and plants'),
  Diet.eggetarian => (title: 'Vegetarian with eggs', sub: 'No meat or fish'),
  Diet.vegetarian => (title: 'Vegetarian', sub: 'No meat, fish or eggs'),
  Diet.vegan => (title: 'Vegan', sub: 'Plants only'),
};

Answer activityAnswer(Activity a) => switch (a) {
  Activity.sedentary => (title: 'Mostly sitting', sub: 'Desk job, little walking'),
  Activity.light => (title: 'Lightly active', sub: 'Train 1–3 days a week'),
  Activity.moderate => (title: 'Active', sub: 'Train 3–5 days a week'),
  Activity.high => (title: 'Very active', sub: 'Train 6–7 days a week'),
  Activity.athlete => (title: 'Hard training and a physical job', sub: null),
};
