import 'dart:convert';
import 'dart:typed_data';

import 'models/backup_payload.dart';
import 'models/enums.dart';

/// Encodes, decodes, and strictly validates versioned JSON backups.
final class BackupCodec {
  const BackupCodec._();

  static const JsonEncoder _prettyEncoder = JsonEncoder.withIndent('  ');
  static final RegExp _dateIsoPattern = RegExp(r'^\d{4}-\d{2}-\d{2}$');

  /// Serializes [payload] to pretty-printed UTF-8 JSON bytes.
  static Uint8List encode(BackupPayload payload) {
    final jsonText = _prettyEncoder.convert(payload.toJson());
    return Uint8List.fromList(utf8.encode(jsonText));
  }

  /// Decodes UTF-8 JSON [bytes] and validates schema, enum values,
  /// exercise catalog references, and internal foreign key integrity.
  static BackupValidationResult decodeAndValidate(
    Uint8List bytes, {
    required Set<String> knownExerciseIds,
  }) {
    final String jsonText;
    try {
      jsonText = utf8.decode(bytes);
    } on FormatException catch (e) {
      return BackupValidationResult.invalid(
        List<String>.unmodifiable(<String>[
          'File is not valid UTF-8 text: ${e.message}',
        ]),
      );
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(jsonText);
    } on FormatException catch (e) {
      return BackupValidationResult.invalid(
        List<String>.unmodifiable(<String>[
          'Invalid JSON syntax: ${e.message}',
        ]),
      );
    }

    if (decoded is! Map<String, dynamic>) {
      return const BackupValidationResult.invalid(
        <String>['Backup root must be a JSON object.'],
      );
    }

    final envelopeErrors = _validateEnvelope(decoded);
    if (envelopeErrors.isNotEmpty) {
      return BackupValidationResult.invalid(
        List<String>.unmodifiable(envelopeErrors),
      );
    }

    final BackupPayload payload;
    try {
      payload = BackupPayload.fromJson(decoded);
    } on FormatException catch (e) {
      return BackupValidationResult.invalid(
        List<String>.unmodifiable(<String>[
          'Invalid backup schema: ${e.message}',
        ]),
      );
    }

    final errors = <String>[];
    if (DateTime.tryParse(payload.exportedAtIso) == null) {
      errors.add(
        'Field "exported_at_iso" is not a valid ISO-8601 timestamp: '
        '"${payload.exportedAtIso}".',
      );
    }

    _validateProfile(payload.data.userProfile, errors);
    _validateWeightLogs(payload.data.weightLogs, errors);
    final customExerciseIds = _validateCustomExercises(
      payload.data.customExercises,
      errors,
    );
    final allValidExerciseIds = <String>{
      ...knownExerciseIds,
      ...customExerciseIds,
    };
    final planIds = _validatePlans(payload.data.workoutPlans, errors);
    final planDayIds =
        _validatePlanDays(payload.data.planDays, planIds, errors);
    _validatePlanExercises(
      payload.data.planExercises,
      planDayIds,
      allValidExerciseIds,
      errors,
    );
    final sessionIds = _validateSessions(
      payload.data.workoutSessions,
      planIds,
      planDayIds,
      errors,
    );
    final sessionExerciseToSession = _validateSessionExercises(
      payload.data.sessionExercises,
      sessionIds,
      allValidExerciseIds,
      errors,
    );
    _validateLoggedSets(
      payload.data.loggedSets,
      sessionIds,
      sessionExerciseToSession,
      allValidExerciseIds,
      errors,
    );
    _validateCalorieEntries(payload.data.calorieEntries, errors);
    _validateSetupRuns(payload.data.setupRuns, planIds, errors);

    if (errors.isNotEmpty) {
      return BackupValidationResult.invalid(List<String>.unmodifiable(errors));
    }

    return BackupValidationResult.valid(
      payload: payload,
      summary: BackupSummary.fromPayload(payload),
    );
  }

  static List<String> _validateEnvelope(Map<String, dynamic> decoded) {
    final errors = <String>[];

    final app = decoded['app'];
    if (app is! String || app != kBackupAppName) {
      errors.add(
        'Unsupported or missing "app" identifier: expected "$kBackupAppName", '
        'got "$app".',
      );
    }

    final version = decoded['backup_version'];
    if (version is! int) {
      errors.add(
        'Missing or invalid "backup_version": expected an integer.',
      );
    } else if (version < 1 || version > kBackupVersion) {
      errors.add(
        'Unsupported backup_version $version (supported: 1..$kBackupVersion).',
      );
    }

    final exportedAt = decoded['exported_at_iso'];
    if (exportedAt is! String || exportedAt.trim().isEmpty) {
      errors.add('Missing or empty "exported_at_iso" timestamp.');
    }

    final data = decoded['data'];
    if (data is! Map<String, dynamic>) {
      errors.add('Missing or invalid "data" object.');
    }

    return errors;
  }

  static void _validateProfile(
    BackupUserProfile? profile,
    List<String> errors,
  ) {
    if (profile == null) return;

    _checkEnum('user_profile.sex', profile.sex, BiologicalSex.fromDbValue, errors);
    _checkEnum(
      'user_profile.activity_level',
      profile.activityLevel,
      ActivityLevel.fromDbValue,
      errors,
    );
    _checkEnum('user_profile.goal', profile.goal, FitnessGoal.fromDbValue, errors);
    _checkEnum(
      'user_profile.active_environment',
      profile.activeEnvironment,
      TrainingEnvironment.fromDbValue,
      errors,
    );
    _checkEnum(
      'user_profile.unit_system',
      profile.unitSystem,
      UnitSystem.fromDbValue,
      errors,
    );
    _checkEnum(
      'user_profile.theme_mode',
      profile.themeMode,
      AppThemeMode.fromDbValue,
      errors,
    );

    if (profile.age <= 0) {
      errors.add('user_profile.age must be > 0, got ${profile.age}.');
    }
    if (!profile.heightCm.isFinite || profile.heightCm <= 0) {
      errors.add(
        'user_profile.height_cm must be > 0, got ${profile.heightCm}.',
      );
    }
    if (!profile.weightKg.isFinite || profile.weightKg <= 0) {
      errors.add(
        'user_profile.weight_kg must be > 0, got ${profile.weightKg}.',
      );
    }
    if (profile.daysPerWeek < 2 || profile.daysPerWeek > 6) {
      errors.add(
        'user_profile.days_per_week must be in 2..6, got ${profile.daysPerWeek}.',
      );
    }

    _checkEquipmentListJson(
      'user_profile.gym_equipment_json',
      profile.gymEquipmentJson,
      errors,
    );
    _checkEquipmentListJson(
      'user_profile.home_equipment_json',
      profile.homeEquipmentJson,
      errors,
    );
  }

  static void _validateWeightLogs(
    List<BackupWeightLog> logs,
    List<String> errors,
  ) {
    final ids = <int>{};
    for (final log in logs) {
      if (!ids.add(log.id)) {
        errors.add('Duplicate weight_logs.id: ${log.id}.');
      }
      if (!log.weightKg.isFinite || log.weightKg <= 0) {
        errors.add(
          'weight_logs[${log.id}].weight_kg must be > 0, got ${log.weightKg}.',
        );
      }
    }
  }

  static Set<String> _validateCustomExercises(
    List<BackupCustomExercise> customExercises,
    List<String> errors,
  ) {
    final ids = <String>{};
    for (final ex in customExercises) {
      if (ex.id.trim().isEmpty) {
        errors.add('custom_exercises contains an entry with empty id.');
        continue;
      }
      if (!ids.add(ex.id)) {
        errors.add('Duplicate custom_exercises.id: "${ex.id}".');
      }
      if (ex.name.trim().isEmpty) {
        errors.add('custom_exercises[${ex.id}].name must not be empty.');
      }
      if (ex.primaryMuscle.trim().isEmpty) {
        errors.add(
          'custom_exercises[${ex.id}].primary_muscle must not be empty.',
        );
      }
      _checkEnum(
        'custom_exercises[${ex.id}].movement_pattern',
        ex.movementPattern,
        MovementPattern.fromDbValue,
        errors,
      );
      _checkEquipmentListJson(
        'custom_exercises[${ex.id}].required_equipment_json',
        ex.requiredEquipmentJson,
        errors,
      );
      if (ex.defaultRepMin < 1) {
        errors.add(
          'custom_exercises[${ex.id}].default_rep_min must be >= 1, '
          'got ${ex.defaultRepMin}.',
        );
      }
      if (ex.defaultRepMax < ex.defaultRepMin) {
        errors.add(
          'custom_exercises[${ex.id}].default_rep_max (${ex.defaultRepMax}) '
          'must be >= default_rep_min (${ex.defaultRepMin}).',
        );
      }
      if (ex.defaultRestSeconds < 0) {
        errors.add(
          'custom_exercises[${ex.id}].default_rest_seconds must be >= 0, '
          'got ${ex.defaultRestSeconds}.',
        );
      }
    }
    return ids;
  }

  static Set<int> _validatePlans(
    List<BackupWorkoutPlan> plans,
    List<String> errors,
  ) {
    final ids = <int>{};
    for (final plan in plans) {
      if (!ids.add(plan.id)) {
        errors.add('Duplicate workout_plans.id: ${plan.id}.');
      }
      _checkEnum(
        'workout_plans[${plan.id}].split_type',
        plan.splitType,
        SplitType.fromDbValue,
        errors,
      );
      _checkEnum(
        'workout_plans[${plan.id}].environment',
        plan.environment,
        TrainingEnvironment.fromDbValue,
        errors,
      );
      if (plan.daysPerWeek < 2 || plan.daysPerWeek > 6) {
        errors.add(
          'workout_plans[${plan.id}].days_per_week must be in 2..6, '
          'got ${plan.daysPerWeek}.',
        );
      }
      if (plan.nextDayIndex < 0) {
        errors.add(
          'workout_plans[${plan.id}].next_day_index must be >= 0, '
          'got ${plan.nextDayIndex}.',
        );
      }
    }
    return ids;
  }

  static Set<int> _validatePlanDays(
    List<BackupPlanDay> planDays,
    Set<int> planIds,
    List<String> errors,
  ) {
    final ids = <int>{};
    for (final day in planDays) {
      if (!ids.add(day.id)) {
        errors.add('Duplicate plan_days.id: ${day.id}.');
      }
      if (!planIds.contains(day.planId)) {
        errors.add(
          'plan_days[${day.id}].plan_id ${day.planId} references missing '
          'workout_plans row.',
        );
      }
      if (day.dayIndex < 0) {
        errors.add(
          'plan_days[${day.id}].day_index must be >= 0, got ${day.dayIndex}.',
        );
      }
    }
    return ids;
  }

  static void _validatePlanExercises(
    List<BackupPlanExercise> items,
    Set<int> planDayIds,
    Set<String> knownExerciseIds,
    List<String> errors,
  ) {
    final ids = <int>{};
    for (final item in items) {
      if (!ids.add(item.id)) {
        errors.add('Duplicate plan_exercises.id: ${item.id}.');
      }
      if (!planDayIds.contains(item.planDayId)) {
        errors.add(
          'plan_exercises[${item.id}].plan_day_id ${item.planDayId} references '
          'missing plan_days row.',
        );
      }
      _checkEnum(
        'plan_exercises[${item.id}].movement_pattern',
        item.movementPattern,
        MovementPattern.fromDbValue,
        errors,
      );
      if (!knownExerciseIds.contains(item.exerciseId)) {
        errors.add(
          'plan_exercises[${item.id}].exercise_id "${item.exerciseId}" is not '
          'in the bundled exercise catalog.',
        );
      }
      _validateSlotPrescriptions(
        prefix: 'plan_exercises[${item.id}]',
        targetSets: item.targetSets,
        repMin: item.repMin,
        repMax: item.repMax,
        restSeconds: item.restSeconds,
        errors: errors,
      );
    }
  }

  static Set<int> _validateSessions(
    List<BackupWorkoutSession> sessions,
    Set<int> planIds,
    Set<int> planDayIds,
    List<String> errors,
  ) {
    final ids = <int>{};
    for (final session in sessions) {
      if (!ids.add(session.id)) {
        errors.add('Duplicate workout_sessions.id: ${session.id}.');
      }
      _checkEnum(
        'workout_sessions[${session.id}].environment_used',
        session.environmentUsed,
        TrainingEnvironment.fromDbValue,
        errors,
      );
      _checkEnum(
        'workout_sessions[${session.id}].status',
        session.status,
        SessionStatus.fromDbValue,
        errors,
      );
      if (session.planId != null && !planIds.contains(session.planId)) {
        errors.add(
          'workout_sessions[${session.id}].plan_id ${session.planId} '
          'references missing workout_plans row.',
        );
      }
      if (session.planDayId != null &&
          !planDayIds.contains(session.planDayId)) {
        errors.add(
          'workout_sessions[${session.id}].plan_day_id ${session.planDayId} '
          'references missing plan_days row.',
        );
      }
    }
    return ids;
  }

  static Map<int, int> _validateSessionExercises(
    List<BackupSessionExercise> items,
    Set<int> sessionIds,
    Set<String> knownExerciseIds,
    List<String> errors,
  ) {
    final sessionByExerciseId = <int, int>{};
    for (final item in items) {
      if (sessionByExerciseId.containsKey(item.id)) {
        errors.add('Duplicate session_exercises.id: ${item.id}.');
      } else {
        sessionByExerciseId[item.id] = item.sessionId;
      }
      if (!sessionIds.contains(item.sessionId)) {
        errors.add(
          'session_exercises[${item.id}].session_id ${item.sessionId} '
          'references missing workout_sessions row.',
        );
      }
      _checkEnum(
        'session_exercises[${item.id}].movement_pattern',
        item.movementPattern,
        MovementPattern.fromDbValue,
        errors,
      );
      if (!knownExerciseIds.contains(item.exerciseId)) {
        errors.add(
          'session_exercises[${item.id}].exercise_id "${item.exerciseId}" is '
          'not in the bundled exercise catalog.',
        );
      }
      _validateSlotPrescriptions(
        prefix: 'session_exercises[${item.id}]',
        targetSets: item.targetSets,
        repMin: item.repMin,
        repMax: item.repMax,
        restSeconds: item.restSeconds,
        errors: errors,
      );
    }
    return sessionByExerciseId;
  }

  static void _validateLoggedSets(
    List<BackupLoggedSet> sets,
    Set<int> sessionIds,
    Map<int, int> sessionByExerciseId,
    Set<String> knownExerciseIds,
    List<String> errors,
  ) {
    final ids = <int>{};
    for (final loggedSet in sets) {
      if (!ids.add(loggedSet.id)) {
        errors.add('Duplicate logged_sets.id: ${loggedSet.id}.');
      }
      if (!sessionIds.contains(loggedSet.sessionId)) {
        errors.add(
          'logged_sets[${loggedSet.id}].session_id ${loggedSet.sessionId} '
          'references missing workout_sessions row.',
        );
      }
      final parentSessionId = sessionByExerciseId[loggedSet.sessionExerciseId];
      if (parentSessionId == null) {
        errors.add(
          'logged_sets[${loggedSet.id}].session_exercise_id '
          '${loggedSet.sessionExerciseId} references missing '
          'session_exercises row.',
        );
      } else if (parentSessionId != loggedSet.sessionId) {
        errors.add(
          'logged_sets[${loggedSet.id}] links session_id '
          '${loggedSet.sessionId} to session_exercise_id '
          '${loggedSet.sessionExerciseId} owned by session $parentSessionId.',
        );
      }
      if (!knownExerciseIds.contains(loggedSet.exerciseId)) {
        errors.add(
          'logged_sets[${loggedSet.id}].exercise_id "${loggedSet.exerciseId}" '
          'is not in the bundled exercise catalog.',
        );
      }
      if (loggedSet.setNumber < 1) {
        errors.add(
          'logged_sets[${loggedSet.id}].set_number must be >= 1, '
          'got ${loggedSet.setNumber}.',
        );
      }
      if (!loggedSet.weightKg.isFinite || loggedSet.weightKg < 0) {
        errors.add(
          'logged_sets[${loggedSet.id}].weight_kg must be >= 0, '
          'got ${loggedSet.weightKg}.',
        );
      }
      if (loggedSet.reps < 0) {
        errors.add(
          'logged_sets[${loggedSet.id}].reps must be >= 0, '
          'got ${loggedSet.reps}.',
        );
      }
    }
  }

  static void _validateCalorieEntries(
    List<BackupCalorieEntry> entries,
    List<String> errors,
  ) {
    final ids = <int>{};
    for (final entry in entries) {
      if (!ids.add(entry.id)) {
        errors.add('Duplicate calorie_entries.id: ${entry.id}.');
      }
      if (!_dateIsoPattern.hasMatch(entry.dateIso)) {
        errors.add(
          'calorie_entries[${entry.id}].date_iso must match YYYY-MM-DD, '
          'got "${entry.dateIso}".',
        );
      }
      if (entry.calories < 0) {
        errors.add(
          'calorie_entries[${entry.id}].calories must be >= 0, '
          'got ${entry.calories}.',
        );
      }
      if (entry.proteinG < 0) {
        errors.add(
          'calorie_entries[${entry.id}].protein_g must be >= 0, '
          'got ${entry.proteinG}.',
        );
      }
    }
  }

  static void _validateSetupRuns(
    List<BackupSetupRun> runs,
    Set<int> planIds,
    List<String> errors,
  ) {
    final ids = <int>{};
    for (final run in runs) {
      if (!ids.add(run.id)) {
        errors.add('Duplicate setup_runs.id: ${run.id}.');
      }
      _checkEnum(
        'setup_runs[${run.id}].source',
        run.source,
        SetupRunSource.fromDbValue,
        errors,
      );
      _checkEnum(
        'setup_runs[${run.id}].split_type',
        run.splitType,
        SplitType.fromDbValue,
        errors,
      );
      _checkEnum(
        'setup_runs[${run.id}].environment',
        run.environment,
        TrainingEnvironment.fromDbValue,
        errors,
      );
      _checkEnum(
        'setup_runs[${run.id}].goal',
        run.goal,
        FitnessGoal.fromDbValue,
        errors,
      );
      _checkEnum(
        'setup_runs[${run.id}].activity_level',
        run.activityLevel,
        ActivityLevel.fromDbValue,
        errors,
      );
      if (run.planId != null && !planIds.contains(run.planId)) {
        errors.add(
          'setup_runs[${run.id}].plan_id ${run.planId} references missing '
          'workout_plans row.',
        );
      }
      if (run.daysPerWeek < 2 || run.daysPerWeek > 6) {
        errors.add(
          'setup_runs[${run.id}].days_per_week must be in 2..6, '
          'got ${run.daysPerWeek}.',
        );
      }
      if (!run.weightKg.isFinite || run.weightKg <= 0) {
        errors.add(
          'setup_runs[${run.id}].weight_kg must be > 0, got ${run.weightKg}.',
        );
      }
      if (run.targetCalories < 0) {
        errors.add(
          'setup_runs[${run.id}].target_calories must be >= 0, '
          'got ${run.targetCalories}.',
        );
      }
      if (run.proteinG < 0) {
        errors.add(
          'setup_runs[${run.id}].protein_g must be >= 0, got ${run.proteinG}.',
        );
      }
      _checkEquipmentListJson(
        'setup_runs[${run.id}].equipment_json',
        run.equipmentJson,
        errors,
      );
    }
  }

  static void _validateSlotPrescriptions({
    required String prefix,
    required int targetSets,
    required int repMin,
    required int repMax,
    required int restSeconds,
    required List<String> errors,
  }) {
    if (targetSets < 1) {
      errors.add('$prefix.target_sets must be >= 1, got $targetSets.');
    }
    if (repMin < 1) {
      errors.add('$prefix.rep_min must be >= 1, got $repMin.');
    }
    if (repMax < repMin) {
      errors.add('$prefix.rep_max ($repMax) must be >= rep_min ($repMin).');
    }
    if (restSeconds < 0) {
      errors.add('$prefix.rest_seconds must be >= 0, got $restSeconds.');
    }
  }

  static void _checkEnum(
    String field,
    String value,
    Object Function(String) parser,
    List<String> errors,
  ) {
    try {
      parser(value);
    } on FormatException {
      errors.add('Invalid enum value for $field: "$value".');
    }
  }

  static void _checkEquipmentListJson(
    String field,
    String rawJson,
    List<String> errors,
  ) {
    final Object? decoded;
    try {
      decoded = jsonDecode(rawJson);
    } on FormatException {
      errors.add('$field is not valid JSON.');
      return;
    }

    if (decoded is! List<Object?>) {
      errors.add('$field must be a JSON array of equipment tags.');
      return;
    }

    for (final item in decoded) {
      if (item is! String) {
        errors.add('$field must contain only strings, got $item.');
        continue;
      }
      _checkEnum(field, item, EquipmentTag.fromDbValue, errors);
    }
  }
}
