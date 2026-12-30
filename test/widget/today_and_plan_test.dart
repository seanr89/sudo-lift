import 'dart:io';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sudo_lift/core/database/app_database.dart';
import 'package:sudo_lift/core/database/daos/workout_dao.dart';
import 'package:sudo_lift/core/database/exercise_seeder.dart';
import 'package:sudo_lift/core/database/tables.dart';
import 'package:sudo_lift/core/domain/models/enums.dart';
import 'package:sudo_lift/core/domain/models/exercise_item.dart';
import 'package:sudo_lift/core/providers/core_providers.dart';
import 'package:sudo_lift/core/theme/app_theme.dart';
import 'package:sudo_lift/features/plan/exercise_swap_sheet.dart';
import 'package:sudo_lift/features/plan/plan_screen.dart';
import 'package:sudo_lift/features/plan/routine_engine.dart';
import 'package:sudo_lift/features/today/session_detail_screen.dart';
import 'package:sudo_lift/features/today/today_providers.dart';
import 'package:sudo_lift/features/today/today_screen.dart';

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

Future<void> _unmountAndFlush(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(Duration.zero);
}

Future<int> _seedProfileAndGymPlan(
  AppDatabase db, {
  UnitSystem unitSystem = UnitSystem.metric,
  List<EquipmentTag> homeEquipment = const <EquipmentTag>[
    EquipmentTag.bodyweight,
  ],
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
      homeEquipmentJson: encodeEquipmentTags(homeEquipment),
      unitSystem: Value<UnitSystem>(unitSystem),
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
  return db.planDao.saveGeneratedPlan(generated, setActive: true);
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

  testWidgets(
    'TodayScreen displays next workout, updates preview on one-session '
    'Gym/Home override without mutating saved plan, and handles quick log & resume',
    (WidgetTester tester) async {
      await _seedProfileAndGymPlan(
        db,
        homeEquipment: const <EquipmentTag>[EquipmentTag.bodyweight],
      );

      final todayIso = formatLocalDateIso(DateTime.now());
      await db.nutritionDao.addEntry(
        dateIso: todayIso,
        label: 'Oats & whey',
        calories: 550,
        proteinG: 42,
      );

      final originalPlan = (await db.planDao.getActivePlan())!;
      final originalFirstDayExercises = originalPlan.days.first.exercises
          .map((e) => e.exercise.id)
          .toList();
      final originalFirstDayNames = originalPlan.days.first.exercises
          .map((e) => e.exercise.name)
          .toList();

      var quickLogTapped = false;

      await tester.pumpWidget(
        _wrapWithApp(
          db,
          TodayScreen(onQuickLog: () => quickLogTapped = true),
        ),
      );
      await _pumpUntilFound(
        tester,
        find.text('Day 1 of 4 · ${originalPlan.days.first.day.label}'),
      );
      await tester.pumpAndSettle();

      // Verify initial next workout card & original gym exercises.
      expect(
        find.text('Day 1 of 4 · ${originalPlan.days.first.day.label}'),
        findsOneWidget,
      );
      expect(find.text(originalFirstDayNames.first), findsOneWidget);
      expect(find.byKey(const Key('today_resume_banner')), findsNothing);

      // Verify nutrition summary & + Quick Log callback.
      expect(find.textContaining('550 /'), findsOneWidget);
      expect(find.textContaining('42 /'), findsOneWidget);
      final quickLogBtn = find.byKey(const Key('today_quick_log_button'));
      await tester.ensureVisible(quickLogBtn);
      await tester.tap(quickLogBtn);
      expect(quickLogTapped, isTrue);

      // Toggle one-session override to Home (bodyweight-only equipment).
      final homeChip = find.byKey(const Key('today_env_chip_home'));
      await tester.ensureVisible(homeChip);
      await tester.tap(homeChip);
      await tester.pumpAndSettle();

      expect(find.textContaining('Home today (override)'), findsOneWidget);
      expect(find.text('Swapped'), findsWidgets);

      // Saved plan in Drift must remain completely untouched.
      final afterOverridePlan = (await db.planDao.getActivePlan())!;
      expect(afterOverridePlan.plan.environment, TrainingEnvironment.gym);
      expect(
        afterOverridePlan.days.first.exercises
            .map((e) => e.exercise.id)
            .toList(),
        originalFirstDayExercises,
      );

      // Switching back to Gym restores the original preview.
      await tester.tap(find.byKey(const Key('today_env_chip_gym')));
      await tester.pumpAndSettle();
      expect(find.textContaining('override'), findsNothing);
      expect(find.text(originalFirstDayNames.first), findsOneWidget);

      // Inserting an in_progress session reactively displays the Resume banner.
      await db.workoutDao.startSession(
        planId: originalPlan.plan.id,
        planDayId: originalPlan.days.first.day.id,
        dayLabel: originalPlan.days.first.day.label,
        environmentUsed: TrainingEnvironment.gym,
        exercises: <StartSessionExerciseInput>[
          StartSessionExerciseInput(
            sortOrder: 0,
            movementPattern:
                originalPlan.days.first.exercises.first.planExercise.movementPattern,
            exerciseId: originalPlan.days.first.exercises.first.exercise.id,
            targetSets: 3,
            repMin: 6,
            repMax: 8,
            restSeconds: 120,
          ),
        ],
      );
      await _pumpUntilFound(
        tester,
        find.byKey(const Key('today_resume_banner')),
      );
      expect(find.text('Resume Workout'), findsOneWidget);

      await _unmountAndFlush(tester);
    },
  );

  testWidgets(
    'PlanScreen swaps an exercise via ExerciseSwapSheet and persists in Drift',
    (WidgetTester tester) async {
      await _seedProfileAndGymPlan(db);

      final initialPlan = (await db.planDao.getActivePlan())!;
      final firstDay = initialPlan.days.first;
      final firstSlot = firstDay.exercises.first;

      final catalog = await db.exerciseDao.getAllExercises();
      final candidates = RoutineEngine.listSwapCandidates(
        movementPattern: firstSlot.planExercise.movementPattern,
        currentExerciseId: firstSlot.exercise.id,
        availableEquipment: kDefaultGymEquipment.toSet(),
        catalog: catalog,
      );
      expect(candidates, isNotEmpty);
      final targetExercise = candidates.first;

      await tester.pumpWidget(_wrapWithApp(db, const PlanScreen()));
      await _pumpUntilFound(tester, find.text(initialPlan.plan.name));
      await tester.pumpAndSettle();

      // Header displays split name, frequency, and permanent switcher.
      expect(find.text(initialPlan.plan.name), findsOneWidget);
      expect(find.textContaining('4 days / week'), findsOneWidget);
      expect(find.byKey(const Key('plan_environment_switcher')), findsOneWidget);
      expect(find.text(firstSlot.exercise.name), findsOneWidget);

      // Open ExerciseSwapSheet for the first exercise slot.
      final swapButton = find.byKey(Key('plan_swap_${firstSlot.planExercise.id}'));
      await tester.ensureVisible(swapButton);
      await tester.tap(swapButton);
      await tester.pumpAndSettle();

      expect(find.byType(ExerciseSwapSheet), findsOneWidget);
      expect(find.text('Swap Exercise'), findsOneWidget);

      final candidateCard = find.byKey(
        Key('swap_candidate_${targetExercise.id}'),
      );
      expect(candidateCard, findsOneWidget);
      await tester.tap(candidateCard);
      await tester.pumpAndSettle();

      // Sheet closes and new exercise appears in PlanScreen.
      expect(find.byType(ExerciseSwapSheet), findsNothing);
      expect(find.text(targetExercise.name), findsOneWidget);

      // Verify persistence in Drift.
      final updatedPlan = (await db.planDao.getActivePlan())!;
      final persistedSlot = updatedPlan.days.first.exercises.firstWhere(
        (e) => e.planExercise.id == firstSlot.planExercise.id,
      );
      expect(persistedSlot.exercise.id, targetExercise.id);

      await _unmountAndFlush(tester);
    },
  );

  testWidgets(
    'SessionDetailScreen renders completed sets in user UnitSystem and shows '
    'PR badge only for exercises matching an all-time PR',
    (WidgetTester tester) async {
      await _seedProfileAndGymPlan(db, unitSystem: UnitSystem.metric);

      final catalog = await db.exerciseDao.getAllExercises();
      final ExerciseItem bench = catalog.firstWhere(
        (e) => e.id == 'barbell_bench_press',
      );
      final ExerciseItem row = catalog.firstWhere(
        (e) => e.id == 'barbell_bent_over_row',
      );

      // Earlier session sets a higher row PR (90 kg x 8), lower bench (80 kg x 8).
      final olderSessionId = await db.workoutDao.startSession(
        dayLabel: 'Upper A',
        environmentUsed: TrainingEnvironment.gym,
        startedAt: DateTime(2026, 12, 20, 10, 0),
        exercises: <StartSessionExerciseInput>[
          StartSessionExerciseInput(
            sortOrder: 0,
            movementPattern: bench.movementPattern,
            exerciseId: bench.id,
            targetSets: 1,
            repMin: 6,
            repMax: 8,
            restSeconds: 120,
          ),
          StartSessionExerciseInput(
            sortOrder: 1,
            movementPattern: row.movementPattern,
            exerciseId: row.id,
            targetSets: 1,
            repMin: 6,
            repMax: 8,
            restSeconds: 120,
          ),
        ],
      );
      final olderDetail = (await db.workoutDao.getSessionDetail(olderSessionId))!;
      await db.workoutDao.updateLoggedSet(
        setId: olderDetail.exercises[0].sets.first.id,
        weightKg: 80.0,
        reps: 8,
        isCompleted: true,
        completedAt: DateTime(2026, 12, 20, 10, 15),
      );
      await db.workoutDao.updateLoggedSet(
        setId: olderDetail.exercises[1].sets.first.id,
        weightKg: 90.0,
        reps: 8,
        isCompleted: true,
        completedAt: DateTime(2026, 12, 20, 10, 30),
      );
      await db.workoutDao.finishSession(
        olderSessionId,
        completedAt: DateTime(2026, 12, 20, 10, 45),
      );

      // Target session hits a new bench PR (85 kg x 8), lower row (75 kg x 8).
      final targetSessionId = await db.workoutDao.startSession(
        dayLabel: 'Upper B',
        environmentUsed: TrainingEnvironment.gym,
        startedAt: DateTime(2026, 12, 29, 10, 0),
        exercises: <StartSessionExerciseInput>[
          StartSessionExerciseInput(
            sortOrder: 0,
            movementPattern: bench.movementPattern,
            exerciseId: bench.id,
            targetSets: 1,
            repMin: 6,
            repMax: 8,
            restSeconds: 120,
          ),
          StartSessionExerciseInput(
            sortOrder: 1,
            movementPattern: row.movementPattern,
            exerciseId: row.id,
            targetSets: 1,
            repMin: 6,
            repMax: 8,
            restSeconds: 120,
          ),
        ],
      );
      final targetDetail = (await db.workoutDao.getSessionDetail(targetSessionId))!;
      await db.workoutDao.updateLoggedSet(
        setId: targetDetail.exercises[0].sets.first.id,
        weightKg: 85.0,
        reps: 8,
        isCompleted: true,
        completedAt: DateTime(2026, 12, 29, 10, 15),
      );
      await db.workoutDao.updateLoggedSet(
        setId: targetDetail.exercises[1].sets.first.id,
        weightKg: 75.0,
        reps: 8,
        isCompleted: true,
        completedAt: DateTime(2026, 12, 29, 10, 30),
      );
      await db.workoutDao.finishSession(
        targetSessionId,
        completedAt: DateTime(2026, 12, 29, 10, 45),
      );

      await tester.pumpWidget(
        _wrapWithApp(db, SessionDetailScreen(sessionId: targetSessionId)),
      );
      await _pumpUntilFound(
        tester,
        find.byKey(const Key('session_detail_summary_card')),
      );
      await tester.pumpAndSettle();

      // Summary metadata and logged sets formatted in metric kg.
      expect(find.text('Upper B'), findsWidgets);
      expect(find.text('Gym'), findsOneWidget);
      expect(find.text('2'), findsWidgets); // 2 completed sets / 2 exercises
      expect(find.text('1280 kg'), findsOneWidget); // (85*8) + (75*8) = 1280
      expect(find.text('85 kg'), findsOneWidget);
      expect(find.text('75 kg'), findsOneWidget);

      // PR badge appears on bench only (not row).
      expect(find.byKey(Key('pr_badge_${bench.id}')), findsOneWidget);
      expect(find.byKey(Key('pr_badge_${row.id}')), findsNothing);

      await _unmountAndFlush(tester);
    },
  );
}
