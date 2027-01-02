import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sudo_lift/core/database/app_database.dart';
import 'package:sudo_lift/core/database/daos/workout_dao.dart';
import 'package:sudo_lift/core/database/tables.dart';
import 'package:sudo_lift/core/domain/backup_codec.dart';
import 'package:sudo_lift/core/domain/models/enums.dart';
import 'package:sudo_lift/core/domain/models/generated_plan.dart';

import 'test_database_helper.dart';

GeneratedPlan _samplePlan(String name, TrainingEnvironment env) {
  return GeneratedPlan(
    name: name,
    splitType: SplitType.fullBody,
    environment: env,
    daysPerWeek: 3,
    days: const <GeneratedPlanDay>[
      GeneratedPlanDay(
        dayIndex: 0,
        label: 'Full Body A',
        exercises: <GeneratedPlanExercise>[
          GeneratedPlanExercise(
            sortOrder: 0,
            movementPattern: MovementPattern.horizontalPush,
            exerciseId: 'barbell_bench_press',
            exerciseName: 'Barbell Bench Press',
            targetSets: 3,
            repMin: 6,
            repMax: 8,
            restSeconds: 120,
          ),
        ],
      ),
    ],
  );
}

void main() {
  late AppDatabase db;

  setUp(() async {
    db = await createTestDatabase();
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
        updatedAt: DateTime(2026, 12, 20),
      ),
    );
  });

  tearDown(() async {
    await db.close();
  });

  test('records setup runs, tracks active vs archived, and clears archived',
      () async {
    final p1 = await db.planDao.saveGeneratedPlan(
      _samplePlan('Full Body (Gym)', TrainingEnvironment.gym),
      setActive: true,
      createdAt: DateTime(2026, 12, 20),
    );
    await db.planDao.insertSetupRun(
      source: SetupRunSource.onboarding,
      planId: p1,
      planName: 'Full Body (Gym)',
      splitType: SplitType.fullBody,
      environment: TrainingEnvironment.gym,
      daysPerWeek: 3,
      goal: FitnessGoal.maintain,
      activityLevel: ActivityLevel.moderatelyActive,
      weightKg: 80,
      targetCalories: 2600,
      proteinG: 144,
      equipment: kDefaultGymEquipment,
      createdAt: DateTime(2026, 12, 20),
    );

    final p2 = await db.planDao.saveGeneratedPlan(
      _samplePlan('Full Body (Home)', TrainingEnvironment.home),
      setActive: true,
      createdAt: DateTime(2026, 12, 25),
    );
    await db.planDao.insertSetupRun(
      source: SetupRunSource.environmentSwitch,
      planId: p2,
      planName: 'Full Body (Home)',
      splitType: SplitType.fullBody,
      environment: TrainingEnvironment.home,
      daysPerWeek: 3,
      goal: FitnessGoal.cut,
      activityLevel: ActivityLevel.moderatelyActive,
      weightKg: 79,
      targetCalories: 2200,
      proteinG: 142,
      equipment: kDefaultHomeEquipment,
      createdAt: DateTime(2026, 12, 25),
    );

    var runs = await db.planDao.getSetupRuns();
    expect(runs, hasLength(2));
    expect(runs.first.setupRun.planId, p2);
    expect(runs.first.isPlanActive, isTrue);
    expect(runs.last.setupRun.planId, p1);
    expect(runs.last.isPlanActive, isFalse);

    // Reactivate first plan.
    await db.planDao.setActivePlan(p1);
    runs = await db.planDao.getSetupRuns();
    expect(runs.first.isPlanActive, isFalse);
    expect(runs.last.isPlanActive, isTrue);

    // Clear archived setup runs + archived plans while keeping active plan.
    await db.planDao.clearArchivedSetupRuns(includeArchivedPlans: true);
    runs = await db.planDao.getSetupRuns();
    expect(runs, hasLength(1));
    expect(runs.single.setupRun.planId, p1);
    expect(await db.planDao.getAllPlans(), hasLength(1));
  });

  test('clearSelectedData removes only chosen categories and keeps profile',
      () async {
    final planId = await db.planDao.saveGeneratedPlan(
      _samplePlan('Full Body (Gym)', TrainingEnvironment.gym),
    );
    await db.planDao.insertSetupRun(
      source: SetupRunSource.onboarding,
      planId: planId,
      planName: 'Full Body (Gym)',
      splitType: SplitType.fullBody,
      environment: TrainingEnvironment.gym,
      daysPerWeek: 3,
      goal: FitnessGoal.maintain,
      activityLevel: ActivityLevel.moderatelyActive,
      weightKg: 80,
      targetCalories: 2600,
      proteinG: 144,
      equipment: kDefaultGymEquipment,
    );
    await db.profileDao.insertWeightLog(weightKg: 79.5, note: 'Test');
    await db.nutritionDao.addEntry(
      dateIso: '2026-12-29',
      label: 'Shake',
      calories: 200,
      proteinG: 30,
    );
    final sessionId = await db.workoutDao.startSession(
      planId: planId,
      dayLabel: 'Full Body A',
      environmentUsed: TrainingEnvironment.gym,
      exercises: const <StartSessionExerciseInput>[
        StartSessionExerciseInput(
          sortOrder: 0,
          movementPattern: MovementPattern.horizontalPush,
          exerciseId: 'barbell_bench_press',
          targetSets: 1,
          repMin: 6,
          repMax: 8,
          restSeconds: 120,
        ),
      ],
    );
    await db.workoutDao.discardSession(sessionId);

    // watchAllSessions includes discarded sessions too.
    expect(await db.workoutDao.getAllSessions(), hasLength(1));

    await db.backupDao.clearSelectedData(
      workouts: true,
      nutrition: true,
    );

    expect(await db.workoutDao.getAllSessions(), isEmpty);
    expect(await db.nutritionDao.getEntriesForDate('2026-12-29'), isEmpty);
    expect(await db.profileDao.getWeightLogs(), hasLength(1));
    expect(await db.planDao.getSetupRuns(), hasLength(1));
    expect(await db.profileDao.getProfile(), isNotNull);
  });

  test('backup v2 round-trips setup_runs and still accepts v1 JSON without it',
      () async {
    final planId = await db.planDao.saveGeneratedPlan(
      _samplePlan('Full Body (Gym)', TrainingEnvironment.gym),
    );
    await db.planDao.insertSetupRun(
      source: SetupRunSource.onboarding,
      planId: planId,
      planName: 'Full Body (Gym)',
      splitType: SplitType.fullBody,
      environment: TrainingEnvironment.gym,
      daysPerWeek: 3,
      goal: FitnessGoal.maintain,
      activityLevel: ActivityLevel.moderatelyActive,
      weightKg: 80,
      targetCalories: 2600,
      proteinG: 144,
      equipment: kDefaultGymEquipment,
    );

    final knownIds = await db.exerciseDao.getKnownExerciseIds();
    final payload = await db.backupDao.readAllUserData();
    expect(payload.backupVersion, 2);
    expect(payload.data.setupRuns, hasLength(1));

    final encoded = BackupCodec.encode(payload);
    final decodedV2 = BackupCodec.decodeAndValidate(
      encoded,
      knownExerciseIds: knownIds,
    );
    expect(decodedV2.isValid, isTrue);
    expect(decodedV2.summary!.setupRunCount, 1);

    // Simulate a legacy v1 backup omitting setup_runs.
    final rawMap = jsonDecode(utf8.decode(encoded)) as Map<String, dynamic>;
    rawMap['backup_version'] = 1;
    (rawMap['data'] as Map<String, dynamic>).remove('setup_runs');
    final v1Bytes = Uint8List.fromList(utf8.encode(jsonEncode(rawMap)));

    final decodedV1 = BackupCodec.decodeAndValidate(
      v1Bytes,
      knownExerciseIds: knownIds,
    );
    expect(decodedV1.isValid, isTrue);
    expect(decodedV1.payload!.data.setupRuns, isEmpty);
    expect(decodedV1.summary!.setupRunCount, 0);
  });
}
