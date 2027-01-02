import 'package:flutter_test/flutter_test.dart';
import 'package:sudo_lift/core/database/app_database.dart';
import 'package:sudo_lift/core/database/daos/workout_dao.dart';
import 'package:sudo_lift/core/database/tables.dart';
import 'package:sudo_lift/core/domain/models/backup_payload.dart';
import 'package:sudo_lift/core/domain/models/enums.dart';
import 'package:sudo_lift/core/domain/models/exercise_item.dart';
import 'package:sudo_lift/core/domain/models/generated_plan.dart';
import 'package:sudo_lift/core/domain/models/progression_hint.dart';

import 'test_database_helper.dart';

Future<void> _populateAllNineUserTables(AppDatabase db) async {
  await db.profileDao.upsertProfile(
    UserProfilesCompanion.insert(
      age: 32,
      sex: BiologicalSex.female,
      heightCm: 168.5,
      weightKg: 64.2,
      activityLevel: ActivityLevel.veryActive,
      goal: FitnessGoal.leanBulk,
      daysPerWeek: 4,
      activeEnvironment: TrainingEnvironment.gym,
      gymEquipmentJson: encodeEquipmentTags(kDefaultGymEquipment),
      homeEquipmentJson: encodeEquipmentTags(kDefaultHomeEquipment),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(1798000000123),
    ),
  );

  await db.profileDao.insertWeightLog(
    weightKg: 64.2,
    recordedAt: DateTime.fromMillisecondsSinceEpoch(1798000000456),
    note: 'Baseline',
  );

  final planId = await db.planDao.saveGeneratedPlan(
    const GeneratedPlan(
      name: 'Upper / Lower (Gym)',
      splitType: SplitType.upperLower,
      environment: TrainingEnvironment.gym,
      daysPerWeek: 4,
      days: <GeneratedPlanDay>[
        GeneratedPlanDay(
          dayIndex: 0,
          label: 'Upper A',
          exercises: <GeneratedPlanExercise>[
            GeneratedPlanExercise(
              sortOrder: 0,
              movementPattern: MovementPattern.horizontalPush,
              exerciseId: 'barbell_bench_press',
              exerciseName: 'Barbell Bench Press',
              targetSets: 3,
              repMin: 6,
              repMax: 8,
              restSeconds: 150,
            ),
          ],
        ),
        GeneratedPlanDay(
          dayIndex: 1,
          label: 'Lower A',
          exercises: <GeneratedPlanExercise>[
            GeneratedPlanExercise(
              sortOrder: 0,
              movementPattern: MovementPattern.kneeDominant,
              exerciseId: 'barbell_back_squat',
              exerciseName: 'Barbell Back Squat',
              targetSets: 3,
              repMin: 6,
              repMax: 8,
              restSeconds: 150,
            ),
          ],
        ),
      ],
    ),
    createdAt: DateTime.fromMillisecondsSinceEpoch(1798000100789),
  );

  final plan = (await db.planDao.getPlanById(planId))!;
  final sessionId = await db.workoutDao.startSession(
    planId: planId,
    planDayId: plan.days.first.day.id,
    dayLabel: 'Upper A',
    environmentUsed: TrainingEnvironment.gym,
    startedAt: DateTime.fromMillisecondsSinceEpoch(1798000200321),
    exercises: const <StartSessionExerciseInput>[
      StartSessionExerciseInput(
        sortOrder: 0,
        movementPattern: MovementPattern.horizontalPush,
        exerciseId: 'barbell_bench_press',
        targetSets: 2,
        repMin: 6,
        repMax: 8,
        restSeconds: 150,
        prefilledSets: <LoggedSetSnapshot>[
          LoggedSetSnapshot(
            setNumber: 1,
            weightKg: 50,
            reps: 8,
            isCompleted: false,
          ),
          LoggedSetSnapshot(
            setNumber: 2,
            weightKg: 50,
            reps: 7,
            isCompleted: false,
          ),
        ],
      ),
    ],
  );

  final session = (await db.workoutDao.getSessionDetail(sessionId))!;
  await db.workoutDao.updateLoggedSet(
    setId: session.exercises.first.sets.first.id,
    weightKg: 50,
    reps: 8,
    isCompleted: true,
    completedAt: DateTime.fromMillisecondsSinceEpoch(1798000300654),
  );
  await db.workoutDao.finishSession(
    sessionId,
    completedAt: DateTime.fromMillisecondsSinceEpoch(1798000400987),
  );

  await db.nutritionDao.addEntry(
    dateIso: '2026-12-28',
    label: 'Greek Yogurt',
    calories: 210,
    proteinG: 22,
    createdAt: DateTime.fromMillisecondsSinceEpoch(1798000500111),
  );
}

void main() {
  late AppDatabase db;

  setUp(() async {
    db = await createTestDatabase();
  });

  tearDown(() async {
    await db.close();
  });

  test(
      'export all 9 user tables -> reset DB -> atomic restore preserves exact '
      'row-level equivalence and leaves exercises untouched', () async {
    await _populateAllNineUserTables(db);
    final exerciseCountBefore = (await db.exerciseDao.getAllExercises()).length;

    final exportedAt = DateTime.utc(2026, 12, 30, 12, 0);
    final exported = await db.backupDao.readAllUserData(exportedAt: exportedAt);

    expect(exported.data.userProfile, isNotNull);
    expect(exported.data.weightLogs, hasLength(1));
    expect(exported.data.workoutPlans, hasLength(1));
    expect(exported.data.planDays, hasLength(2));
    expect(exported.data.planExercises, hasLength(2));
    expect(exported.data.workoutSessions, hasLength(1));
    expect(exported.data.sessionExercises, hasLength(1));
    expect(exported.data.loggedSets, hasLength(2));
    expect(exported.data.calorieEntries, hasLength(1));

    await db.backupDao.resetAllUserData();

    final emptySnapshot =
        await db.backupDao.readAllUserData(exportedAt: exportedAt);
    expect(emptySnapshot.data.userProfile, isNull);
    expect(emptySnapshot.data.weightLogs, isEmpty);
    expect(emptySnapshot.data.workoutPlans, isEmpty);
    expect(emptySnapshot.data.planDays, isEmpty);
    expect(emptySnapshot.data.planExercises, isEmpty);
    expect(emptySnapshot.data.workoutSessions, isEmpty);
    expect(emptySnapshot.data.sessionExercises, isEmpty);
    expect(emptySnapshot.data.loggedSets, isEmpty);
    expect(emptySnapshot.data.calorieEntries, isEmpty);
    // Static exercises catalog untouched by reset.
    expect(
      (await db.exerciseDao.getAllExercises()).length,
      exerciseCountBefore,
    );

    await db.backupDao.atomicReplaceAll(exported);

    final reExported =
        await db.backupDao.readAllUserData(exportedAt: exportedAt);
    expect(reExported, equals(exported));
    expect(
      (await db.exerciseDao.getAllExercises()).length,
      exerciseCountBefore,
    );
  });

  test('failed restore rolls back transaction and leaves existing DB untouched',
      () async {
    await _populateAllNineUserTables(db);
    final exportedAt = DateTime.utc(2026, 12, 30, 12, 0);
    final before = await db.backupDao.readAllUserData(exportedAt: exportedAt);

    // Corrupt a plan_exercise to reference a non-existent exercise_id -> FK error.
    final badPlanExercises = before.data.planExercises
        .map(
          (BackupPlanExercise e) => BackupPlanExercise(
            id: e.id,
            planDayId: e.planDayId,
            sortOrder: e.sortOrder,
            movementPattern: e.movementPattern,
            exerciseId: 'does_not_exist_fk_violation',
            targetSets: e.targetSets,
            repMin: e.repMin,
            repMax: e.repMax,
            restSeconds: e.restSeconds,
          ),
        )
        .toList();

    final corruptPayload = before.copyWith(
      data: before.data.copyWith(
        planExercises: badPlanExercises,
      ),
    );

    await expectLater(
      () => db.backupDao.atomicReplaceAll(corruptPayload),
      throwsA(isA<Exception>()),
    );

    final after = await db.backupDao.readAllUserData(exportedAt: exportedAt);
    expect(after, equals(before));
  });

  test('round-trip export -> reset -> restore preserves custom exercises and referencing sessions',
      () async {
    await _populateAllNineUserTables(db);
    final seededCount = (await db.exerciseDao.getAllExercises()).length;

    const customEx = ExerciseItem(
      id: 'custom_cable_row',
      name: 'Single-Arm Cable Row',
      movementPattern: MovementPattern.horizontalPull,
      primaryMuscle: 'Lats',
      requiredEquipment: <EquipmentTag>[EquipmentTag.cables],
      priority: 50,
      isCompound: true,
      isBodyweight: false,
      defaultRepMin: 10,
      defaultRepMax: 12,
      defaultRestSeconds: 90,
      cues: 'Pull elbow to hip.',
      isCustom: true,
    );
    await db.exerciseDao.insertCustomExercise(customEx);

    final planId = await db.planDao.saveGeneratedPlan(
      const GeneratedPlan(
        name: 'Custom Exercise Plan',
        splitType: SplitType.fullBody,
        environment: TrainingEnvironment.gym,
        daysPerWeek: 3,
        days: <GeneratedPlanDay>[
          GeneratedPlanDay(
            dayIndex: 0,
            label: 'Day A',
            exercises: <GeneratedPlanExercise>[
              GeneratedPlanExercise(
                sortOrder: 0,
                movementPattern: MovementPattern.horizontalPull,
                exerciseId: 'custom_cable_row',
                exerciseName: 'Single-Arm Cable Row',
                targetSets: 3,
                repMin: 10,
                repMax: 12,
                restSeconds: 90,
              ),
            ],
          ),
        ],
      ),
    );
    final plan = (await db.planDao.getPlanById(planId))!;
    final sessionId = await db.workoutDao.startSession(
      planId: planId,
      planDayId: plan.days.first.day.id,
      dayLabel: 'Day A',
      environmentUsed: TrainingEnvironment.gym,
      startedAt: DateTime.fromMillisecondsSinceEpoch(1798000600000),
      exercises: const <StartSessionExerciseInput>[
        StartSessionExerciseInput(
          sortOrder: 0,
          movementPattern: MovementPattern.horizontalPull,
          exerciseId: 'custom_cable_row',
          targetSets: 1,
          repMin: 10,
          repMax: 12,
          restSeconds: 90,
        ),
      ],
    );
    final session = (await db.workoutDao.getSessionDetail(sessionId))!;
    await db.workoutDao.updateLoggedSet(
      setId: session.exercises.first.sets.first.id,
      weightKg: 30,
      reps: 12,
      isCompleted: true,
      completedAt: DateTime.fromMillisecondsSinceEpoch(1798000700000),
    );
    await db.workoutDao.finishSession(
      sessionId,
      completedAt: DateTime.fromMillisecondsSinceEpoch(1798000800000),
    );

    final exportedAt = DateTime.utc(2026, 12, 30, 12, 0);
    final exported = await db.backupDao.readAllUserData(exportedAt: exportedAt);
    expect(exported.data.customExercises, hasLength(1));
    expect(exported.data.customExercises.single.id, 'custom_cable_row');

    await db.backupDao.resetAllUserData();
    expect(await db.exerciseDao.getCustomExercises(), isEmpty);
    expect((await db.exerciseDao.getAllExercises()).length, seededCount);

    await db.backupDao.atomicReplaceAll(exported);

    final restored = await db.backupDao.readAllUserData(exportedAt: exportedAt);
    expect(restored, equals(exported));
    final restoredCustom =
        await db.exerciseDao.getExerciseById('custom_cable_row');
    expect(restoredCustom, isNotNull);
    expect(restoredCustom!.isCustom, isTrue);
    expect(restoredCustom.name, 'Single-Arm Cable Row');
  });
}
