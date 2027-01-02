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

  test('catalog upgrade leaves custom exercise rows completely intact',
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

    // Insert a custom exercise with a unique ID and one colliding with a seeded ID.
    const customUnique = ExerciseItem(
      id: 'custom_cable_fly',
      name: 'My Cable Fly',
      movementPattern: MovementPattern.horizontalPush,
      primaryMuscle: 'Chest',
      requiredEquipment: <EquipmentTag>[EquipmentTag.cables],
      priority: 50,
      isCompound: false,
      isBodyweight: false,
      defaultRepMin: 12,
      defaultRepMax: 15,
      defaultRestSeconds: 60,
      cues: 'Keep a slight bend in elbows.',
      isCustom: true,
    );
    await db.exerciseDao.insertCustomExercise(customUnique);

    final decoded = jsonDecode(rawJson) as Map<String, dynamic>;
    final baseCatalog = ExerciseCatalog.fromJson(decoded);
    // Simulate a future catalog v2 that happens to introduce an entry with the same ID.
    final v2Catalog = baseCatalog.copyWith(
      catalogVersion: 2,
      exercises: <ExerciseItem>[
        ...baseCatalog.exercises,
        customUnique.copyWith(
          name: 'Seeded Overwrite Attempt',
          cues: 'Should not overwrite custom row!',
          isCustom: false,
        ),
      ],
    );

    final upserted = await ExerciseSeeder.syncFromCatalog(db, v2Catalog);
    expect(upserted, 56);

    final fetched = await db.exerciseDao.getExerciseById('custom_cable_fly');
    expect(fetched, isNotNull);
    expect(fetched!.isCustom, isTrue);
    expect(fetched.name, 'My Cable Fly');
    expect(fetched.cues, 'Keep a slight bend in elbows.');
  });

  test('custom exercise CRUD, soft-archive when referenced, hard-delete when unreferenced',
      () async {
    final rawJson = await loadTestExerciseCatalogJson();
    await ExerciseSeeder.seedFromJsonString(db, rawJson);

    const unreferenced = ExerciseItem(
      id: 'custom_temp_curl',
      name: 'Temp Curl',
      movementPattern: MovementPattern.biceps,
      primaryMuscle: 'Biceps',
      requiredEquipment: <EquipmentTag>[EquipmentTag.dumbbells],
      priority: 50,
      isCompound: false,
      isBodyweight: false,
      defaultRepMin: 10,
      defaultRepMax: 12,
      defaultRestSeconds: 60,
      cues: 'Strict form.',
      isCustom: true,
    );
    await db.exerciseDao.insertCustomExercise(unreferenced);

    // Update custom exercise.
    await db.exerciseDao.updateCustomExercise(
      unreferenced.copyWith(name: 'Strict Temp Curl', defaultRepMax: 15),
    );
    final updated = await db.exerciseDao.getExerciseById(unreferenced.id);
    expect(updated!.name, 'Strict Temp Curl');
    expect(updated.defaultRepMax, 15);
    expect(updated.isCustom, isTrue);

    // Hard-delete when unreferenced.
    final wasDeleted =
        await db.exerciseDao.deleteOrArchiveCustomExercise(unreferenced.id);
    expect(wasDeleted, isTrue);
    expect(await db.exerciseDao.getExerciseById(unreferenced.id), isNull);

    // Insert referenced custom exercise and save it inside a plan.
    const referenced = ExerciseItem(
      id: 'custom_belt_squat',
      name: 'Belt Squat',
      movementPattern: MovementPattern.kneeDominant,
      primaryMuscle: 'Quads',
      requiredEquipment: <EquipmentTag>[EquipmentTag.machines],
      priority: 50,
      isCompound: true,
      isBodyweight: false,
      defaultRepMin: 8,
      defaultRepMax: 12,
      defaultRestSeconds: 120,
      cues: 'Drive through full foot.',
      isCustom: true,
    );
    await db.exerciseDao.insertCustomExercise(referenced);

    final planId = await db.planDao.saveGeneratedPlan(
      const GeneratedPlan(
        name: 'Custom Plan',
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
                movementPattern: MovementPattern.kneeDominant,
                exerciseId: 'custom_belt_squat',
                exerciseName: 'Belt Squat',
                targetSets: 3,
                repMin: 8,
                repMax: 12,
                restSeconds: 120,
              ),
            ],
          ),
        ],
      ),
    );

    // Deleting a referenced custom exercise soft-archives it instead.
    final deletedRef =
        await db.exerciseDao.deleteOrArchiveCustomExercise(referenced.id);
    expect(deletedRef, isFalse);

    final stillThere = await db.exerciseDao.getExerciseById(referenced.id);
    expect(stillThere, isNotNull);
    expect(stillThere!.isArchived, isTrue);

    // Default queries exclude archived exercises; includeArchived includes them.
    final activeIds =
        (await db.exerciseDao.getAllExercises()).map((e) => e.id).toSet();
    expect(activeIds.contains(referenced.id), isFalse);
    final allIds = (await db.exerciseDao.getAllExercises(includeArchived: true))
        .map((e) => e.id)
        .toSet();
    expect(allIds.contains(referenced.id), isTrue);

    // Foreign key reference in the plan remains intact.
    final plan = await db.planDao.getPlanById(planId);
    expect(plan!.days.single.exercises.single.exercise.id, referenced.id);

    // Unarchiving makes it visible again.
    await db.exerciseDao.setCustomExerciseArchived(
      referenced.id,
      archived: false,
    );
    final activeAfterRestore =
        (await db.exerciseDao.getAllExercises()).map((e) => e.id).toSet();
    expect(activeAfterRestore.contains(referenced.id), isTrue);
  });
}
