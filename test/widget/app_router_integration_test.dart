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
import 'package:sudo_lift/core/domain/models/progression_hint.dart';
import 'package:sudo_lift/core/platform/rest_notification_service.dart';
import 'package:sudo_lift/core/platform/wakelock_service.dart';
import 'package:sudo_lift/core/providers/core_providers.dart';
import 'package:sudo_lift/core/router/app_router.dart';
import 'package:sudo_lift/features/nutrition/nutrition_screen.dart';
import 'package:sudo_lift/features/plan/plan_screen.dart';
import 'package:sudo_lift/features/profile/profile_screen.dart';
import 'package:sudo_lift/features/plan/routine_engine.dart';
import 'package:sudo_lift/features/today/session_detail_screen.dart';
import 'package:sudo_lift/features/today/today_screen.dart';
import 'package:sudo_lift/features/workouts/workout_screen.dart';

Future<void> _pumpUntilFound(
  WidgetTester tester,
  Finder finder, {
  int maxPumps = 40,
}) async {
  for (var i = 0; i < maxPumps; i++) {
    await tester.pump(const Duration(milliseconds: 50));
    if (finder.evaluate().isNotEmpty) return;
  }
}

Future<int> _seedUserPlanAndHistory(AppDatabase db) async {
  await db.profileDao.upsertProfile(
    UserProfilesCompanion.insert(
      age: 29,
      sex: BiologicalSex.male,
      heightCm: 180.0,
      weightKg: 80.0,
      activityLevel: ActivityLevel.moderatelyActive,
      goal: FitnessGoal.maintain,
      daysPerWeek: 4,
      activeEnvironment: TrainingEnvironment.gym,
      gymEquipmentJson: encodeEquipmentTags(kDefaultGymEquipment),
      homeEquipmentJson: encodeEquipmentTags(kDefaultHomeEquipment),
      unitSystem: const Value<UnitSystem>(UnitSystem.metric),
      catalogVersion: const Value<int>(1),
      updatedAt: DateTime(2026, 12, 30, 8, 0),
    ),
  );

  final catalog = await db.exerciseDao.getAllExercises();
  final generated = RoutineEngine.generatePlan(
    daysPerWeek: 4,
    environment: TrainingEnvironment.gym,
    availableEquipment: kDefaultGymEquipment.toSet(),
    catalog: catalog,
  );
  final planId = await db.planDao.saveGeneratedPlan(generated, setActive: true);
  final plan = (await db.planDao.getActivePlan())!;
  final firstDay = plan.days.first;
  final firstSlot = firstDay.exercises.first;

  final completedSessionId = await db.workoutDao.startSession(
    planId: planId,
    planDayId: firstDay.day.id,
    dayLabel: firstDay.day.label,
    environmentUsed: TrainingEnvironment.gym,
    startedAt: DateTime(2026, 12, 29, 9, 0),
    exercises: <StartSessionExerciseInput>[
      StartSessionExerciseInput(
        exerciseId: firstSlot.exercise.id,
        sortOrder: 0,
        movementPattern: firstSlot.planExercise.movementPattern,
        targetSets: 1,
        repMin: firstSlot.planExercise.repMin,
        repMax: firstSlot.planExercise.repMax,
        restSeconds: firstSlot.planExercise.restSeconds,
        prefilledSets: const <LoggedSetSnapshot>[
          LoggedSetSnapshot(
            setNumber: 1,
            weightKg: 60,
            reps: 10,
            isCompleted: false,
          ),
        ],
      ),
    ],
  );
  final hydrated = (await db.workoutDao.getSessionDetail(completedSessionId))!;
  await db.workoutDao.updateLoggedSet(
    setId: hydrated.exercises.first.sets.first.id,
    isCompleted: true,
    completedAt: DateTime(2026, 12, 29, 9, 10),
  );
  await db.workoutDao.finishSession(
    completedSessionId,
    completedAt: DateTime(2026, 12, 29, 9, 45),
  );
  return completedSessionId;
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

  testWidgets(
    'wires all 6 real screens, Quick Log sheet, full-screen workout route, '
    'and invalid sessionId fallback cleanly',
    (WidgetTester tester) async {
      final completedSessionId = await _seedUserPlanAndHistory(db);
      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          catalogSyncProvider.overrideWith((Ref ref) async {}),
          restNotificationServiceProvider.overrideWithValue(
            const NoOpRestNotificationService(),
          ),
          wakelockServiceProvider.overrideWithValue(
            const NoOpWakelockService(),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const SudoLiftApp(),
        ),
      );

      // 1. Lands on real TodayScreen with bottom NavigationBar.
      await _pumpUntilFound(
        tester,
        find.byKey(const Key('today_next_workout_card')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(TodayScreen), findsOneWidget);
      expect(find.byType(NavigationBar), findsOneWidget);

      // 2. Quick Log on TodayScreen opens MealEntrySheet and logs to today.
      final quickLogBtn = find.byKey(const Key('today_quick_log_button'));
      await tester.ensureVisible(quickLogBtn);
      await tester.tap(quickLogBtn);
      await tester.pumpAndSettle();
      expect(find.text('Log Meal'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('meal_sheet_label_field')),
        'Greek Yogurt',
      );
      await tester.enterText(
        find.byKey(const Key('meal_sheet_calories_field')),
        '250',
      );
      await tester.enterText(
        find.byKey(const Key('meal_sheet_protein_field')),
        '24',
      );
      await tester.tap(find.byKey(const Key('meal_sheet_save_button')));
      await tester.pumpAndSettle();
      expect(find.textContaining('250 /'), findsOneWidget);

      // 3. Tapping a recent workout navigates to SessionDetailScreen.
      final recentCard = find.byKey(Key('recent_workout_$completedSessionId'));
      await tester.ensureVisible(recentCard);
      await tester.tap(recentCard);
      await _pumpUntilFound(
        tester,
        find.byKey(const Key('session_detail_summary_card')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(SessionDetailScreen), findsOneWidget);
      expect(find.byType(NavigationBar), findsOneWidget);

      // Navigate back to Today.
      container.read(appRouterProvider).pop();
      await tester.pumpAndSettle();
      expect(find.byType(TodayScreen), findsOneWidget);

      // 4. Switch bottom nav tabs: Plan, Calories, Profile, back to Today.
      final navBar = find.byType(NavigationBar);
      await tester.tap(find.descendant(of: navBar, matching: find.text('Plan')));
      await tester.pumpAndSettle();
      expect(find.byType(PlanScreen), findsOneWidget);

      await tester.tap(
        find.descendant(of: navBar, matching: find.text('Calories')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(NutritionScreen), findsOneWidget);
      expect(find.text('Greek Yogurt'), findsOneWidget);

      await tester.tap(
        find.descendant(of: navBar, matching: find.text('Profile')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(ProfileScreen), findsOneWidget);

      await tester.tap(
        find.descendant(of: navBar, matching: find.text('Today')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(TodayScreen), findsOneWidget);

      // 5. Invalid sessionId routes safely fall back to TodayScreen.
      container.read(appRouterProvider).go('/today/history/not-an-int');
      await tester.pumpAndSettle();
      expect(find.byType(TodayScreen), findsOneWidget);
      expect(find.byType(NavigationBar), findsOneWidget);

      container.read(appRouterProvider).go('/workout/not-an-int');
      await tester.pumpAndSettle();
      expect(find.byType(TodayScreen), findsOneWidget);
      expect(find.byType(NavigationBar), findsOneWidget);

      // 6. Start Workout opens full-screen WorkoutScreen hiding bottom nav.
      final startBtn = find.byKey(const Key('today_start_workout_button'));
      await tester.ensureVisible(startBtn);
      await tester.tap(startBtn);
      await _pumpUntilFound(tester, find.byType(WorkoutScreen));
      await tester.pumpAndSettle();
      expect(find.byType(WorkoutScreen), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);

      // Unmount widget tree and flush Drift timers.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    },
  );
}
