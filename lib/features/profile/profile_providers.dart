import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/database/app_database.dart';
import '../../core/database/daos/workout_dao.dart';
import '../../core/database/tables.dart';
import '../../core/domain/backup_codec.dart';
import '../../core/domain/models/backup_payload.dart';
import '../../core/domain/models/enums.dart';
import '../../core/domain/models/exercise_item.dart';
import '../../core/domain/models/nutrition_targets.dart';
import '../../core/domain/unit_converter.dart';
import '../../core/providers/core_providers.dart';
import '../nutrition/calorie_calculator.dart';
import '../plan/routine_engine.dart';

/// Reactive stream of body-weight log entries ordered newest first.
final weightLogsProvider = StreamProvider<List<WeightLog>>((Ref ref) {
  return ref.watch(profileDaoProvider).watchWeightLogs();
});

/// Live nutrition targets computed from the active [UserProfile].
final profileNutritionTargetsProvider = Provider<NutritionTargets?>((Ref ref) {
  final profile = ref.watch(activeProfileProvider).value;
  if (profile == null) return null;
  return CalorieCalculator.calculate(
    age: profile.age,
    sex: profile.sex,
    heightCm: profile.heightCm,
    weightKg: profile.weightKg,
    activityLevel: profile.activityLevel,
    goal: profile.goal,
  );
});

/// Result returned after saving profile biometrics, activity, goal, or
/// training frequency.
final class ProfileUpdateResult {
  const ProfileUpdateResult({
    required this.daysPerWeekChanged,
    required this.newDaysPerWeek,
    required this.targets,
  });

  final bool daysPerWeekChanged;
  final int newDaysPerWeek;
  final NutritionTargets targets;
}

/// Lightweight UI busy state for asynchronous Profile actions.
final class ProfileControllerState {
  const ProfileControllerState({
    this.isSavingProfile = false,
    this.isLoggingWeight = false,
    this.isExporting = false,
    this.isImporting = false,
    this.isSeeding = false,
    this.isResetting = false,
  });

  final bool isSavingProfile;
  final bool isLoggingWeight;
  final bool isExporting;
  final bool isImporting;
  final bool isSeeding;
  final bool isResetting;

  bool get isBusy =>
      isSavingProfile ||
      isLoggingWeight ||
      isExporting ||
      isImporting ||
      isSeeding ||
      isResetting;

  ProfileControllerState copyWith({
    bool? isSavingProfile,
    bool? isLoggingWeight,
    bool? isExporting,
    bool? isImporting,
    bool? isSeeding,
    bool? isResetting,
  }) {
    return ProfileControllerState(
      isSavingProfile: isSavingProfile ?? this.isSavingProfile,
      isLoggingWeight: isLoggingWeight ?? this.isLoggingWeight,
      isExporting: isExporting ?? this.isExporting,
      isImporting: isImporting ?? this.isImporting,
      isSeeding: isSeeding ?? this.isSeeding,
      isResetting: isResetting ?? this.isResetting,
    );
  }
}

/// Riverpod 3 [Notifier] exposing profile, weight, equipment, preference,
/// backup/restore, and debug actions.
final class ProfileController extends Notifier<ProfileControllerState> {
  static const int minAge = 14;
  static const int maxAge = 100;
  static const double minHeightCm = 120;
  static const double maxHeightCm = 250;
  static const double minWeightKg = 30;
  static const double maxWeightKg = 300;
  static const int minDaysPerWeek = 2;
  static const int maxDaysPerWeek = 6;
  static const int defaultCatalogVersion = 1;

  @override
  ProfileControllerState build() => const ProfileControllerState();

  /// Updates profile biometrics, activity level, goal, and days/week.
  ///
  /// Nutrition targets are recalculated immediately from the saved values.
  /// When [weightKg] changes from the current profile weight, a new
  /// `weight_logs` row is inserted atomically so weight history stays accurate.
  Future<ProfileUpdateResult> updateProfileDetails({
    required int age,
    required BiologicalSex sex,
    required double heightCm,
    required double weightKg,
    required ActivityLevel activityLevel,
    required FitnessGoal goal,
    required int daysPerWeek,
  }) async {
    _setBusy(isSavingProfile: true);
    try {
      final db = ref.read(appDatabaseProvider);
      final current = await db.profileDao.getProfile();
      if (current == null) {
        throw StateError('Cannot update profile before onboarding.');
      }

      final clampedDays = daysPerWeek.clamp(minDaysPerWeek, maxDaysPerWeek);
      final now = DateTime.now();
      final weightChanged = (weightKg - current.weightKg).abs() > 0.05;
      final daysPerWeekChanged = clampedDays != current.daysPerWeek;

      await db.transaction(() async {
        await db.profileDao.updateProfile(
          UserProfilesCompanion(
            age: Value<int>(age),
            sex: Value<BiologicalSex>(sex),
            heightCm: Value<double>(heightCm),
            weightKg: Value<double>(weightKg),
            activityLevel: Value<ActivityLevel>(activityLevel),
            goal: Value<FitnessGoal>(goal),
            daysPerWeek: Value<int>(clampedDays),
            updatedAt: Value<DateTime>(now),
          ),
        );

        if (weightChanged) {
          await db.profileDao.insertWeightLog(
            weightKg: weightKg,
            recordedAt: now,
            note: 'Updated from profile',
          );
        }
      });

      final targets = CalorieCalculator.calculate(
        age: age,
        sex: sex,
        heightCm: heightCm,
        weightKg: weightKg,
        activityLevel: activityLevel,
        goal: goal,
      );

      return ProfileUpdateResult(
        daysPerWeekChanged: daysPerWeekChanged,
        newDaysPerWeek: clampedDays,
        targets: targets,
      );
    } finally {
      _setBusy(isSavingProfile: false);
    }
  }

  /// Regenerates and activates a new workout plan using the current profile's
  /// equipment and training frequency (or explicit overrides).
  Future<int> regenerateActivePlan({
    int? daysPerWeek,
    TrainingEnvironment? environment,
  }) async {
    final db = ref.read(appDatabaseProvider);
    final profile = await db.profileDao.getProfile();
    if (profile == null) {
      throw StateError('Cannot regenerate plan before onboarding.');
    }

    final catalog = await db.exerciseDao.getAllExercises();
    if (catalog.isEmpty) {
      throw StateError('Exercise catalog is empty.');
    }

    final env = environment ?? profile.activeEnvironment;
    final days = (daysPerWeek ?? profile.daysPerWeek)
        .clamp(minDaysPerWeek, maxDaysPerWeek);
    final equipment = _equipmentSetFor(profile, env);

    final plan = RoutineEngine.generatePlan(
      daysPerWeek: days,
      environment: env,
      availableEquipment: equipment,
      catalog: catalog,
    );

    final planId = await db.planDao.saveGeneratedPlan(plan, setActive: true);
    final targets = CalorieCalculator.calculate(
      age: profile.age,
      sex: profile.sex,
      heightCm: profile.heightCm,
      weightKg: profile.weightKg,
      activityLevel: profile.activityLevel,
      goal: profile.goal,
    );
    await db.planDao.insertSetupRun(
      source: SetupRunSource.planRegenerated,
      planId: planId,
      planName: plan.name,
      splitType: plan.splitType,
      environment: plan.environment,
      daysPerWeek: plan.daysPerWeek,
      goal: profile.goal,
      activityLevel: profile.activityLevel,
      weightKg: profile.weightKg,
      targetCalories: targets.targetCalories,
      proteinG: targets.proteinG,
      equipment: equipment,
    );
    return planId;
  }

  /// Inserts a new weight log entry and atomically updates
  /// `user_profiles.weight_kg` so calorie and macro targets react immediately.
  Future<int> logWeight({
    required double weightKg,
    String? note,
    DateTime? recordedAt,
  }) async {
    if (!weightKg.isFinite || weightKg <= 0) {
      throw ArgumentError.value(weightKg, 'weightKg', 'Must be positive');
    }
    _setBusy(isLoggingWeight: true);
    try {
      final trimmedNote = note?.trim();
      return await ref.read(profileDaoProvider).insertWeightLog(
            weightKg: weightKg,
            recordedAt: recordedAt,
            note: (trimmedNote == null || trimmedNote.isEmpty)
                ? null
                : trimmedNote,
          );
    } finally {
      _setBusy(isLoggingWeight: false);
    }
  }

  Future<int> deleteWeightLog(int id) {
    return ref.read(profileDaoProvider).deleteWeightLog(id);
  }

  Future<void> updateEquipment({
    required TrainingEnvironment environment,
    required List<EquipmentTag> equipment,
  }) async {
    final now = DateTime.now();
    final uniqueOrdered = <EquipmentTag>{
      if (environment == TrainingEnvironment.home) EquipmentTag.bodyweight,
      ...equipment,
    }.toList(growable: false);
    final encoded = encodeEquipmentTags(uniqueOrdered);

    final companion = switch (environment) {
      TrainingEnvironment.gym => UserProfilesCompanion(
          gymEquipmentJson: Value<String>(encoded),
          updatedAt: Value<DateTime>(now),
        ),
      TrainingEnvironment.home => UserProfilesCompanion(
          homeEquipmentJson: Value<String>(encoded),
          updatedAt: Value<DateTime>(now),
        ),
    };

    await ref.read(profileDaoProvider).updateProfile(companion);
  }

  Future<void> updateUnitSystem(UnitSystem unitSystem) async {
    await ref.read(profileDaoProvider).updateProfile(
          UserProfilesCompanion(
            unitSystem: Value<UnitSystem>(unitSystem),
            updatedAt: Value<DateTime>(DateTime.now()),
          ),
        );
  }

  Future<void> updateThemeMode(AppThemeMode themeMode) async {
    await ref.read(profileDaoProvider).updateProfile(
          UserProfilesCompanion(
            themeMode: Value<AppThemeMode>(themeMode),
            updatedAt: Value<DateTime>(DateTime.now()),
          ),
        );
  }

  Future<void> updateWakelockEnabled(bool enabled) async {
    await ref.read(profileDaoProvider).updateProfile(
          UserProfilesCompanion(
            wakelockEnabled: Value<bool>(enabled),
            updatedAt: Value<DateTime>(DateTime.now()),
          ),
        );
  }

  /// Exports all 9 user tables as a versioned JSON backup.
  ///
  /// Keeps async work minimal before invoking `BackupFileService.saveJson` so
  /// browser download gesture restrictions are respected on Web.
  Future<String?> exportBackup({DateTime? now}) async {
    _setBusy(isExporting: true);
    try {
      final backupDao = ref.read(backupDaoProvider);
      final fileService = ref.read(backupFileServiceProvider);
      final timestamp = now ?? DateTime.now();
      final payload = await backupDao.readAllUserData(exportedAt: timestamp);
      final bytes = BackupCodec.encode(payload);
      final fileName =
          'sudo-lift-backup-${DateFormat('yyyy-MM-dd').format(timestamp)}.json';
      return await fileService.saveJson(fileName: fileName, bytes: bytes);
    } finally {
      _setBusy(isExporting: false);
    }
  }

  /// Picks a JSON backup file and validates its schema and foreign keys.
  ///
  /// Returns `null` if the user cancelled the file picker.
  Future<BackupValidationResult?> pickAndValidateBackup() async {
    _setBusy(isImporting: true);
    try {
      final fileService = ref.read(backupFileServiceProvider);
      final bytes = await fileService.pickJson();
      if (bytes == null) return null;

      final knownIds = await ref.read(exerciseDaoProvider).getKnownExerciseIds();
      return BackupCodec.decodeAndValidate(
        bytes,
        knownExerciseIds: knownIds,
      );
    } finally {
      _setBusy(isImporting: false);
    }
  }

  /// Atomically replaces all local user tables with [payload] and invalidates
  /// dependent Riverpod providers.
  Future<void> restoreBackup(BackupPayload payload) async {
    _setBusy(isImporting: true);
    try {
      await ref.read(backupDaoProvider).atomicReplaceAll(payload);
      _invalidateUserProviders();
    } finally {
      _setBusy(isImporting: false);
    }
  }

  /// Populates realistic demo data: profile (if missing or updated), 4-day
  /// Upper/Lower plan, 4 completed workouts with progression history (where
  /// exercises hit `rep_max` so progression hints trigger), 7 days of weight
  /// logs, and today's calorie entries.
  Future<void> seedDemoData({DateTime? now}) async {
    _setBusy(isSeeding: true);
    try {
      final db = ref.read(appDatabaseProvider);
      final catalog = await db.exerciseDao.getAllExercises();
      if (catalog.isEmpty) {
        throw StateError(
          'Exercise catalog is empty. Sync exercises before seeding demo data.',
        );
      }

      final referenceNow = now ?? DateTime.now();
      final existingProfile = await db.profileDao.getProfile();
      final gymEquipment = kDefaultGymEquipment.toSet();

      final generatedPlan = RoutineEngine.generatePlan(
        daysPerWeek: 4,
        environment: TrainingEnvironment.gym,
        availableEquipment: gymEquipment,
        catalog: catalog,
      );

      final demoWeights = <double>[79.6, 79.4, 79.1, 79.2, 78.9, 78.7, 78.5];
      final latestWeight = demoWeights.last;

      await db.transaction(() async {
        // 1. Ensure a valid user profile exists (preserving user preferences
        //    if a profile already exists).
        await db.profileDao.upsertProfile(
          UserProfilesCompanion.insert(
            age: 29,
            sex: BiologicalSex.male,
            heightCm: 178,
            weightKg: latestWeight,
            activityLevel: ActivityLevel.moderatelyActive,
            goal: FitnessGoal.leanBulk,
            daysPerWeek: 4,
            activeEnvironment: TrainingEnvironment.gym,
            gymEquipmentJson: encodeEquipmentTags(kDefaultGymEquipment),
            homeEquipmentJson: encodeEquipmentTags(kDefaultHomeEquipment),
            unitSystem: Value<UnitSystem>(
              existingProfile?.unitSystem ?? UnitSystem.metric,
            ),
            themeMode: Value<AppThemeMode>(
              existingProfile?.themeMode ?? AppThemeMode.system,
            ),
            wakelockEnabled: Value<bool>(
              existingProfile?.wakelockEnabled ?? true,
            ),
            catalogVersion: Value<int>(
              existingProfile?.catalogVersion ?? defaultCatalogVersion,
            ),
            updatedAt: referenceNow,
          ),
        );

        // 2. Save 4-day Upper/Lower active plan.
        final planId = await db.planDao.saveGeneratedPlan(
          generatedPlan,
          setActive: true,
          createdAt: referenceNow.subtract(const Duration(days: 10)),
        );
        final demoTargets = CalorieCalculator.calculate(
          age: 29,
          sex: BiologicalSex.male,
          heightCm: 178,
          weightKg: latestWeight,
          activityLevel: ActivityLevel.moderatelyActive,
          goal: FitnessGoal.leanBulk,
        );
        await db.planDao.insertSetupRun(
          source: SetupRunSource.demoSeed,
          planId: planId,
          planName: generatedPlan.name,
          splitType: generatedPlan.splitType,
          environment: generatedPlan.environment,
          daysPerWeek: generatedPlan.daysPerWeek,
          goal: FitnessGoal.leanBulk,
          activityLevel: ActivityLevel.moderatelyActive,
          weightKg: latestWeight,
          targetCalories: demoTargets.targetCalories,
          proteinG: demoTargets.proteinG,
          equipment: gymEquipment,
          createdAt: referenceNow.subtract(const Duration(days: 10)),
        );
        final hydratedPlan = await db.planDao.getPlanById(planId);
        if (hydratedPlan == null || hydratedPlan.days.isEmpty) {
          throw StateError('Failed to hydrate seeded demo plan.');
        }

        // 3. Seed 4 completed workouts cycling through Upper A, Lower A,
        //    Upper B, Lower B. Completing 4 sessions leaves `nextDayIndex == 0`.
        //    All working sets in Day 0 (Upper A) & Day 1 (Lower A) hit repMax
        //    so progression hints trigger immediately.
        final dayOffsets = <int>[9, 7, 4, 2];
        for (var i = 0; i < hydratedPlan.days.length && i < 4; i++) {
          final planDay = hydratedPlan.days[i];
          final startedAt = referenceNow
              .subtract(Duration(days: dayOffsets[i]))
              .copyWith(hour: 18, minute: 0, second: 0, millisecond: 0);
          final completedAt = startedAt.add(const Duration(minutes: 55));

          final inputs = planDay.exercises.map((slot) {
            return StartSessionExerciseInput(
              sortOrder: slot.planExercise.sortOrder,
              movementPattern: slot.planExercise.movementPattern,
              exerciseId: slot.exercise.id,
              targetSets: slot.planExercise.targetSets,
              repMin: slot.planExercise.repMin,
              repMax: slot.planExercise.repMax,
              restSeconds: slot.planExercise.restSeconds,
            );
          }).toList(growable: false);

          final sessionId = await db.workoutDao.startSession(
            planId: planId,
            planDayId: planDay.day.id,
            dayLabel: planDay.day.label,
            environmentUsed: TrainingEnvironment.gym,
            exercises: inputs,
            startedAt: startedAt,
          );

          final detail = await db.workoutDao.getSessionDetail(sessionId);
          if (detail != null) {
            final shouldHitRepMax = i < 2;
            for (final exWithSets in detail.exercises) {
              final demoWeight = _demoWeightFor(exWithSets.exercise);
              final targetReps = shouldHitRepMax
                  ? exWithSets.sessionExercise.repMax
                  : exWithSets.sessionExercise.repMin;
              for (final s in exWithSets.sets) {
                await db.workoutDao.updateLoggedSet(
                  setId: s.id,
                  weightKg: demoWeight,
                  reps: targetReps,
                  isCompleted: true,
                  completedAt: completedAt,
                );
              }
            }
          }

          await db.workoutDao.finishSession(
            sessionId,
            completedAt: completedAt,
          );
        }

        // 4. Seed 7 days of weight logs (oldest 6 days ago to today).
        for (var i = 0; i < demoWeights.length; i++) {
          final daysAgo = demoWeights.length - 1 - i;
          final loggedAt = referenceNow
              .subtract(Duration(days: daysAgo))
              .copyWith(hour: 7, minute: 30, second: 0, millisecond: 0);
          await db.profileDao.insertWeightLog(
            weightKg: demoWeights[i],
            recordedAt: loggedAt,
            note: daysAgo == 0 ? 'Morning weigh-in' : null,
          );
        }

        // 5. Seed today's calorie entries.
        final todayIso = DateFormat('yyyy-MM-dd').format(referenceNow);
        final sampleMeals = <({String label, int calories, int proteinG})>[
          (label: 'Oats & whey protein', calories: 520, proteinG: 42),
          (label: 'Chicken & rice bowl', calories: 680, proteinG: 54),
          (label: 'Greek yogurt & berries', calories: 240, proteinG: 22),
          (label: 'Salmon & roasted potatoes', calories: 640, proteinG: 44),
        ];
        for (var i = 0; i < sampleMeals.length; i++) {
          final meal = sampleMeals[i];
          await db.nutritionDao.addEntry(
            dateIso: todayIso,
            label: meal.label,
            calories: meal.calories,
            proteinG: meal.proteinG,
            createdAt: referenceNow
                .copyWith(hour: 8 + (i * 3), minute: 15, second: 0),
          );
        }
      });

      _invalidateUserProviders();
    } finally {
      _setBusy(isSeeding: false);
    }
  }

  /// Selectively clears user data categories without removing the active
  /// profile row or the static `exercises` catalog.
  Future<void> clearSelectedData({
    bool workouts = false,
    bool nutrition = false,
    bool weights = false,
    bool setupHistory = false,
  }) async {
    _setBusy(isResetting: true);
    try {
      await ref.read(backupDaoProvider).clearSelectedData(
            workouts: workouts,
            nutrition: nutrition,
            weights: weights,
            setupHistory: setupHistory,
          );
      _invalidateUserProviders();
    } finally {
      _setBusy(isResetting: false);
    }
  }

  /// Wipes all 10 user tables (leaving `exercises` intact) so the router
  /// redirects back to `/onboarding`.
  Future<void> resetDatabase() async {
    _setBusy(isResetting: true);
    try {
      await ref.read(backupDaoProvider).resetAllUserData();
      _invalidateUserProviders();
    } finally {
      _setBusy(isResetting: false);
    }
  }

  void _invalidateUserProviders() {
    ref.invalidate(activeProfileProvider);
    ref.invalidate(weightLogsProvider);
    ref.invalidate(allExercisesProvider);
  }

  void _setBusy({
    bool? isSavingProfile,
    bool? isLoggingWeight,
    bool? isExporting,
    bool? isImporting,
    bool? isSeeding,
    bool? isResetting,
  }) {
    if (!ref.mounted) return;
    state = state.copyWith(
      isSavingProfile: isSavingProfile,
      isLoggingWeight: isLoggingWeight,
      isExporting: isExporting,
      isImporting: isImporting,
      isSeeding: isSeeding,
      isResetting: isResetting,
    );
  }

  static Set<EquipmentTag> _equipmentSetFor(
    UserProfile profile,
    TrainingEnvironment env,
  ) {
    final raw = env == TrainingEnvironment.gym
        ? profile.gymEquipmentJson
        : profile.homeEquipmentJson;
    return decodeEquipmentTags(raw).toSet();
  }

  static double _demoWeightFor(ExerciseItem exercise) {
    if (exercise.isBodyweight) return 0.0;
    return switch (exercise.movementPattern) {
      MovementPattern.kneeDominant => exercise.isCompound ? 85.0 : 40.0,
      MovementPattern.hipHinge => exercise.isCompound ? 95.0 : 45.0,
      MovementPattern.horizontalPush => exercise.isCompound ? 70.0 : 25.0,
      MovementPattern.horizontalPull => exercise.isCompound ? 65.0 : 22.5,
      MovementPattern.verticalPush => exercise.isCompound ? 45.0 : 15.0,
      MovementPattern.verticalPull => exercise.isCompound ? 55.0 : 30.0,
      MovementPattern.biceps => 12.5,
      MovementPattern.triceps => 22.5,
      MovementPattern.core => 10.0,
    };
  }
}

final profileControllerProvider =
    NotifierProvider<ProfileController, ProfileControllerState>(
  ProfileController.new,
);

/// Helper formatting helper for backup summaries.
String formatBackupGoal(String? rawGoal) {
  if (rawGoal == null) return 'Unknown';
  try {
    return FitnessGoal.fromDbValue(rawGoal).label;
  } on FormatException {
    return rawGoal;
  }
}

/// Helper formatting helper for backup profile weights.
String formatBackupWeight(double? weightKg, UnitSystem unitSystem) {
  if (weightKg == null) return '—';
  return UnitConverter.formatWeight(weightKg, unitSystem);
}
