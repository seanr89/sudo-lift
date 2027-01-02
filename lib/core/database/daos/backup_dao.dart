import 'package:drift/drift.dart';

import '../../domain/models/backup_payload.dart';
import '../../domain/models/enums.dart';
import '../app_database.dart';
import '../tables.dart';

part 'backup_dao.g.dart';

@DriftAccessor(
  tables: <Type>[
    UserProfiles,
    WeightLogs,
    WorkoutPlans,
    PlanDays,
    PlanExercises,
    WorkoutSessions,
    SessionExercises,
    LoggedSets,
    CalorieEntries,
    SetupRuns,
    Exercises,
  ],
)
class BackupDao extends DatabaseAccessor<AppDatabase> with _$BackupDaoMixin {
  BackupDao(super.db);

  /// Snapshots all user tables (including user-defined custom exercises)
  /// inside a single read transaction.
  ///
  /// Seeded static `exercises` catalog rows are intentionally excluded.
  Future<BackupPayload> readAllUserData({DateTime? exportedAt}) {
    final timestamp = (exportedAt ?? DateTime.now()).toUtc();
    return transaction(() async {
      final profileRow = await (select(userProfiles)
            ..orderBy(<OrderingTerm Function($UserProfilesTable)>[
              ($UserProfilesTable t) => OrderingTerm.asc(t.id),
            ])
            ..limit(1))
          .getSingleOrNull();

      final weightRows = await (select(weightLogs)
            ..orderBy(<OrderingTerm Function($WeightLogsTable)>[
              ($WeightLogsTable t) => OrderingTerm.asc(t.id),
            ]))
          .get();

      final planRows = await (select(workoutPlans)
            ..orderBy(<OrderingTerm Function($WorkoutPlansTable)>[
              ($WorkoutPlansTable t) => OrderingTerm.asc(t.id),
            ]))
          .get();

      final dayRows = await (select(planDays)
            ..orderBy(<OrderingTerm Function($PlanDaysTable)>[
              ($PlanDaysTable t) => OrderingTerm.asc(t.id),
            ]))
          .get();

      final planExerciseRows = await (select(planExercises)
            ..orderBy(<OrderingTerm Function($PlanExercisesTable)>[
              ($PlanExercisesTable t) => OrderingTerm.asc(t.id),
            ]))
          .get();

      final sessionRows = await (select(workoutSessions)
            ..orderBy(<OrderingTerm Function($WorkoutSessionsTable)>[
              ($WorkoutSessionsTable t) => OrderingTerm.asc(t.id),
            ]))
          .get();

      final sessionExerciseRows = await (select(sessionExercises)
            ..orderBy(<OrderingTerm Function($SessionExercisesTable)>[
              ($SessionExercisesTable t) => OrderingTerm.asc(t.id),
            ]))
          .get();

      final setRows = await (select(loggedSets)
            ..orderBy(<OrderingTerm Function($LoggedSetsTable)>[
              ($LoggedSetsTable t) => OrderingTerm.asc(t.id),
            ]))
          .get();

      final calorieRows = await (select(calorieEntries)
            ..orderBy(<OrderingTerm Function($CalorieEntriesTable)>[
              ($CalorieEntriesTable t) => OrderingTerm.asc(t.id),
            ]))
          .get();

      final setupRunRows = await (select(setupRuns)
            ..orderBy(<OrderingTerm Function($SetupRunsTable)>[
              ($SetupRunsTable t) => OrderingTerm.asc(t.id),
            ]))
          .get();

      final customExerciseRows = await (select(exercises)
            ..where(($ExercisesTable t) => t.isCustom.equals(true))
            ..orderBy(<OrderingTerm Function($ExercisesTable)>[
              ($ExercisesTable t) => OrderingTerm.asc(t.id),
            ]))
          .get();

      return BackupPayload(
        backupVersion: kBackupVersion,
        app: kBackupAppName,
        exportedAtIso: timestamp.toIso8601String(),
        data: BackupData(
          userProfile: profileRow == null
              ? null
              : BackupUserProfile(
                  id: profileRow.id,
                  age: profileRow.age,
                  sex: profileRow.sex.dbValue,
                  heightCm: profileRow.heightCm,
                  weightKg: profileRow.weightKg,
                  activityLevel: profileRow.activityLevel.dbValue,
                  goal: profileRow.goal.dbValue,
                  daysPerWeek: profileRow.daysPerWeek,
                  activeEnvironment: profileRow.activeEnvironment.dbValue,
                  gymEquipmentJson: profileRow.gymEquipmentJson,
                  homeEquipmentJson: profileRow.homeEquipmentJson,
                  unitSystem: profileRow.unitSystem.dbValue,
                  themeMode: profileRow.themeMode.dbValue,
                  wakelockEnabled: profileRow.wakelockEnabled,
                  catalogVersion: profileRow.catalogVersion,
                  updatedAt: profileRow.updatedAt.millisecondsSinceEpoch,
                ),
          weightLogs: weightRows
              .map(
                (WeightLog r) => BackupWeightLog(
                  id: r.id,
                  weightKg: r.weightKg,
                  recordedAt: r.recordedAt.millisecondsSinceEpoch,
                  note: r.note,
                ),
              )
              .toList(growable: false),
          workoutPlans: planRows
              .map(
                (WorkoutPlan r) => BackupWorkoutPlan(
                  id: r.id,
                  name: r.name,
                  splitType: r.splitType.dbValue,
                  environment: r.environment.dbValue,
                  daysPerWeek: r.daysPerWeek,
                  nextDayIndex: r.nextDayIndex,
                  isActive: r.isActive,
                  createdAt: r.createdAt.millisecondsSinceEpoch,
                ),
              )
              .toList(growable: false),
          planDays: dayRows
              .map(
                (PlanDay r) => BackupPlanDay(
                  id: r.id,
                  planId: r.planId,
                  dayIndex: r.dayIndex,
                  label: r.label,
                ),
              )
              .toList(growable: false),
          planExercises: planExerciseRows
              .map(
                (PlanExercise r) => BackupPlanExercise(
                  id: r.id,
                  planDayId: r.planDayId,
                  sortOrder: r.sortOrder,
                  movementPattern: r.movementPattern.dbValue,
                  exerciseId: r.exerciseId,
                  targetSets: r.targetSets,
                  repMin: r.repMin,
                  repMax: r.repMax,
                  restSeconds: r.restSeconds,
                ),
              )
              .toList(growable: false),
          workoutSessions: sessionRows
              .map(
                (WorkoutSession r) => BackupWorkoutSession(
                  id: r.id,
                  planId: r.planId,
                  planDayId: r.planDayId,
                  dayLabel: r.dayLabel,
                  environmentUsed: r.environmentUsed.dbValue,
                  status: r.status.dbValue,
                  startedAt: r.startedAt.millisecondsSinceEpoch,
                  completedAt: r.completedAt?.millisecondsSinceEpoch,
                  restEndEpochMs: r.restEndEpochMs,
                ),
              )
              .toList(growable: false),
          sessionExercises: sessionExerciseRows
              .map(
                (SessionExercise r) => BackupSessionExercise(
                  id: r.id,
                  sessionId: r.sessionId,
                  sortOrder: r.sortOrder,
                  movementPattern: r.movementPattern.dbValue,
                  exerciseId: r.exerciseId,
                  targetSets: r.targetSets,
                  repMin: r.repMin,
                  repMax: r.repMax,
                  restSeconds: r.restSeconds,
                ),
              )
              .toList(growable: false),
          loggedSets: setRows
              .map(
                (LoggedSet r) => BackupLoggedSet(
                  id: r.id,
                  sessionId: r.sessionId,
                  sessionExerciseId: r.sessionExerciseId,
                  exerciseId: r.exerciseId,
                  setNumber: r.setNumber,
                  weightKg: r.weightKg,
                  reps: r.reps,
                  isCompleted: r.isCompleted,
                  completedAt: r.completedAt?.millisecondsSinceEpoch,
                ),
              )
              .toList(growable: false),
          calorieEntries: calorieRows
              .map(
                (CalorieEntry r) => BackupCalorieEntry(
                  id: r.id,
                  dateIso: r.dateIso,
                  label: r.label,
                  calories: r.calories,
                  proteinG: r.proteinG,
                  createdAt: r.createdAt.millisecondsSinceEpoch,
                ),
              )
              .toList(growable: false),
          setupRuns: setupRunRows
              .map(
                (SetupRun r) => BackupSetupRun(
                  id: r.id,
                  source: r.source.dbValue,
                  planId: r.planId,
                  planName: r.planName,
                  splitType: r.splitType.dbValue,
                  environment: r.environment.dbValue,
                  daysPerWeek: r.daysPerWeek,
                  goal: r.goal.dbValue,
                  activityLevel: r.activityLevel.dbValue,
                  weightKg: r.weightKg,
                  targetCalories: r.targetCalories,
                  proteinG: r.proteinG,
                  equipmentJson: r.equipmentJson,
                  createdAt: r.createdAt.millisecondsSinceEpoch,
                ),
              )
              .toList(growable: false),
          customExercises: customExerciseRows
              .map(
                (Exercise r) => BackupCustomExercise(
                  id: r.id,
                  name: r.name,
                  movementPattern: r.movementPattern.dbValue,
                  primaryMuscle: r.primaryMuscle,
                  requiredEquipmentJson: r.requiredEquipmentJson,
                  priority: r.priority,
                  isCompound: r.isCompound,
                  isBodyweight: r.isBodyweight,
                  defaultRepMin: r.defaultRepMin,
                  defaultRepMax: r.defaultRepMax,
                  defaultRestSeconds: r.defaultRestSeconds,
                  cues: r.cues,
                  isArchived: r.isArchived,
                ),
              )
              .toList(growable: false),
        ),
      );
    });
  }

  /// Atomically deletes all user tables (and custom exercises) in FK-safe
  /// order and inserts all rows from [payload] inside a single SQLite
  /// transaction.
  ///
  /// Seeded static `exercises` catalog rows are left untouched. If any insert
  /// fails (for example due to a foreign key violation), the entire
  /// transaction rolls back and existing data stays intact.
  Future<void> atomicReplaceAll(BackupPayload payload) {
    final data = payload.data;
    return transaction(() async {
      await _deleteAllUserTables();

      final profile = data.userProfile;
      if (profile != null) {
        await into(userProfiles).insert(
          UserProfilesCompanion.insert(
            id: Value<int>(profile.id),
            age: profile.age,
            sex: BiologicalSex.fromDbValue(profile.sex),
            heightCm: profile.heightCm,
            weightKg: profile.weightKg,
            activityLevel: ActivityLevel.fromDbValue(profile.activityLevel),
            goal: FitnessGoal.fromDbValue(profile.goal),
            daysPerWeek: profile.daysPerWeek,
            activeEnvironment:
                TrainingEnvironment.fromDbValue(profile.activeEnvironment),
            gymEquipmentJson: profile.gymEquipmentJson,
            homeEquipmentJson: profile.homeEquipmentJson,
            unitSystem: Value<UnitSystem>(
              UnitSystem.fromDbValue(profile.unitSystem),
            ),
            themeMode: Value<AppThemeMode>(
              AppThemeMode.fromDbValue(profile.themeMode),
            ),
            wakelockEnabled: Value<bool>(profile.wakelockEnabled),
            catalogVersion: Value<int>(profile.catalogVersion),
            updatedAt: DateTime.fromMillisecondsSinceEpoch(profile.updatedAt),
          ),
        );
      }

      await batch((Batch b) {
        if (data.customExercises.isNotEmpty) {
          b.insertAll(
            exercises,
            data.customExercises
                .map(
                  (BackupCustomExercise r) => ExercisesCompanion.insert(
                    id: r.id,
                    name: r.name,
                    movementPattern: MovementPattern.fromDbValue(
                      r.movementPattern,
                    ),
                    primaryMuscle: r.primaryMuscle,
                    requiredEquipmentJson: r.requiredEquipmentJson,
                    priority: r.priority,
                    isCompound: r.isCompound,
                    isBodyweight: r.isBodyweight,
                    defaultRepMin: r.defaultRepMin,
                    defaultRepMax: r.defaultRepMax,
                    defaultRestSeconds: r.defaultRestSeconds,
                    cues: r.cues,
                    isCustom: const Value<bool>(true),
                    isArchived: Value<bool>(r.isArchived),
                  ),
                )
                .toList(growable: false),
          );
        }

        if (data.weightLogs.isNotEmpty) {
          b.insertAll(
            weightLogs,
            data.weightLogs
                .map(
                  (BackupWeightLog r) => WeightLogsCompanion.insert(
                    id: Value<int>(r.id),
                    weightKg: r.weightKg,
                    recordedAt: DateTime.fromMillisecondsSinceEpoch(
                      r.recordedAt,
                    ),
                    note: Value<String?>(r.note),
                  ),
                )
                .toList(growable: false),
          );
        }

        if (data.workoutPlans.isNotEmpty) {
          b.insertAll(
            workoutPlans,
            data.workoutPlans
                .map(
                  (BackupWorkoutPlan r) => WorkoutPlansCompanion.insert(
                    id: Value<int>(r.id),
                    name: r.name,
                    splitType: SplitType.fromDbValue(r.splitType),
                    environment: TrainingEnvironment.fromDbValue(r.environment),
                    daysPerWeek: r.daysPerWeek,
                    nextDayIndex: Value<int>(r.nextDayIndex),
                    isActive: Value<bool>(r.isActive),
                    createdAt: DateTime.fromMillisecondsSinceEpoch(r.createdAt),
                  ),
                )
                .toList(growable: false),
          );
        }

        if (data.planDays.isNotEmpty) {
          b.insertAll(
            planDays,
            data.planDays
                .map(
                  (BackupPlanDay r) => PlanDaysCompanion.insert(
                    id: Value<int>(r.id),
                    planId: r.planId,
                    dayIndex: r.dayIndex,
                    label: r.label,
                  ),
                )
                .toList(growable: false),
          );
        }

        if (data.planExercises.isNotEmpty) {
          b.insertAll(
            planExercises,
            data.planExercises
                .map(
                  (BackupPlanExercise r) => PlanExercisesCompanion.insert(
                    id: Value<int>(r.id),
                    planDayId: r.planDayId,
                    sortOrder: r.sortOrder,
                    movementPattern: MovementPattern.fromDbValue(
                      r.movementPattern,
                    ),
                    exerciseId: r.exerciseId,
                    targetSets: Value<int>(r.targetSets),
                    repMin: r.repMin,
                    repMax: r.repMax,
                    restSeconds: r.restSeconds,
                  ),
                )
                .toList(growable: false),
          );
        }

        if (data.workoutSessions.isNotEmpty) {
          b.insertAll(
            workoutSessions,
            data.workoutSessions
                .map(
                  (BackupWorkoutSession r) => WorkoutSessionsCompanion.insert(
                    id: Value<int>(r.id),
                    planId: Value<int?>(r.planId),
                    planDayId: Value<int?>(r.planDayId),
                    dayLabel: r.dayLabel,
                    environmentUsed: TrainingEnvironment.fromDbValue(
                      r.environmentUsed,
                    ),
                    status: SessionStatus.fromDbValue(r.status),
                    startedAt: DateTime.fromMillisecondsSinceEpoch(r.startedAt),
                    completedAt: Value<DateTime?>(
                      r.completedAt == null
                          ? null
                          : DateTime.fromMillisecondsSinceEpoch(r.completedAt!),
                    ),
                    restEndEpochMs: Value<int?>(r.restEndEpochMs),
                  ),
                )
                .toList(growable: false),
          );
        }

        if (data.sessionExercises.isNotEmpty) {
          b.insertAll(
            sessionExercises,
            data.sessionExercises
                .map(
                  (BackupSessionExercise r) => SessionExercisesCompanion.insert(
                    id: Value<int>(r.id),
                    sessionId: r.sessionId,
                    sortOrder: r.sortOrder,
                    movementPattern: MovementPattern.fromDbValue(
                      r.movementPattern,
                    ),
                    exerciseId: r.exerciseId,
                    targetSets: r.targetSets,
                    repMin: r.repMin,
                    repMax: r.repMax,
                    restSeconds: r.restSeconds,
                  ),
                )
                .toList(growable: false),
          );
        }

        if (data.loggedSets.isNotEmpty) {
          b.insertAll(
            loggedSets,
            data.loggedSets
                .map(
                  (BackupLoggedSet r) => LoggedSetsCompanion.insert(
                    id: Value<int>(r.id),
                    sessionId: r.sessionId,
                    sessionExerciseId: r.sessionExerciseId,
                    exerciseId: r.exerciseId,
                    setNumber: r.setNumber,
                    weightKg: Value<double>(r.weightKg),
                    reps: Value<int>(r.reps),
                    isCompleted: Value<bool>(r.isCompleted),
                    completedAt: Value<DateTime?>(
                      r.completedAt == null
                          ? null
                          : DateTime.fromMillisecondsSinceEpoch(r.completedAt!),
                    ),
                  ),
                )
                .toList(growable: false),
          );
        }

        if (data.calorieEntries.isNotEmpty) {
          b.insertAll(
            calorieEntries,
            data.calorieEntries
                .map(
                  (BackupCalorieEntry r) => CalorieEntriesCompanion.insert(
                    id: Value<int>(r.id),
                    dateIso: r.dateIso,
                    label: r.label,
                    calories: r.calories,
                    proteinG: r.proteinG,
                    createdAt: DateTime.fromMillisecondsSinceEpoch(r.createdAt),
                  ),
                )
                .toList(growable: false),
          );
        }

        if (data.setupRuns.isNotEmpty) {
          b.insertAll(
            setupRuns,
            data.setupRuns
                .map(
                  (BackupSetupRun r) => SetupRunsCompanion.insert(
                    id: Value<int>(r.id),
                    source: SetupRunSource.fromDbValue(r.source),
                    planId: Value<int?>(r.planId),
                    planName: r.planName,
                    splitType: SplitType.fromDbValue(r.splitType),
                    environment: TrainingEnvironment.fromDbValue(r.environment),
                    daysPerWeek: r.daysPerWeek,
                    goal: FitnessGoal.fromDbValue(r.goal),
                    activityLevel: ActivityLevel.fromDbValue(r.activityLevel),
                    weightKg: r.weightKg,
                    targetCalories: r.targetCalories,
                    proteinG: r.proteinG,
                    equipmentJson: r.equipmentJson,
                    createdAt: DateTime.fromMillisecondsSinceEpoch(r.createdAt),
                  ),
                )
                .toList(growable: false),
          );
        }
      });
    });
  }

  /// Selectively clears user data categories in FK-safe order inside a single
  /// transaction. Preserves the active `user_profiles` row and `exercises`.
  Future<void> clearSelectedData({
    bool workouts = false,
    bool nutrition = false,
    bool weights = false,
    bool setupHistory = false,
  }) {
    return transaction(() async {
      if (workouts) {
        await delete(loggedSets).go();
        await delete(sessionExercises).go();
        await delete(workoutSessions).go();
      }
      if (nutrition) {
        await delete(calorieEntries).go();
      }
      if (weights) {
        await delete(weightLogs).go();
      }
      if (setupHistory) {
        await delete(setupRuns).go();
        await (delete(workoutPlans)
              ..where(($WorkoutPlansTable t) => t.isActive.equals(false)))
            .go();
      }
    });
  }

  /// Wipes all 10 user tables in FK-safe order inside one transaction, leaving
  /// the static `exercises` catalog intact.
  Future<void> resetAllUserData() {
    return transaction(_deleteAllUserTables);
  }

  Future<void> _deleteAllUserTables() async {
    await delete(loggedSets).go();
    await delete(sessionExercises).go();
    await delete(workoutSessions).go();
    await delete(setupRuns).go();
    await delete(planExercises).go();
    await delete(planDays).go();
    await delete(workoutPlans).go();
    await (delete(exercises)
          ..where(($ExercisesTable t) => t.isCustom.equals(true)))
        .go();
    await delete(calorieEntries).go();
    await delete(weightLogs).go();
    await delete(userProfiles).go();
  }
}
