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
import 'package:sudo_lift/features/home/home_screen.dart';
import 'package:sudo_lift/features/onboarding/onboarding_screen.dart';
import 'package:sudo_lift/features/plan/routine_engine.dart';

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

void main() {
  late AppDatabase db;

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    final rawCatalog = await File('assets/data/exercises.json').readAsString();
    await ExerciseSeeder.seedFromJsonString(db, rawCatalog);

    await db.profileDao.upsertProfile(
      UserProfilesCompanion.insert(
        age: 30,
        sex: BiologicalSex.male,
        heightCm: 180,
        weightKg: 80,
        activityLevel: ActivityLevel.moderatelyActive,
        goal: FitnessGoal.maintain,
        daysPerWeek: 3,
        activeEnvironment: TrainingEnvironment.gym,
        gymEquipmentJson: encodeEquipmentTags(kDefaultGymEquipment),
        homeEquipmentJson: encodeEquipmentTags(kDefaultHomeEquipment),
        unitSystem: const Value<UnitSystem>(UnitSystem.metric),
        updatedAt: DateTime(2026, 12, 30, 8, 0),
      ),
    );

    final catalog = await db.exerciseDao.getAllExercises();
    final gymPlan = RoutineEngine.generatePlan(
      daysPerWeek: 3,
      environment: TrainingEnvironment.gym,
      availableEquipment: kDefaultGymEquipment.toSet(),
      catalog: catalog,
    );
    final p1 = await db.planDao.saveGeneratedPlan(
      gymPlan,
      setActive: true,
      createdAt: DateTime(2026, 12, 20),
    );
    await db.planDao.insertSetupRun(
      source: SetupRunSource.onboarding,
      planId: p1,
      planName: gymPlan.name,
      splitType: gymPlan.splitType,
      environment: gymPlan.environment,
      daysPerWeek: 3,
      goal: FitnessGoal.maintain,
      activityLevel: ActivityLevel.moderatelyActive,
      weightKg: 80,
      targetCalories: 2600,
      proteinG: 144,
      equipment: kDefaultGymEquipment,
      createdAt: DateTime(2026, 12, 20),
    );

    final homePlan = RoutineEngine.generatePlan(
      daysPerWeek: 3,
      environment: TrainingEnvironment.home,
      availableEquipment: kDefaultHomeEquipment.toSet(),
      catalog: catalog,
    );
    final p2 = await db.planDao.saveGeneratedPlan(
      homePlan,
      setActive: true,
      createdAt: DateTime(2026, 12, 25),
    );
    await db.planDao.insertSetupRun(
      source: SetupRunSource.environmentSwitch,
      planId: p2,
      planName: homePlan.name,
      splitType: homePlan.splitType,
      environment: homePlan.environment,
      daysPerWeek: 3,
      goal: FitnessGoal.cut,
      activityLevel: ActivityLevel.moderatelyActive,
      weightKg: 79,
      targetCalories: 2200,
      proteinG: 142,
      equipment: kDefaultHomeEquipment,
      createdAt: DateTime(2026, 12, 25),
    );

    final sessionId = await db.workoutDao.startSession(
      planId: p2,
      dayLabel: 'Full Body A',
      environmentUsed: TrainingEnvironment.home,
      startedAt: DateTime(2026, 12, 29, 10, 0),
      exercises: const <StartSessionExerciseInput>[
        StartSessionExerciseInput(
          sortOrder: 0,
          movementPattern: MovementPattern.horizontalPush,
          exerciseId: 'push_up',
          targetSets: 1,
          repMin: 10,
          repMax: 15,
          restSeconds: 60,
        ),
      ],
    );
    await db.workoutDao.discardSession(sessionId);
    await db.profileDao.insertWeightLog(
      weightKg: 79,
      recordedAt: DateTime(2026, 12, 29, 7, 0),
      note: 'Morning weigh-in',
    );
    await db.nutritionDao.addEntry(
      dateIso: '2026-12-28',
      label: 'Chicken salad',
      calories: 550,
      proteinG: 48,
      createdAt: DateTime(2026, 12, 28, 12, 30),
    );
  });

  tearDown(() async {
    await db.close();
  });

  testWidgets(
    'Home tab shows settings, setup runs, all activities, clear dialog, '
    'and re-run setup flow',
    (WidgetTester tester) async {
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
      await _pumpUntilFound(
        tester,
        find.byKey(const Key('today_next_workout_card')),
      );
      await tester.pumpAndSettle();

      // Switch to Home tab.
      final navBar = find.byType(NavigationBar);
      await tester.tap(find.descendant(of: navBar, matching: find.text('Home')));
      await _pumpUntilFound(
        tester,
        find.byKey(const Key('home_quick_settings_card')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(HomeScreen), findsOneWidget);

      // Quick settings toggle updates unit system in Drift.
      final imperialSegment = find.descendant(
        of: find.byKey(const Key('home_unit_segmented')),
        matching: find.text('Imperial'),
      );
      await tester.ensureVisible(imperialSegment);
      await tester.tap(imperialSegment);
      await tester.pumpAndSettle();
      expect((await db.profileDao.getProfile())!.unitSystem, UnitSystem.imperial);

      final homeList = find.descendant(
        of: find.byType(HomeScreen),
        matching: find.byType(Scrollable),
      ).first;

      // Setup runs card lists both runs (Active + Archived).
      final setupCard = find.byKey(const Key('home_setup_runs_card'));
      await tester.scrollUntilVisible(setupCard, 250, scrollable: homeList);
      await tester.pumpAndSettle();
      expect(find.text('Active'), findsOneWidget);
      expect(find.text('Archived'), findsOneWidget);

      // All Previous Activities lists workout (discarded), weight, and nutrition.
      final searchField = find.byKey(const Key('home_activity_search_field'));
      await tester.scrollUntilVisible(searchField, 250, scrollable: homeList);
      await tester.pumpAndSettle();
      final nutritionTile = find.byKey(const Key('home_activity_nutrition_2026-12-28'));
      await tester.scrollUntilVisible(nutritionTile, 200, scrollable: homeList);
      await tester.pumpAndSettle();
      expect(find.textContaining('Discarded'), findsOneWidget);
      expect(find.textContaining('Morning weigh-in'), findsOneWidget);
      expect(find.textContaining('Chicken salad'), findsOneWidget);

      // Filter to Nutrition only.
      final nutritionFilter = find.byKey(const Key('home_filter_nutrition'));
      await tester.scrollUntilVisible(nutritionFilter, -200, scrollable: homeList);
      await tester.tap(nutritionFilter);
      await tester.pumpAndSettle();
      expect(find.textContaining('Chicken salad'), findsOneWidget);
      expect(find.textContaining('Morning weigh-in'), findsNothing);

      // Open selective Clear Data dialog and clear nutrition entries.
      final clearBtn = find.byKey(const Key('home_clear_data_button'));
      await tester.scrollUntilVisible(clearBtn, 250, scrollable: homeList);
      await tester.tap(clearBtn);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('clear_option_nutrition')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('home_clear_data_confirm_button')));
      await tester.pumpAndSettle();
      expect(await db.nutritionDao.getEntriesForDate('2026-12-28'), isEmpty);
      expect(await db.workoutDao.getAllSessions(), hasLength(1));

      // Re-run Setup opens OnboardingScreen without redirecting back to /today.
      final rerunBtn = find.byKey(const Key('home_rerun_setup_bottom_button'));
      await tester.scrollUntilVisible(rerunBtn, 250, scrollable: homeList);
      await tester.tap(rerunBtn);
      await _pumpUntilFound(tester, find.byType(OnboardingScreen));
      await tester.pumpAndSettle();
      expect(find.byType(OnboardingScreen), findsOneWidget);
      expect(find.text('Re-run Setup'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    },
  );
}
