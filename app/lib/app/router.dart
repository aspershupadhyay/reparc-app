import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../activity/activity_screen.dart';
import '../activity/track_screen.dart';
import '../core/flood.dart';
import '../features/analytics/analytics_screen.dart';
import '../features/analytics/methods_screen.dart';
import '../features/analytics/metric_screen.dart';
import '../features/analytics/source_records_screen.dart';
import '../features/exercises/catalog/model.dart';
import '../features/exercises/exercise_finder.dart';
import '../features/exercises/exercise_page.dart';
import '../features/exercises/library/library.dart' show libraryPrefix;
import '../features/exercises/muscle_map.dart';
import '../features/exercises/rig/anatomy.dart';
import '../features/home/home_screen.dart';
import '../features/me/ai_connections_screen.dart';
import '../features/me/ai_file_screen.dart';
import '../features/me/app_updates_screen.dart';
import '../features/onboarding/welcome_screen.dart';
import '../features/me/body_screen.dart';
import '../features/me/backup_screen.dart';
import '../features/me/gateway_setup_screen.dart';
import '../features/me/health_screen.dart';
import '../features/me/proposal_screen.dart';
import '../features/me/data_screen.dart';
import '../features/me/me_screen.dart';
import '../features/me/privacy_screen.dart';
import '../features/me/training_screen.dart';
import '../features/meal/meal_screen.dart';
import '../features/meal/nutrients_screen.dart';
import '../features/shell/app_shell.dart';
import '../features/workout/calculator_screen.dart';
import '../features/workout/live_session_screen.dart';
import '../features/workout/plan_day.dart';
import '../features/workout/plans.dart';
import '../domain/roadmap.dart';
import '../features/workout/session_detail_screen.dart';
import '../features/workout/workout_screen.dart';

final rootNavigatorKey = GlobalKey<NavigatorState>();

/// Routes. The five tabs are fixed by decision D-008.
GoRouter buildRouter({String initialLocation = '/home'}) => GoRouter(
  navigatorKey: rootNavigatorKey,
  initialLocation: initialLocation,
  routes: [
    StatefulShellRoute(
      navigatorContainerBuilder: (context, shell, children) => TabStage(index: shell.currentIndex, children: children),
      // A Material page: go_router takes this app for a plain WidgetsApp and
      // gives its own pages no transition, so nothing would step back behind
      // a sheet.
      pageBuilder: (context, state, shell) => MaterialPage(
        key: state.pageKey,
        child: AppShell(shell: shell),
      ),
      branches: [
        StatefulShellBranch(
          routes: [GoRoute(path: '/home', builder: (_, _) => const HomeScreen())],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/workout',
              builder: (_, _) => const WorkoutScreen(),
              routes: [
                GoRoute(
                  path: 'session/:id',
                  builder: (_, s) => SessionDetailScreen(id: s.pathParameters['id']!),
                ),
                GoRoute(
                  path: 'activity/:id',
                  builder: (_, s) => ActivityScreen(id: s.pathParameters['id']!),
                ),
                GoRoute(
                  path: 'session/:id/edit',
                  builder: (_, s) => SessionEditScreen(id: s.pathParameters['id']!),
                ),
                GoRoute(
                  path: 'calculator',
                  builder: (_, _) => const PlateCalculatorScreen(),
                  routes: [GoRoute(path: 'max', builder: (_, _) => const MaxCalculatorScreen())],
                ),
                GoRoute(path: 'plans', builder: (_, _) => const PlansScreen()),
                GoRoute(
                  path: 'plan/new',
                  builder: (_, s) =>
                      PlanBuilderScreen(goal: RoadmapGoal.values.asNameMap()[s.uri.queryParameters['goal']]),
                ),
                GoRoute(
                  path: 'plan/:id',
                  builder: (_, s) => PlanScreen(id: s.pathParameters['id']!),
                ),
                GoRoute(
                  path: 'plan/:id/day/:day',
                  builder: (_, s) => PlanDayScreen(
                    programId: s.pathParameters['id']!,
                    day: int.tryParse(s.pathParameters['day']!) ?? 0,
                  ),
                ),
                GoRoute(path: 'library', builder: (_, _) => const ExercisesPage()),
                GoRoute(path: 'body', redirect: (_, _) => '/workout/library'),
                GoRoute(path: 'browse', builder: (_, _) => const ExercisesPage(search: true)),
                GoRoute(
                  path: 'area/:area',
                  builder: (_, s) =>
                      ExercisesPage(area: BodyArea.values.asNameMap()[s.pathParameters['area']] ?? BodyArea.chest),
                ),
                GoRoute(
                  path: 'muscle/:muscle',
                  builder: (_, s) {
                    final m = Muscle.values.asNameMap()[s.pathParameters['muscle']];
                    return ExercisesPage(area: m?.area ?? BodyArea.chest, muscle: m);
                  },
                ),
                GoRoute(
                  path: 'move/:id',
                  builder: (_, s) => ExercisePage(catalogId: '$libraryPrefix${s.pathParameters['id']}'),
                ),
                GoRoute(
                  path: 'guide/:id',
                  builder: (_, s) => ExercisePage(catalogId: s.pathParameters['id']!),
                ),
                GoRoute(
                  path: 'exercise/:id',
                  builder: (_, s) => ExercisePage.saved(rowId: s.pathParameters['id']!),
                ),
              ],
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/meal',
              builder: (_, s) => MealScreen(initialDay: s.uri.queryParameters['day']),
              routes: [
                GoRoute(
                  path: 'nutrients',
                  parentNavigatorKey: rootNavigatorKey,
                  pageBuilder: (_, s) => MaterialPage(
                    key: s.pageKey,
                    child: NutrientsScreen(day: s.uri.queryParameters['day']),
                  ),
                ),
              ],
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/analytics',
              builder: (_, _) => const AnalyticsScreen(),
              routes: [
                GoRoute(
                  path: 'sources/:kind',
                  builder: (_, s) => SourceRecordsScreen(
                    kind: s.pathParameters['kind']!,
                    from: s.uri.queryParameters['from']!,
                    to: s.uri.queryParameters['to']!,
                  ),
                ),
              ],
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/me',
              builder: (_, _) => const MeScreen(),
              routes: [
                GoRoute(
                  path: 'ai',
                  builder: (_, _) => const AiConnectionsScreen(),
                  routes: [
                    GoRoute(path: 'setup', builder: (_, _) => const GatewaySetupScreen()),
                    GoRoute(path: 'file', builder: (_, _) => const AiFileScreen()),
                    GoRoute(
                      path: 'proposal/:id',
                      builder: (_, s) => ProposalScreen(id: s.pathParameters['id']!),
                    ),
                  ],
                ),
                GoRoute(path: 'health', builder: (_, _) => const HealthScreen()),
                GoRoute(path: 'backup', builder: (_, _) => const BackupScreen()),
                GoRoute(path: 'body', builder: (_, _) => const BodyScreen()),
                GoRoute(path: 'updates', builder: (_, _) => const AppUpdatesScreen()),
                GoRoute(path: 'data', builder: (_, _) => const DataScreen()),
                GoRoute(path: 'privacy', builder: (_, _) => const PrivacyScreen()),
                GoRoute(path: 'training', builder: (_, _) => const TrainingScreen()),
              ],
            ),
          ],
        ),
      ],
    ),
    // First-run setup, without the tab bar (launch review Block 2).
    GoRoute(
      path: '/welcome',
      parentNavigatorKey: rootNavigatorKey,
      pageBuilder: (_, s) => SetupPage(key: s.pageKey, child: const WelcomeScreen()),
    ),
    // A metric's drill-down, opened from a chart or a card on any tab.
    // Above the tabs, so Back returns to where the user tapped.
    GoRoute(
      path: '/trend/:metric',
      parentNavigatorKey: rootNavigatorKey,
      builder: (_, s) =>
          MetricScreen(metric: TrendMetric.values.asNameMap()[s.pathParameters['metric']] ?? TrendMetric.steps),
    ),
    // How a number is worked out, from any tab.
    GoRoute(path: '/how', parentNavigatorKey: rootNavigatorKey, builder: (_, _) => const MethodsScreen()),
    GoRoute(
      path: '/how/:id',
      parentNavigatorKey: rootNavigatorKey,
      builder: (_, s) => MethodScreen(id: s.pathParameters['id']!),
    ),
    // The live workout is a focused full-screen flow without the tab bar.
    GoRoute(
      path: '/live/:id',
      parentNavigatorKey: rootNavigatorKey,
      pageBuilder: (_, s) => FloodPage(
        key: s.pageKey,
        child: LiveSessionScreen(id: s.pathParameters['id']!),
      ),
    ),
    // A run, walk, or ride being recorded: full screen, like a live workout.
    GoRoute(
      path: '/track/:id',
      parentNavigatorKey: rootNavigatorKey,
      pageBuilder: (_, s) => FloodPage(
        key: s.pageKey,
        child: TrackScreen(id: s.pathParameters['id']!),
      ),
    ),
    // Guides opened from a workout. They sit above the live screen; pushing
    // a tab route from there would switch tabs and hide the guide.
    GoRoute(
      path: '/learn/guide/:id',
      parentNavigatorKey: rootNavigatorKey,
      builder: (_, s) => ExercisePage(catalogId: s.pathParameters['id']!, fromWorkout: true),
    ),
    GoRoute(
      path: '/learn/move/:id',
      parentNavigatorKey: rootNavigatorKey,
      builder: (_, s) => ExercisePage(catalogId: '$libraryPrefix${s.pathParameters['id']}', fromWorkout: true),
    ),
  ],
);
