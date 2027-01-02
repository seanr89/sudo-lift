import 'package:collection/collection.dart';

const int kBackupVersion = 3;
const String kBackupAppName = 'sudo_lift';

const ListEquality<BackupWeightLog> _weightLogEq =
    ListEquality<BackupWeightLog>();
const ListEquality<BackupWorkoutPlan> _planEq =
    ListEquality<BackupWorkoutPlan>();
const ListEquality<BackupPlanDay> _planDayEq = ListEquality<BackupPlanDay>();
const ListEquality<BackupPlanExercise> _planExerciseEq =
    ListEquality<BackupPlanExercise>();
const ListEquality<BackupWorkoutSession> _sessionEq =
    ListEquality<BackupWorkoutSession>();
const ListEquality<BackupSessionExercise> _sessionExerciseEq =
    ListEquality<BackupSessionExercise>();
const ListEquality<BackupLoggedSet> _loggedSetEq =
    ListEquality<BackupLoggedSet>();
const ListEquality<BackupCalorieEntry> _calorieEntryEq =
    ListEquality<BackupCalorieEntry>();
const ListEquality<BackupSetupRun> _setupRunEq =
    ListEquality<BackupSetupRun>();
const ListEquality<BackupCustomExercise> _customExerciseEq =
    ListEquality<BackupCustomExercise>();
const ListEquality<String> _stringListEq = ListEquality<String>();
const Object _unset = Object();

final class BackupUserProfile {
  const BackupUserProfile({
    required this.id,
    required this.age,
    required this.sex,
    required this.heightCm,
    required this.weightKg,
    required this.activityLevel,
    required this.goal,
    required this.daysPerWeek,
    required this.activeEnvironment,
    required this.gymEquipmentJson,
    required this.homeEquipmentJson,
    required this.unitSystem,
    required this.themeMode,
    required this.wakelockEnabled,
    required this.catalogVersion,
    required this.updatedAt,
  });

  factory BackupUserProfile.fromJson(Map<String, dynamic> json) {
    return BackupUserProfile(
      id: _requireInt(json, 'id'),
      age: _requireInt(json, 'age'),
      sex: _requireString(json, 'sex'),
      heightCm: _requireDouble(json, 'height_cm'),
      weightKg: _requireDouble(json, 'weight_kg'),
      activityLevel: _requireString(json, 'activity_level'),
      goal: _requireString(json, 'goal'),
      daysPerWeek: _requireInt(json, 'days_per_week'),
      activeEnvironment: _requireString(json, 'active_environment'),
      gymEquipmentJson: _requireString(json, 'gym_equipment_json'),
      homeEquipmentJson: _requireString(json, 'home_equipment_json'),
      unitSystem: _requireString(json, 'unit_system'),
      themeMode: _requireString(json, 'theme_mode'),
      wakelockEnabled: _requireBool(json, 'wakelock_enabled'),
      catalogVersion: _requireInt(json, 'catalog_version'),
      updatedAt: _requireInt(json, 'updated_at'),
    );
  }

  final int id;
  final int age;
  final String sex;
  final double heightCm;
  final double weightKg;
  final String activityLevel;
  final String goal;
  final int daysPerWeek;
  final String activeEnvironment;
  final String gymEquipmentJson;
  final String homeEquipmentJson;
  final String unitSystem;
  final String themeMode;
  final bool wakelockEnabled;
  final int catalogVersion;
  final int updatedAt;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'age': age,
      'sex': sex,
      'height_cm': heightCm,
      'weight_kg': weightKg,
      'activity_level': activityLevel,
      'goal': goal,
      'days_per_week': daysPerWeek,
      'active_environment': activeEnvironment,
      'gym_equipment_json': gymEquipmentJson,
      'home_equipment_json': homeEquipmentJson,
      'unit_system': unitSystem,
      'theme_mode': themeMode,
      'wakelock_enabled': wakelockEnabled,
      'catalog_version': catalogVersion,
      'updated_at': updatedAt,
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is BackupUserProfile &&
        other.id == id &&
        other.age == age &&
        other.sex == sex &&
        other.heightCm == heightCm &&
        other.weightKg == weightKg &&
        other.activityLevel == activityLevel &&
        other.goal == goal &&
        other.daysPerWeek == daysPerWeek &&
        other.activeEnvironment == activeEnvironment &&
        other.gymEquipmentJson == gymEquipmentJson &&
        other.homeEquipmentJson == homeEquipmentJson &&
        other.unitSystem == unitSystem &&
        other.themeMode == themeMode &&
        other.wakelockEnabled == wakelockEnabled &&
        other.catalogVersion == catalogVersion &&
        other.updatedAt == updatedAt;
  }

  @override
  int get hashCode => Object.hash(
        id,
        age,
        sex,
        heightCm,
        weightKg,
        activityLevel,
        goal,
        daysPerWeek,
        activeEnvironment,
        gymEquipmentJson,
        homeEquipmentJson,
        unitSystem,
        themeMode,
        wakelockEnabled,
        catalogVersion,
        updatedAt,
      );
}

final class BackupWeightLog {
  const BackupWeightLog({
    required this.id,
    required this.weightKg,
    required this.recordedAt,
    this.note,
  });

  factory BackupWeightLog.fromJson(Map<String, dynamic> json) {
    return BackupWeightLog(
      id: _requireInt(json, 'id'),
      weightKg: _requireDouble(json, 'weight_kg'),
      recordedAt: _requireInt(json, 'recorded_at'),
      note: _optionalString(json, 'note'),
    );
  }

  final int id;
  final double weightKg;
  final int recordedAt;
  final String? note;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'weight_kg': weightKg,
      'recorded_at': recordedAt,
      'note': note,
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is BackupWeightLog &&
        other.id == id &&
        other.weightKg == weightKg &&
        other.recordedAt == recordedAt &&
        other.note == note;
  }

  @override
  int get hashCode => Object.hash(id, weightKg, recordedAt, note);
}

final class BackupWorkoutPlan {
  const BackupWorkoutPlan({
    required this.id,
    required this.name,
    required this.splitType,
    required this.environment,
    required this.daysPerWeek,
    required this.nextDayIndex,
    required this.isActive,
    required this.createdAt,
  });

  factory BackupWorkoutPlan.fromJson(Map<String, dynamic> json) {
    return BackupWorkoutPlan(
      id: _requireInt(json, 'id'),
      name: _requireString(json, 'name'),
      splitType: _requireString(json, 'split_type'),
      environment: _requireString(json, 'environment'),
      daysPerWeek: _requireInt(json, 'days_per_week'),
      nextDayIndex: _requireInt(json, 'next_day_index'),
      isActive: _requireBool(json, 'is_active'),
      createdAt: _requireInt(json, 'created_at'),
    );
  }

  final int id;
  final String name;
  final String splitType;
  final String environment;
  final int daysPerWeek;
  final int nextDayIndex;
  final bool isActive;
  final int createdAt;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'name': name,
      'split_type': splitType,
      'environment': environment,
      'days_per_week': daysPerWeek,
      'next_day_index': nextDayIndex,
      'is_active': isActive,
      'created_at': createdAt,
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is BackupWorkoutPlan &&
        other.id == id &&
        other.name == name &&
        other.splitType == splitType &&
        other.environment == environment &&
        other.daysPerWeek == daysPerWeek &&
        other.nextDayIndex == nextDayIndex &&
        other.isActive == isActive &&
        other.createdAt == createdAt;
  }

  @override
  int get hashCode => Object.hash(
        id,
        name,
        splitType,
        environment,
        daysPerWeek,
        nextDayIndex,
        isActive,
        createdAt,
      );
}

final class BackupPlanDay {
  const BackupPlanDay({
    required this.id,
    required this.planId,
    required this.dayIndex,
    required this.label,
  });

  factory BackupPlanDay.fromJson(Map<String, dynamic> json) {
    return BackupPlanDay(
      id: _requireInt(json, 'id'),
      planId: _requireInt(json, 'plan_id'),
      dayIndex: _requireInt(json, 'day_index'),
      label: _requireString(json, 'label'),
    );
  }

  final int id;
  final int planId;
  final int dayIndex;
  final String label;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'plan_id': planId,
      'day_index': dayIndex,
      'label': label,
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is BackupPlanDay &&
        other.id == id &&
        other.planId == planId &&
        other.dayIndex == dayIndex &&
        other.label == label;
  }

  @override
  int get hashCode => Object.hash(id, planId, dayIndex, label);
}

final class BackupPlanExercise {
  const BackupPlanExercise({
    required this.id,
    required this.planDayId,
    required this.sortOrder,
    required this.movementPattern,
    required this.exerciseId,
    required this.targetSets,
    required this.repMin,
    required this.repMax,
    required this.restSeconds,
  });

  factory BackupPlanExercise.fromJson(Map<String, dynamic> json) {
    return BackupPlanExercise(
      id: _requireInt(json, 'id'),
      planDayId: _requireInt(json, 'plan_day_id'),
      sortOrder: _requireInt(json, 'sort_order'),
      movementPattern: _requireString(json, 'movement_pattern'),
      exerciseId: _requireString(json, 'exercise_id'),
      targetSets: _requireInt(json, 'target_sets'),
      repMin: _requireInt(json, 'rep_min'),
      repMax: _requireInt(json, 'rep_max'),
      restSeconds: _requireInt(json, 'rest_seconds'),
    );
  }

  final int id;
  final int planDayId;
  final int sortOrder;
  final String movementPattern;
  final String exerciseId;
  final int targetSets;
  final int repMin;
  final int repMax;
  final int restSeconds;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'plan_day_id': planDayId,
      'sort_order': sortOrder,
      'movement_pattern': movementPattern,
      'exercise_id': exerciseId,
      'target_sets': targetSets,
      'rep_min': repMin,
      'rep_max': repMax,
      'rest_seconds': restSeconds,
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is BackupPlanExercise &&
        other.id == id &&
        other.planDayId == planDayId &&
        other.sortOrder == sortOrder &&
        other.movementPattern == movementPattern &&
        other.exerciseId == exerciseId &&
        other.targetSets == targetSets &&
        other.repMin == repMin &&
        other.repMax == repMax &&
        other.restSeconds == restSeconds;
  }

  @override
  int get hashCode => Object.hash(
        id,
        planDayId,
        sortOrder,
        movementPattern,
        exerciseId,
        targetSets,
        repMin,
        repMax,
        restSeconds,
      );
}

final class BackupWorkoutSession {
  const BackupWorkoutSession({
    required this.id,
    this.planId,
    this.planDayId,
    required this.dayLabel,
    required this.environmentUsed,
    required this.status,
    required this.startedAt,
    this.completedAt,
    this.restEndEpochMs,
  });

  factory BackupWorkoutSession.fromJson(Map<String, dynamic> json) {
    return BackupWorkoutSession(
      id: _requireInt(json, 'id'),
      planId: _optionalInt(json, 'plan_id'),
      planDayId: _optionalInt(json, 'plan_day_id'),
      dayLabel: _requireString(json, 'day_label'),
      environmentUsed: _requireString(json, 'environment_used'),
      status: _requireString(json, 'status'),
      startedAt: _requireInt(json, 'started_at'),
      completedAt: _optionalInt(json, 'completed_at'),
      restEndEpochMs: _optionalInt(json, 'rest_end_epoch_ms'),
    );
  }

  final int id;
  final int? planId;
  final int? planDayId;
  final String dayLabel;
  final String environmentUsed;
  final String status;
  final int startedAt;
  final int? completedAt;
  final int? restEndEpochMs;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'plan_id': planId,
      'plan_day_id': planDayId,
      'day_label': dayLabel,
      'environment_used': environmentUsed,
      'status': status,
      'started_at': startedAt,
      'completed_at': completedAt,
      'rest_end_epoch_ms': restEndEpochMs,
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is BackupWorkoutSession &&
        other.id == id &&
        other.planId == planId &&
        other.planDayId == planDayId &&
        other.dayLabel == dayLabel &&
        other.environmentUsed == environmentUsed &&
        other.status == status &&
        other.startedAt == startedAt &&
        other.completedAt == completedAt &&
        other.restEndEpochMs == restEndEpochMs;
  }

  @override
  int get hashCode => Object.hash(
        id,
        planId,
        planDayId,
        dayLabel,
        environmentUsed,
        status,
        startedAt,
        completedAt,
        restEndEpochMs,
      );
}

final class BackupSessionExercise {
  const BackupSessionExercise({
    required this.id,
    required this.sessionId,
    required this.sortOrder,
    required this.movementPattern,
    required this.exerciseId,
    required this.targetSets,
    required this.repMin,
    required this.repMax,
    required this.restSeconds,
  });

  factory BackupSessionExercise.fromJson(Map<String, dynamic> json) {
    return BackupSessionExercise(
      id: _requireInt(json, 'id'),
      sessionId: _requireInt(json, 'session_id'),
      sortOrder: _requireInt(json, 'sort_order'),
      movementPattern: _requireString(json, 'movement_pattern'),
      exerciseId: _requireString(json, 'exercise_id'),
      targetSets: _requireInt(json, 'target_sets'),
      repMin: _requireInt(json, 'rep_min'),
      repMax: _requireInt(json, 'rep_max'),
      restSeconds: _requireInt(json, 'rest_seconds'),
    );
  }

  final int id;
  final int sessionId;
  final int sortOrder;
  final String movementPattern;
  final String exerciseId;
  final int targetSets;
  final int repMin;
  final int repMax;
  final int restSeconds;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'session_id': sessionId,
      'sort_order': sortOrder,
      'movement_pattern': movementPattern,
      'exercise_id': exerciseId,
      'target_sets': targetSets,
      'rep_min': repMin,
      'rep_max': repMax,
      'rest_seconds': restSeconds,
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is BackupSessionExercise &&
        other.id == id &&
        other.sessionId == sessionId &&
        other.sortOrder == sortOrder &&
        other.movementPattern == movementPattern &&
        other.exerciseId == exerciseId &&
        other.targetSets == targetSets &&
        other.repMin == repMin &&
        other.repMax == repMax &&
        other.restSeconds == restSeconds;
  }

  @override
  int get hashCode => Object.hash(
        id,
        sessionId,
        sortOrder,
        movementPattern,
        exerciseId,
        targetSets,
        repMin,
        repMax,
        restSeconds,
      );
}

final class BackupLoggedSet {
  const BackupLoggedSet({
    required this.id,
    required this.sessionId,
    required this.sessionExerciseId,
    required this.exerciseId,
    required this.setNumber,
    required this.weightKg,
    required this.reps,
    required this.isCompleted,
    this.completedAt,
  });

  factory BackupLoggedSet.fromJson(Map<String, dynamic> json) {
    return BackupLoggedSet(
      id: _requireInt(json, 'id'),
      sessionId: _requireInt(json, 'session_id'),
      sessionExerciseId: _requireInt(json, 'session_exercise_id'),
      exerciseId: _requireString(json, 'exercise_id'),
      setNumber: _requireInt(json, 'set_number'),
      weightKg: _requireDouble(json, 'weight_kg'),
      reps: _requireInt(json, 'reps'),
      isCompleted: _requireBool(json, 'is_completed'),
      completedAt: _optionalInt(json, 'completed_at'),
    );
  }

  final int id;
  final int sessionId;
  final int sessionExerciseId;
  final String exerciseId;
  final int setNumber;
  final double weightKg;
  final int reps;
  final bool isCompleted;
  final int? completedAt;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'session_id': sessionId,
      'session_exercise_id': sessionExerciseId,
      'exercise_id': exerciseId,
      'set_number': setNumber,
      'weight_kg': weightKg,
      'reps': reps,
      'is_completed': isCompleted,
      'completed_at': completedAt,
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is BackupLoggedSet &&
        other.id == id &&
        other.sessionId == sessionId &&
        other.sessionExerciseId == sessionExerciseId &&
        other.exerciseId == exerciseId &&
        other.setNumber == setNumber &&
        other.weightKg == weightKg &&
        other.reps == reps &&
        other.isCompleted == isCompleted &&
        other.completedAt == completedAt;
  }

  @override
  int get hashCode => Object.hash(
        id,
        sessionId,
        sessionExerciseId,
        exerciseId,
        setNumber,
        weightKg,
        reps,
        isCompleted,
        completedAt,
      );
}

final class BackupCalorieEntry {
  const BackupCalorieEntry({
    required this.id,
    required this.dateIso,
    required this.label,
    required this.calories,
    required this.proteinG,
    required this.createdAt,
  });

  factory BackupCalorieEntry.fromJson(Map<String, dynamic> json) {
    return BackupCalorieEntry(
      id: _requireInt(json, 'id'),
      dateIso: _requireString(json, 'date_iso'),
      label: _requireString(json, 'label'),
      calories: _requireInt(json, 'calories'),
      proteinG: _requireInt(json, 'protein_g'),
      createdAt: _requireInt(json, 'created_at'),
    );
  }

  final int id;
  final String dateIso;
  final String label;
  final int calories;
  final int proteinG;
  final int createdAt;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'date_iso': dateIso,
      'label': label,
      'calories': calories,
      'protein_g': proteinG,
      'created_at': createdAt,
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is BackupCalorieEntry &&
        other.id == id &&
        other.dateIso == dateIso &&
        other.label == label &&
        other.calories == calories &&
        other.proteinG == proteinG &&
        other.createdAt == createdAt;
  }

  @override
  int get hashCode =>
      Object.hash(id, dateIso, label, calories, proteinG, createdAt);
}

final class BackupSetupRun {
  const BackupSetupRun({
    required this.id,
    required this.source,
    this.planId,
    required this.planName,
    required this.splitType,
    required this.environment,
    required this.daysPerWeek,
    required this.goal,
    required this.activityLevel,
    required this.weightKg,
    required this.targetCalories,
    required this.proteinG,
    required this.equipmentJson,
    required this.createdAt,
  });

  factory BackupSetupRun.fromJson(Map<String, dynamic> json) {
    return BackupSetupRun(
      id: _requireInt(json, 'id'),
      source: _requireString(json, 'source'),
      planId: _optionalInt(json, 'plan_id'),
      planName: _requireString(json, 'plan_name'),
      splitType: _requireString(json, 'split_type'),
      environment: _requireString(json, 'environment'),
      daysPerWeek: _requireInt(json, 'days_per_week'),
      goal: _requireString(json, 'goal'),
      activityLevel: _requireString(json, 'activity_level'),
      weightKg: _requireDouble(json, 'weight_kg'),
      targetCalories: _requireInt(json, 'target_calories'),
      proteinG: _requireInt(json, 'protein_g'),
      equipmentJson: _requireString(json, 'equipment_json'),
      createdAt: _requireInt(json, 'created_at'),
    );
  }

  final int id;
  final String source;
  final int? planId;
  final String planName;
  final String splitType;
  final String environment;
  final int daysPerWeek;
  final String goal;
  final String activityLevel;
  final double weightKg;
  final int targetCalories;
  final int proteinG;
  final String equipmentJson;
  final int createdAt;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'source': source,
      'plan_id': planId,
      'plan_name': planName,
      'split_type': splitType,
      'environment': environment,
      'days_per_week': daysPerWeek,
      'goal': goal,
      'activity_level': activityLevel,
      'weight_kg': weightKg,
      'target_calories': targetCalories,
      'protein_g': proteinG,
      'equipment_json': equipmentJson,
      'created_at': createdAt,
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is BackupSetupRun &&
        other.id == id &&
        other.source == source &&
        other.planId == planId &&
        other.planName == planName &&
        other.splitType == splitType &&
        other.environment == environment &&
        other.daysPerWeek == daysPerWeek &&
        other.goal == goal &&
        other.activityLevel == activityLevel &&
        other.weightKg == weightKg &&
        other.targetCalories == targetCalories &&
        other.proteinG == proteinG &&
        other.equipmentJson == equipmentJson &&
        other.createdAt == createdAt;
  }

  @override
  int get hashCode => Object.hash(
        id,
        source,
        planId,
        planName,
        splitType,
        environment,
        daysPerWeek,
        goal,
        activityLevel,
        weightKg,
        targetCalories,
        proteinG,
        equipmentJson,
        createdAt,
      );
}

final class BackupCustomExercise {
  const BackupCustomExercise({
    required this.id,
    required this.name,
    required this.movementPattern,
    required this.primaryMuscle,
    required this.requiredEquipmentJson,
    required this.priority,
    required this.isCompound,
    required this.isBodyweight,
    required this.defaultRepMin,
    required this.defaultRepMax,
    required this.defaultRestSeconds,
    required this.cues,
    this.isArchived = false,
  });

  factory BackupCustomExercise.fromJson(Map<String, dynamic> json) {
    return BackupCustomExercise(
      id: _requireString(json, 'id'),
      name: _requireString(json, 'name'),
      movementPattern: _requireString(json, 'movement_pattern'),
      primaryMuscle: _requireString(json, 'primary_muscle'),
      requiredEquipmentJson: _requireString(json, 'required_equipment_json'),
      priority: _requireInt(json, 'priority'),
      isCompound: _requireBool(json, 'is_compound'),
      isBodyweight: _requireBool(json, 'is_bodyweight'),
      defaultRepMin: _requireInt(json, 'default_rep_min'),
      defaultRepMax: _requireInt(json, 'default_rep_max'),
      defaultRestSeconds: _requireInt(json, 'default_rest_seconds'),
      cues: _requireString(json, 'cues'),
      isArchived: (json['is_archived'] as bool?) ?? false,
    );
  }

  final String id;
  final String name;
  final String movementPattern;
  final String primaryMuscle;
  final String requiredEquipmentJson;
  final int priority;
  final bool isCompound;
  final bool isBodyweight;
  final int defaultRepMin;
  final int defaultRepMax;
  final int defaultRestSeconds;
  final String cues;
  final bool isArchived;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'name': name,
      'movement_pattern': movementPattern,
      'primary_muscle': primaryMuscle,
      'required_equipment_json': requiredEquipmentJson,
      'priority': priority,
      'is_compound': isCompound,
      'is_bodyweight': isBodyweight,
      'default_rep_min': defaultRepMin,
      'default_rep_max': defaultRepMax,
      'default_rest_seconds': defaultRestSeconds,
      'cues': cues,
      'is_archived': isArchived,
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is BackupCustomExercise &&
        other.id == id &&
        other.name == name &&
        other.movementPattern == movementPattern &&
        other.primaryMuscle == primaryMuscle &&
        other.requiredEquipmentJson == requiredEquipmentJson &&
        other.priority == priority &&
        other.isCompound == isCompound &&
        other.isBodyweight == isBodyweight &&
        other.defaultRepMin == defaultRepMin &&
        other.defaultRepMax == defaultRepMax &&
        other.defaultRestSeconds == defaultRestSeconds &&
        other.cues == cues &&
        other.isArchived == isArchived;
  }

  @override
  int get hashCode => Object.hash(
        id,
        name,
        movementPattern,
        primaryMuscle,
        requiredEquipmentJson,
        priority,
        isCompound,
        isBodyweight,
        defaultRepMin,
        defaultRepMax,
        defaultRestSeconds,
        cues,
        isArchived,
      );
}

final class BackupData {
  const BackupData({
    this.userProfile,
    required this.weightLogs,
    required this.workoutPlans,
    required this.planDays,
    required this.planExercises,
    required this.workoutSessions,
    required this.sessionExercises,
    required this.loggedSets,
    required this.calorieEntries,
    this.setupRuns = const <BackupSetupRun>[],
    this.customExercises = const <BackupCustomExercise>[],
  });

  factory BackupData.fromJson(Map<String, dynamic> json) {
    final rawProfile = json['user_profile'];
    BackupUserProfile? userProfile;
    if (rawProfile != null) {
      if (rawProfile is! Map<String, dynamic>) {
        throw FormatException(
          'Expected Map? for "user_profile", got $rawProfile',
        );
      }
      userProfile = BackupUserProfile.fromJson(rawProfile);
    }

    return BackupData(
      userProfile: userProfile,
      weightLogs: _parseList(json, 'weight_logs', BackupWeightLog.fromJson),
      workoutPlans:
          _parseList(json, 'workout_plans', BackupWorkoutPlan.fromJson),
      planDays: _parseList(json, 'plan_days', BackupPlanDay.fromJson),
      planExercises:
          _parseList(json, 'plan_exercises', BackupPlanExercise.fromJson),
      workoutSessions:
          _parseList(json, 'workout_sessions', BackupWorkoutSession.fromJson),
      sessionExercises:
          _parseList(json, 'session_exercises', BackupSessionExercise.fromJson),
      loggedSets: _parseList(json, 'logged_sets', BackupLoggedSet.fromJson),
      calorieEntries:
          _parseList(json, 'calorie_entries', BackupCalorieEntry.fromJson),
      setupRuns: json.containsKey('setup_runs') && json['setup_runs'] != null
          ? _parseList(json, 'setup_runs', BackupSetupRun.fromJson)
          : const <BackupSetupRun>[],
      customExercises: json.containsKey('custom_exercises') &&
              json['custom_exercises'] != null
          ? _parseList(
              json,
              'custom_exercises',
              BackupCustomExercise.fromJson,
            )
          : const <BackupCustomExercise>[],
    );
  }

  final BackupUserProfile? userProfile;
  final List<BackupWeightLog> weightLogs;
  final List<BackupWorkoutPlan> workoutPlans;
  final List<BackupPlanDay> planDays;
  final List<BackupPlanExercise> planExercises;
  final List<BackupWorkoutSession> workoutSessions;
  final List<BackupSessionExercise> sessionExercises;
  final List<BackupLoggedSet> loggedSets;
  final List<BackupCalorieEntry> calorieEntries;
  final List<BackupSetupRun> setupRuns;
  final List<BackupCustomExercise> customExercises;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'user_profile': userProfile?.toJson(),
      'weight_logs': weightLogs.map((e) => e.toJson()).toList(),
      'workout_plans': workoutPlans.map((e) => e.toJson()).toList(),
      'plan_days': planDays.map((e) => e.toJson()).toList(),
      'plan_exercises': planExercises.map((e) => e.toJson()).toList(),
      'workout_sessions': workoutSessions.map((e) => e.toJson()).toList(),
      'session_exercises': sessionExercises.map((e) => e.toJson()).toList(),
      'logged_sets': loggedSets.map((e) => e.toJson()).toList(),
      'calorie_entries': calorieEntries.map((e) => e.toJson()).toList(),
      'setup_runs': setupRuns.map((e) => e.toJson()).toList(),
      'custom_exercises': customExercises.map((e) => e.toJson()).toList(),
    };
  }

  BackupData copyWith({
    Object? userProfile = _unset,
    List<BackupWeightLog>? weightLogs,
    List<BackupWorkoutPlan>? workoutPlans,
    List<BackupPlanDay>? planDays,
    List<BackupPlanExercise>? planExercises,
    List<BackupWorkoutSession>? workoutSessions,
    List<BackupSessionExercise>? sessionExercises,
    List<BackupLoggedSet>? loggedSets,
    List<BackupCalorieEntry>? calorieEntries,
    List<BackupSetupRun>? setupRuns,
    List<BackupCustomExercise>? customExercises,
  }) {
    return BackupData(
      userProfile: identical(userProfile, _unset)
          ? this.userProfile
          : userProfile as BackupUserProfile?,
      weightLogs: weightLogs ?? this.weightLogs,
      workoutPlans: workoutPlans ?? this.workoutPlans,
      planDays: planDays ?? this.planDays,
      planExercises: planExercises ?? this.planExercises,
      workoutSessions: workoutSessions ?? this.workoutSessions,
      sessionExercises: sessionExercises ?? this.sessionExercises,
      loggedSets: loggedSets ?? this.loggedSets,
      calorieEntries: calorieEntries ?? this.calorieEntries,
      setupRuns: setupRuns ?? this.setupRuns,
      customExercises: customExercises ?? this.customExercises,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is BackupData &&
        other.userProfile == userProfile &&
        _weightLogEq.equals(other.weightLogs, weightLogs) &&
        _planEq.equals(other.workoutPlans, workoutPlans) &&
        _planDayEq.equals(other.planDays, planDays) &&
        _planExerciseEq.equals(other.planExercises, planExercises) &&
        _sessionEq.equals(other.workoutSessions, workoutSessions) &&
        _sessionExerciseEq.equals(other.sessionExercises, sessionExercises) &&
        _loggedSetEq.equals(other.loggedSets, loggedSets) &&
        _calorieEntryEq.equals(other.calorieEntries, calorieEntries) &&
        _setupRunEq.equals(other.setupRuns, setupRuns) &&
        _customExerciseEq.equals(other.customExercises, customExercises);
  }

  @override
  int get hashCode => Object.hash(
        userProfile,
        _weightLogEq.hash(weightLogs),
        _planEq.hash(workoutPlans),
        _planDayEq.hash(planDays),
        _planExerciseEq.hash(planExercises),
        _sessionEq.hash(workoutSessions),
        _sessionExerciseEq.hash(sessionExercises),
        _loggedSetEq.hash(loggedSets),
        _calorieEntryEq.hash(calorieEntries),
        _setupRunEq.hash(setupRuns),
        _customExerciseEq.hash(customExercises),
      );
}

final class BackupPayload {
  const BackupPayload({
    required this.backupVersion,
    required this.app,
    required this.exportedAtIso,
    required this.data,
  });

  factory BackupPayload.fromJson(Map<String, dynamic> json) {
    return BackupPayload(
      backupVersion: _requireInt(json, 'backup_version'),
      app: _requireString(json, 'app'),
      exportedAtIso: _requireString(json, 'exported_at_iso'),
      data: BackupData.fromJson(_requireMap(json, 'data')),
    );
  }

  final int backupVersion;
  final String app;
  final String exportedAtIso;
  final BackupData data;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'backup_version': backupVersion,
      'app': app,
      'exported_at_iso': exportedAtIso,
      'data': data.toJson(),
    };
  }

  BackupPayload copyWith({
    int? backupVersion,
    String? app,
    String? exportedAtIso,
    BackupData? data,
  }) {
    return BackupPayload(
      backupVersion: backupVersion ?? this.backupVersion,
      app: app ?? this.app,
      exportedAtIso: exportedAtIso ?? this.exportedAtIso,
      data: data ?? this.data,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is BackupPayload &&
        other.backupVersion == backupVersion &&
        other.app == app &&
        other.exportedAtIso == exportedAtIso &&
        other.data == data;
  }

  @override
  int get hashCode => Object.hash(backupVersion, app, exportedAtIso, data);
}

final class BackupSummary {
  const BackupSummary({
    required this.exportedAtIso,
    required this.workoutSessionCount,
    required this.calorieEntryCount,
    required this.weightLogCount,
    this.setupRunCount = 0,
    this.customExerciseCount = 0,
    required this.hasProfile,
    this.profileWeightKg,
    this.profileGoal,
  });

  factory BackupSummary.fromPayload(BackupPayload payload) {
    final profile = payload.data.userProfile;
    return BackupSummary(
      exportedAtIso: payload.exportedAtIso,
      workoutSessionCount: payload.data.workoutSessions.length,
      calorieEntryCount: payload.data.calorieEntries.length,
      weightLogCount: payload.data.weightLogs.length,
      setupRunCount: payload.data.setupRuns.length,
      customExerciseCount: payload.data.customExercises.length,
      hasProfile: profile != null,
      profileWeightKg: profile?.weightKg,
      profileGoal: profile?.goal,
    );
  }

  final String exportedAtIso;
  final int workoutSessionCount;
  final int calorieEntryCount;
  final int weightLogCount;
  final int setupRunCount;
  final int customExerciseCount;
  final bool hasProfile;
  final double? profileWeightKg;
  final String? profileGoal;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is BackupSummary &&
        other.exportedAtIso == exportedAtIso &&
        other.workoutSessionCount == workoutSessionCount &&
        other.calorieEntryCount == calorieEntryCount &&
        other.weightLogCount == weightLogCount &&
        other.setupRunCount == setupRunCount &&
        other.customExerciseCount == customExerciseCount &&
        other.hasProfile == hasProfile &&
        other.profileWeightKg == profileWeightKg &&
        other.profileGoal == profileGoal;
  }

  @override
  int get hashCode => Object.hash(
        exportedAtIso,
        workoutSessionCount,
        calorieEntryCount,
        weightLogCount,
        setupRunCount,
        customExerciseCount,
        hasProfile,
        profileWeightKg,
        profileGoal,
      );
}

final class BackupValidationResult {
  const BackupValidationResult({
    required this.isValid,
    this.payload,
    this.summary,
    required this.errors,
  });

  const BackupValidationResult.valid({
    required BackupPayload payload,
    required BackupSummary summary,
  }) : this(
          isValid: true,
          payload: payload,
          summary: summary,
          errors: const <String>[],
        );

  const BackupValidationResult.invalid(List<String> errors)
      : this(
          isValid: false,
          errors: errors,
        );

  final bool isValid;
  final BackupPayload? payload;
  final BackupSummary? summary;
  final List<String> errors;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is BackupValidationResult &&
        other.isValid == isValid &&
        other.payload == payload &&
        other.summary == summary &&
        _stringListEq.equals(other.errors, errors);
  }

  @override
  int get hashCode =>
      Object.hash(isValid, payload, summary, _stringListEq.hash(errors));
}

List<T> _parseList<T>(
  Map<String, dynamic> json,
  String key,
  T Function(Map<String, dynamic>) parser,
) {
  final value = json[key];
  if (value is! List<Object?>) {
    throw FormatException('Expected List for "$key", got $value');
  }
  return List<T>.unmodifiable(
    value.map((Object? item) {
      if (item is! Map<String, dynamic>) {
        throw FormatException(
          'Field "$key" must contain JSON objects, got $item',
        );
      }
      return parser(item);
    }),
  );
}

String _requireString(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is String) return value;
  throw FormatException('Expected String for "$key", got $value');
}

String? _optionalString(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value == null) return null;
  if (value is String) return value;
  throw FormatException('Expected String? for "$key", got $value');
}

int _requireInt(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is int) return value;
  throw FormatException('Expected int for "$key", got $value');
}

int? _optionalInt(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value == null) return null;
  if (value is int) return value;
  throw FormatException('Expected int? for "$key", got $value');
}

double _requireDouble(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is num) return value.toDouble();
  throw FormatException('Expected num for "$key", got $value');
}

bool _requireBool(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is bool) return value;
  throw FormatException('Expected bool for "$key", got $value');
}

Map<String, dynamic> _requireMap(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is Map<String, dynamic>) return value;
  throw FormatException('Expected Map for "$key", got $value');
}
