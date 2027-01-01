import 'dart:io';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sudo_lift/app.dart';
import 'package:sudo_lift/core/database/app_database.dart';
import 'package:sudo_lift/core/database/daos/workout_dao.dart';
import 'package:sudo_lift/core/database/exercise_seeder.dart';
import 'package:sudo_lift/core/database/tables.dart';
import 'package:sudo_lift/core/domain/models/enums.dart';
import 'package:sudo_lift/core/platform/rest_notification_service.dart';
import 'package:sudo_lift/core/platform/wakelock_service.dart';
import 'package:sudo_lift/core/providers/core_providers.dart';
import 'package:sudo_lift/core/theme/app_theme.dart';
import 'package:sudo_lift/features/analytics/exercise_progress_screen.dart';
import 'package:sudo_lift/features/analytics/workout_history_screen.dart';
import 'package:sudo_lift/features/plan/routine_engine.dart';

Future<void> _pumpUntilFound(
  WidgetTester tester,
  Finder finder, {
  int maxPumps = 50,
}) async {
  for (var i = 0; i < maxPumps; i++) {
    await tester.pump(const Duration(milliseconds: 50));
    if (finder.evaluate().isNotEmpty) return;
  }
}

Future<void> _unmountAndFlush(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(Duration.zero);
}

Future<void> _seedProfile(
  AppDatabase db, {
  UnitSystem unitSystem = UnitSystem.metric,
}) async {
  await db.profileDao.upsertProfile(
    UserProfilesCompanion.insert(
      age: 30,
      sex: BiologicalSex.male,
      heightCm: 180.0,
      weightKg: 80.0,
      activityLevel: ActivityLevel.moderatelyActive,
      goal: FitnessGoal.maintain,
      daysPerWeek: 4,
      activeEnvironment: TrainingEnvironment.gym,
      gymEquipmentJson: encodeEquipmentTags(kDefaultGymEquipment),
      homeEquipmentJson: encodeEquipmentTags(kDefaultHomeEquipment),
      unitSystem: Value<UnitSystem>(unitSystem),
      catalogVersion: const Value<int>(1),
      updatedAt: DateTime.now(),
    ),
  );
}

Future<int> _seedCompletedSession(
  AppDatabase db, {
  required String dayLabel,
  required TrainingEnvironment environment,
  required DateTime completedAt,
  String exerciseId = 'barbell_bench_press',
  MovementPattern pattern = MovementPattern.horizontalPush,
  double weightKg = 80.0,
  int reps = 8,
  int sets = 1,
}) async {
  final sessionId = await db.workoutDao.startSession(
    dayLabel: dayLabel,
    environmentUsed: environment,
    startedAt: completedAt.subtract(const Duration(minutes: 30)),
    exercises: <StartSessionExerciseInput>[
      StartSessionExerciseInput(
        sortOrder: 0,
        movementPattern: pattern,
        exerciseId: exerciseId,
        targetSets: sets,
        repMin: 6,
        repMax: 10,
        restSeconds: 120,
      ),
    ],
  );
  final detail = (await db.workoutDao.getSessionDetail(sessionId))!;
  for (final s in detail.exercises.first.sets) {
    await db.workoutDao.updateLoggedSet(
      setId: s.id,
      weightKg: weightKg,
      reps: reps,
      isCompleted: true,
      completedAt: completedAt,
    );
  }
  await db.workoutDao.finishSession(sessionId, completedAt: completedAt);
  return sessionId;
}

Widget _wrapWithApp(AppDatabase db, Widget child) {
  return ProviderScope(
    overrides: [
      appDatabaseProvider.overrideWithValue(db),
      catalogSyncProvider.overrideWith((Ref ref) async {}),
    ],
    child: MaterialApp(
      theme: AppTheme.light(),
      home: child,
    ),
  );
}

void main() {
  late AppDatabase db;

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    final rawCatalog = await File('assets/data/exercises.json').readAsString();
    await ExerciseSeeder.seedFromJsonString(db, rawCatalog);
  });

  tearDown(() async {
    await db.close();
  });

  testWidgets('WorkoutHistoryScreen shows empty states when no workouts exist',
      (WidgetTester tester) async {
    await _seedProfile(db);

    await tester.pumpWidget(_wrapWithApp(db, const WorkoutHistoryScreen()));
    await _pumpUntilFound(tester, find.text('No completed workouts yet.'));
    expect(find.text('No completed workouts yet.'), findsOneWidget);

    await tester.tap(find.byKey(const Key('analytics_tab_prs')));
    await tester.pumpAndSettle();
    expect(find.text('No personal records yet.'), findsOneWidget);

    await tester.tap(find.byKey(const Key('analytics_tab_weekly')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('weekly_volume_chart_empty')), findsOneWidget);
    expect(find.text('No completed sets logged yet this week.'), findsOneWidget);

    await _unmountAndFlush(tester);
  });

  testWidgets(
      'WorkoutHistoryScreen paginates, filters by environment, shows PR Board '
      'and Weekly tabs in imperial lbs', (WidgetTester tester) async {
    await _seedProfile(db, unitSystem: UnitSystem.imperial);
    final now = DateTime.now();

    // Seed 22 sessions (20 Gym, 2 Home) to verify pagination (page size 20).
    for (var i = 0; i < 20; i++) {
      await _seedCompletedSession(
        db,
        dayLabel: 'Upper A',
        environment: TrainingEnvironment.gym,
        completedAt: now.subtract(Duration(hours: (i + 1) * 6)),
        weightKg: 80.0 + (i == 0 ? 10.0 : 0.0),
        reps: 8,
      );
    }
    for (var i = 0; i < 2; i++) {
      await _seedCompletedSession(
        db,
        dayLabel: 'Home Core',
        environment: TrainingEnvironment.home,
        completedAt: now.subtract(Duration(days: 20 + i)),
        exerciseId: 'push_up',
        weightKg: 0,
        reps: 20,
      );
    }

    await tester.pumpWidget(_wrapWithApp(db, const WorkoutHistoryScreen()));
    await _pumpUntilFound(tester, find.textContaining('lbs vol'));
    await tester.pumpAndSettle();

    // Imperial formatting should render lbs instead of kg.
    expect(find.textContaining('lbs vol'), findsWidgets);

    // Scroll to the bottom of the vertical ListView to see pagination footer.
    final listScrollable = find.descendant(
      of: find.byType(ListView),
      matching: find.byType(Scrollable),
    );
    await tester.scrollUntilVisible(
      find.byKey(const Key('history_load_more_button')),
      400,
      scrollable: listScrollable,
    );
    await tester.pumpAndSettle();
    expect(find.text('Showing 20 of 22'), findsOneWidget);
    expect(find.byKey(const Key('history_load_more_button')), findsOneWidget);

    // Load page 2.
    await tester.tap(find.byKey(const Key('history_load_more_button')));
    await _pumpUntilFound(tester, find.text('Showing 22 of 22'));
    await tester.scrollUntilVisible(
      find.text('Showing 22 of 22'),
      400,
      scrollable: listScrollable,
    );
    expect(find.text('Showing 22 of 22'), findsOneWidget);

    // Filter to Home only.
    await tester.tap(find.byKey(const Key('history_filter_env_home')));
    await _pumpUntilFound(tester, find.text('Showing 2 of 2'));
    expect(find.text('Showing 2 of 2'), findsOneWidget);

    // PR Board tab.
    await tester.tap(find.byKey(const Key('analytics_tab_prs')));
    await _pumpUntilFound(
      tester,
      find.byKey(const Key('pr_board_item_barbell_bench_press')),
    );
    expect(
      find.byKey(const Key('pr_board_recent_barbell_bench_press')),
      findsOneWidget,
    );
    expect(find.textContaining('lbs'), findsWidgets);

    // Weekly tab.
    await tester.tap(find.byKey(const Key('analytics_tab_weekly')));
    await tester.pumpAndSettle();
    await _pumpUntilFound(tester, find.byKey(const Key('weekly_kpi_card')));
    await tester.pumpAndSettle();
    expect(find.text('Chest'), findsOneWidget);

    await tester.ensureVisible(find.text('Pattern'));
    await tester.tap(find.text('Pattern'));
    await tester.pumpAndSettle();
    expect(find.text('Horizontal Push'), findsOneWidget);

    await _unmountAndFlush(tester);
  });

  testWidgets(
      'ExerciseProgressScreen renders empty chart for 0 and 1 sessions, and '
      'populated toggleable chart for 2+ sessions in imperial lbs',
      (WidgetTester tester) async {
    await _seedProfile(db, unitSystem: UnitSystem.imperial);

    // 0 sessions.
    await tester.pumpWidget(
      _wrapWithApp(
        db,
        const ExerciseProgressScreen(exerciseId: 'barbell_bench_press'),
      ),
    );
    await _pumpUntilFound(tester, find.byKey(const Key('trend_line_chart_empty')));
    expect(find.byKey(const Key('trend_line_chart_empty')), findsOneWidget);
    expect(
      find.byKey(const Key('exercise_progress_empty_sessions')),
      findsOneWidget,
    );
    await _unmountAndFlush(tester);

    // 1 session.
    await _seedCompletedSession(
      db,
      dayLabel: 'Upper A',
      environment: TrainingEnvironment.gym,
      completedAt: DateTime(2026, 12, 20, 10),
      weightKg: 80,
      reps: 8,
    );
    await tester.pumpWidget(
      _wrapWithApp(
        db,
        const ExerciseProgressScreen(exerciseId: 'barbell_bench_press'),
      ),
    );
    await _pumpUntilFound(tester, find.byKey(const Key('trend_line_chart_empty')));
    expect(find.byKey(const Key('trend_line_chart_empty')), findsOneWidget);
    expect(find.textContaining('176.5 lbs'), findsWidgets);
    await _unmountAndFlush(tester);

    // 2 sessions.
    await _seedCompletedSession(
      db,
      dayLabel: 'Upper B',
      environment: TrainingEnvironment.gym,
      completedAt: DateTime(2026, 12, 27, 10),
      weightKg: 90,
      reps: 6,
    );
    await tester.pumpWidget(
      _wrapWithApp(
        db,
        const ExerciseProgressScreen(exerciseId: 'barbell_bench_press'),
      ),
    );
    await _pumpUntilFound(
      tester,
      find.byKey(const Key('trend_line_chart_populated')),
    );
    expect(find.byKey(const Key('trend_line_chart_populated')), findsOneWidget);

    await tester.tap(find.text('e1RM'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('trend_line_chart_populated')), findsOneWidget);

    await tester.tap(find.text('Volume'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('trend_line_chart_populated')), findsOneWidget);

    await _unmountAndFlush(tester);
  });

  testWidgets(
      'Router navigates from Today View All -> WorkoutHistoryScreen and '
      'from SessionDetailScreen -> ExerciseProgressScreen',
      (WidgetTester tester) async {
    await _seedProfile(db, unitSystem: UnitSystem.metric);
    final catalog = await db.exerciseDao.getAllExercises();
    final generated = RoutineEngine.generatePlan(
      daysPerWeek: 4,
      environment: TrainingEnvironment.gym,
      availableEquipment: kDefaultGymEquipment.toSet(),
      catalog: catalog,
    );
    await db.planDao.saveGeneratedPlan(generated, setActive: true);

    final sessionId = await _seedCompletedSession(
      db,
      dayLabel: 'Upper A',
      environment: TrainingEnvironment.gym,
      completedAt: DateTime.now().subtract(const Duration(hours: 2)),
      weightKg: 85,
      reps: 8,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          catalogSyncProvider.overrideWith((Ref ref) async {}),
          restNotificationServiceProvider.overrideWithValue(
            const NoOpRestNotificationService(),
          ),
          wakelockServiceProvider.overrideWithValue(const NoOpWakelockService()),
        ],
        child: const SudoLiftApp(),
      ),
    );
    await _pumpUntilFound(
      tester,
      find.byKey(const Key('today_view_all_history_button')),
    );
    await tester.ensureVisible(
      find.byKey(const Key('today_view_all_history_button')),
    );
    await tester.tap(find.byKey(const Key('today_view_all_history_button')));
    await _pumpUntilFound(tester, find.byType(WorkoutHistoryScreen));
    expect(find.byType(WorkoutHistoryScreen), findsOneWidget);

    // Open session detail from history.
    await _pumpUntilFound(tester, find.byKey(Key('history_session_$sessionId')));
    await tester.tap(find.byKey(Key('history_session_$sessionId')));
    await _pumpUntilFound(
      tester,
      find.byKey(const Key('session_detail_exercise_progress_barbell_bench_press')),
    );

    // Open exercise progress from session detail.
    await tester.tap(
      find.byKey(const Key('session_detail_exercise_progress_barbell_bench_press')),
    );
    await _pumpUntilFound(tester, find.byType(ExerciseProgressScreen));
    expect(find.byType(ExerciseProgressScreen), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(ExerciseProgressScreen),
        matching: find.text('Barbell Bench Press'),
      ),
      findsOneWidget,
    );

    await _unmountAndFlush(tester);
  });
}
