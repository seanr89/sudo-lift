import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sudo_lift/core/database/app_database.dart';
import 'package:sudo_lift/core/database/exercise_seeder.dart';
import 'package:sudo_lift/core/database/tables.dart';
import 'package:sudo_lift/core/domain/models/enums.dart';
import 'package:sudo_lift/core/domain/models/exercise_item.dart';
import 'package:sudo_lift/core/domain/models/generated_plan.dart';

import 'test_database_helper.dart';

void main() {
  late AppDatabase db;

  setUp(() async {
    db = await createTestDatabase(seedExercises: false);
  });

  tearDown(() async {
    await db.close();
  });

  test('seeds all 55 exercises from real assets/data/exercises.json', () async {
    final rawJson = await loadTestExerciseCatalogJson();
    final inserted = await ExerciseSeeder.seedFromJsonString(db, rawJson);

    expect(inserted, 55);

    final exercises = await db.exerciseDao.getAllExercises();
    expect(exercises, hasLength(55));

    final squat = await db.exerciseDao.getExerciseById('barbell_back_squat');
    expect(squat, isNotNull);
    expect(squat!.movementPattern, MovementPattern.kneeDominant);
    expect(squat.requiredEquipment, contains(EquipmentTag.barbell));

    // Verify every movement pattern is populated.
    for (final pattern in MovementPattern.values) {
      final matches = await db.exerciseDao.getExercisesByPattern(pattern);
      expect(matches, isNotEmpty, reason: 'Expected exercises for $pattern');
    }
  });

  test('re-seeding is idempotent and skips when already up to date', () async {
    final rawJson = await loadTestExerciseCatalogJson();
    final first = await ExerciseSeeder.seedFromJsonString(db, rawJson);
    final second = await ExerciseSeeder.seedFromJsonString(db, rawJson);

    expect(first, 55);
    expect(second, 0);
    expect(await db.exerciseDao.getAllExercises(), hasLength(55));
  });

  test('catalog version bump upserts cleanly without breaking foreign keys',
      () async {
    final rawJson = await loadTestExerciseCatalogJson();
    await ExerciseSeeder.seedFromJsonString(db, rawJson);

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
        updatedAt: DateTime(2026, 12, 30),
      ),
    );
    await db.profileDao.updateCatalogVersion(1);

    final planId = await db.planDao.saveGeneratedPlan(
      const GeneratedPlan(
        name: 'Full Body (Gym)',
        splitType: SplitType.fullBody,
        environment: TrainingEnvironment.gym,
        daysPerWeek: 3,
        days: <GeneratedPlanDay>[
          GeneratedPlanDay(
            dayIndex: 0,
            label: 'Full Body A',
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
    );

    final decoded = jsonDecode(rawJson) as Map<String, dynamic>;
    final baseCatalog = ExerciseCatalog.fromJson(decoded);
    final updatedSquat = baseCatalog.exercises
        .firstWhere((ExerciseItem e) => e.id == 'barbell_back_squat')
        .copyWith(cues: 'Updated coaching cue for v2.');
    final updatedExercises = baseCatalog.exercises
        .map(
          (ExerciseItem e) => e.id == updatedSquat.id ? updatedSquat : e,
        )
        .toList();

    final v2Catalog = baseCatalog.copyWith(
      catalogVersion: 2,
      exercises: updatedExercises,
    );

    final upserted = await ExerciseSeeder.syncFromCatalog(db, v2Catalog);
    expect(upserted, 55);

    final profile = await db.profileDao.getProfile();
    expect(profile!.catalogVersion, 2);

    // Foreign key reference from plan_exercises remains intact with updated cue.
    final hydratedPlan = await db.planDao.getPlanById(planId);
    expect(hydratedPlan, isNotNull);
    final planEx = hydratedPlan!.days.single.exercises.single;
    expect(planEx.exercise.id, 'barbell_back_squat');
    expect(planEx.exercise.cues, 'Updated coaching cue for v2.');
  });
}
