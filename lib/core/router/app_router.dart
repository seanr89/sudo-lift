import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/analytics/exercise_progress_screen.dart';
import '../../features/analytics/workout_history_screen.dart';
import '../../features/exercises/exercise_detail_screen.dart';
import '../../features/exercises/exercise_library_screen.dart';
import '../../features/home/home_screen.dart';
import '../../features/nutrition/meal_entry_sheet.dart';
import '../../features/nutrition/nutrition_screen.dart';
import '../../features/onboarding/onboarding_screen.dart';
import '../../features/plan/plan_screen.dart';
import '../../features/profile/profile_screen.dart';
import '../../features/today/session_detail_screen.dart';
import '../../features/today/today_screen.dart';
import '../../features/workouts/workout_screen.dart';
import '../providers/core_providers.dart';

/// Named route paths for Sudo Lift.
abstract final class AppRoutes {
  static const String onboarding = '/onboarding';
  static const String setupRerun = '/onboarding?rerun=true';
  static const String home = '/home';
  static const String today = '/today';
  static const String history = '/today/history';
  static const String plan = '/plan';
  static const String calories = '/calories';
  static const String profile = '/profile';
  static const String exercises = '/exercises';

  static String sessionDetail(int sessionId) => '/today/history/$sessionId';
  static String exerciseDetail(String exerciseId) => '/exercises/$exerciseId';
  static String exerciseProgress(String exerciseId) => '/exercise/$exerciseId';
  static String workout(int sessionId) => '/workout/$sessionId';
}

/// Notifies [GoRouter] to re-evaluate redirects when auth/profile state changes
/// without recreating the router instance.
final class _ProfileRefreshListenable extends ChangeNotifier {
  void refresh() => notifyListeners();
}

final appRouterProvider = Provider<GoRouter>((Ref ref) {
  final rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'root');
  final refreshListenable = _ProfileRefreshListenable();

  ref.listen<AsyncValue<bool>>(
    profileExistsProvider,
    (AsyncValue<bool>? previous, AsyncValue<bool> next) {
      if (previous?.hasValue != next.hasValue || previous?.value != next.value) {
        refreshListenable.refresh();
      }
    },
  );

  final router = GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: AppRoutes.today,
    refreshListenable: refreshListenable,
    redirect: (BuildContext context, GoRouterState state) {
      final profileState = ref.read(profileExistsProvider);
      if (profileState.isLoading || profileState.hasError) {
        return null;
      }

      final exists = profileState.value ?? false;
      final location = state.matchedLocation;
      final isRerun = state.uri.queryParameters['rerun'] == 'true';

      if (!exists && location != AppRoutes.onboarding) {
        return AppRoutes.onboarding;
      }
      if (exists && location == AppRoutes.onboarding && !isRerun) {
        return AppRoutes.today;
      }
      return null;
    },
    routes: <RouteBase>[
      GoRoute(
        path: AppRoutes.onboarding,
        name: 'onboarding',
        builder: (BuildContext context, GoRouterState state) =>
            OnboardingScreen(
          isRerun: state.uri.queryParameters['rerun'] == 'true',
        ),
      ),
      StatefulShellRoute.indexedStack(
        builder: (
          BuildContext context,
          GoRouterState state,
          StatefulNavigationShell navigationShell,
        ) {
          return _AppNavigationShell(navigationShell: navigationShell);
        },
        branches: <StatefulShellBranch>[
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: AppRoutes.home,
                name: 'home',
                builder: (BuildContext context, GoRouterState state) =>
                    const HomeScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: AppRoutes.today,
                name: 'today',
                builder: (BuildContext context, GoRouterState state) =>
                    TodayScreen(
                  onQuickLog: () => showMealEntrySheet(
                    context,
                    initialDate: DateTime.now(),
                  ),
                ),
                routes: <RouteBase>[
                  GoRoute(
                    path: 'history',
                    name: 'workout-history',
                    builder: (BuildContext context, GoRouterState state) =>
                        const WorkoutHistoryScreen(),
                  ),
                  GoRoute(
                    path: 'history/:sessionId',
                    name: 'session-detail',
                    redirect: (BuildContext context, GoRouterState state) {
                      final sessionId =
                          int.tryParse(state.pathParameters['sessionId'] ?? '');
                      if (sessionId == null) {
                        return AppRoutes.today;
                      }
                      return null;
                    },
                    builder: (BuildContext context, GoRouterState state) {
                      final sessionId =
                          int.tryParse(state.pathParameters['sessionId'] ?? '');
                      if (sessionId == null) {
                        return TodayScreen(
                          onQuickLog: () => showMealEntrySheet(
                            context,
                            initialDate: DateTime.now(),
                          ),
                        );
                      }
                      return SessionDetailScreen(sessionId: sessionId);
                    },
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: AppRoutes.plan,
                name: 'plan',
                builder: (BuildContext context, GoRouterState state) =>
                    const PlanScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: AppRoutes.calories,
                name: 'calories',
                builder: (BuildContext context, GoRouterState state) =>
                    const NutritionScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: AppRoutes.profile,
                name: 'profile',
                builder: (BuildContext context, GoRouterState state) =>
                    const ProfileScreen(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        parentNavigatorKey: rootNavigatorKey,
        path: AppRoutes.exercises,
        name: 'exercises',
        builder: (BuildContext context, GoRouterState state) =>
            const ExerciseLibraryScreen(),
      ),
      GoRoute(
        parentNavigatorKey: rootNavigatorKey,
        path: '/exercises/:exerciseId',
        name: 'exercise-detail',
        builder: (BuildContext context, GoRouterState state) {
          final exerciseId = state.pathParameters['exerciseId'] ?? '';
          return ExerciseDetailScreen(exerciseId: exerciseId);
        },
      ),
      GoRoute(
        parentNavigatorKey: rootNavigatorKey,
        path: '/exercise/:exerciseId',
        name: 'exercise-progress',
        builder: (BuildContext context, GoRouterState state) {
          final exerciseId = state.pathParameters['exerciseId'] ?? '';
          return ExerciseProgressScreen(exerciseId: exerciseId);
        },
      ),
      GoRoute(
        parentNavigatorKey: rootNavigatorKey,
        path: '/workout/:sessionId',
        name: 'workout',
        redirect: (BuildContext context, GoRouterState state) {
          final sessionId =
              int.tryParse(state.pathParameters['sessionId'] ?? '');
          if (sessionId == null) {
            return AppRoutes.today;
          }
          return null;
        },
        builder: (BuildContext context, GoRouterState state) {
          final sessionId =
              int.tryParse(state.pathParameters['sessionId'] ?? '');
          if (sessionId == null) {
            return TodayScreen(
              onQuickLog: () => showMealEntrySheet(
                context,
                initialDate: DateTime.now(),
              ),
            );
          }
          return WorkoutScreen(sessionId: sessionId);
        },
      ),
    ],
  );

  ref.onDispose(() {
    router.dispose();
    refreshListenable.dispose();
  });

  return router;
});

class _AppNavigationShell extends StatelessWidget {
  const _AppNavigationShell({required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: navigationShell,
      bottomNavigationBar: NavigationBar(
        selectedIndex: navigationShell.currentIndex,
        onDestinationSelected: (int index) {
          navigationShell.goBranch(
            index,
            initialLocation: index == navigationShell.currentIndex,
          );
        },
        destinations: const <NavigationDestination>[
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.today_outlined),
            selectedIcon: Icon(Icons.today),
            label: 'Today',
          ),
          NavigationDestination(
            icon: Icon(Icons.calendar_view_week_outlined),
            selectedIcon: Icon(Icons.calendar_view_week),
            label: 'Plan',
          ),
          NavigationDestination(
            icon: Icon(Icons.local_fire_department_outlined),
            selectedIcon: Icon(Icons.local_fire_department),
            label: 'Calories',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person),
            label: 'Profile',
          ),
        ],
      ),
    );
  }
}
