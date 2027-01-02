import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/app_database.dart';
import '../../core/database/daos/plan_dao.dart';
import '../../core/database/tables.dart';
import '../../core/domain/models/enums.dart';
import '../../core/providers/core_providers.dart';
import '../nutrition/calorie_calculator.dart';
import 'routine_engine.dart';

/// Streams the currently active [HydratedWorkoutPlan] (or `null` if none).
final activePlanProvider = StreamProvider<HydratedWorkoutPlan?>((Ref ref) {
  return ref.watch(planDaoProvider).watchActivePlan();
});

/// Returns the saved equipment checklist for [environment] from [profile],
/// always including [EquipmentTag.bodyweight].
Set<EquipmentTag> equipmentSetForEnvironment(
  UserProfile profile,
  TrainingEnvironment environment,
) {
  final rawJson = switch (environment) {
    TrainingEnvironment.gym => profile.gymEquipmentJson,
    TrainingEnvironment.home => profile.homeEquipmentJson,
  };
  final tags = decodeEquipmentTags(rawJson);
  return RoutineEngine.effectiveEquipment(tags.toSet());
}

/// Actions for mutating or regenerating workout plans.
final planActionsProvider = Provider<PlanActions>((Ref ref) {
  return PlanActions(ref);
});

final class PlanActions {
  const PlanActions(this._ref);

  final Ref _ref;

  /// Generates and saves a new active plan for [targetEnvironment] using the
  /// user's saved equipment checklist for that environment, archiving the
  /// previous plan while preserving workout history.
  Future<int> switchEnvironment(TrainingEnvironment targetEnvironment) async {
    final profileDao = _ref.read(profileDaoProvider);
    final exerciseDao = _ref.read(exerciseDaoProvider);
    final planDao = _ref.read(planDaoProvider);

    final profile = await profileDao.getProfile();
    if (profile == null) {
      throw StateError('No active user profile found.');
    }

    final catalog = await exerciseDao.getAllExercises();
    if (catalog.isEmpty) {
      throw StateError('Exercise catalog is empty.');
    }

    final availableEquipment = equipmentSetForEnvironment(
      profile,
      targetEnvironment,
    );

    final generated = RoutineEngine.generatePlan(
      daysPerWeek: profile.daysPerWeek,
      environment: targetEnvironment,
      availableEquipment: availableEquipment,
      catalog: catalog,
    );

    final newPlanId = await planDao.saveGeneratedPlan(
      generated,
      setActive: true,
    );

    final targets = CalorieCalculator.calculate(
      age: profile.age,
      sex: profile.sex,
      heightCm: profile.heightCm,
      weightKg: profile.weightKg,
      activityLevel: profile.activityLevel,
      goal: profile.goal,
    );
    await planDao.insertSetupRun(
      source: SetupRunSource.environmentSwitch,
      planId: newPlanId,
      planName: generated.name,
      splitType: generated.splitType,
      environment: generated.environment,
      daysPerWeek: generated.daysPerWeek,
      goal: profile.goal,
      activityLevel: profile.activityLevel,
      weightKg: profile.weightKg,
      targetCalories: targets.targetCalories,
      proteinG: targets.proteinG,
      equipment: availableEquipment,
    );

    await profileDao.updateProfile(
      UserProfilesCompanion(
        activeEnvironment: Value<TrainingEnvironment>(targetEnvironment),
        updatedAt: Value<DateTime>(DateTime.now()),
      ),
    );

    return newPlanId;
  }

  /// Refreshes the active plan using the user's current `daysPerWeek`,
  /// `activeEnvironment`, and corresponding equipment checklist.
  Future<int> regeneratePlan() async {
    final profileDao = _ref.read(profileDaoProvider);
    final exerciseDao = _ref.read(exerciseDaoProvider);
    final planDao = _ref.read(planDaoProvider);

    final profile = await profileDao.getProfile();
    if (profile == null) {
      throw StateError('No active user profile found.');
    }

    final catalog = await exerciseDao.getAllExercises();
    if (catalog.isEmpty) {
      throw StateError('Exercise catalog is empty.');
    }

    final environment = profile.activeEnvironment;
    final availableEquipment = equipmentSetForEnvironment(profile, environment);

    final generated = RoutineEngine.generatePlan(
      daysPerWeek: profile.daysPerWeek,
      environment: environment,
      availableEquipment: availableEquipment,
      catalog: catalog,
    );

    final newPlanId = await planDao.saveGeneratedPlan(generated, setActive: true);
    final targets = CalorieCalculator.calculate(
      age: profile.age,
      sex: profile.sex,
      heightCm: profile.heightCm,
      weightKg: profile.weightKg,
      activityLevel: profile.activityLevel,
      goal: profile.goal,
    );
    await planDao.insertSetupRun(
      source: SetupRunSource.planRegenerated,
      planId: newPlanId,
      planName: generated.name,
      splitType: generated.splitType,
      environment: generated.environment,
      daysPerWeek: generated.daysPerWeek,
      goal: profile.goal,
      activityLevel: profile.activityLevel,
      weightKg: profile.weightKg,
      targetCalories: targets.targetCalories,
      proteinG: targets.proteinG,
      equipment: availableEquipment,
    );
    return newPlanId;
  }

  /// Replaces a single exercise slot in the saved workout plan.
  Future<void> swapExercise({
    required int planExerciseId,
    required String newExerciseId,
  }) async {
    await _ref.read(planDaoProvider).swapPlanExercise(
          planExerciseId: planExerciseId,
          newExerciseId: newExerciseId,
        );
  }
}
