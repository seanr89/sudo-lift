import 'dart:convert';

import 'package:drift/drift.dart';

import '../domain/models/enums.dart';

/// Stores [DateTime] values as Unix epoch milliseconds in SQLite `INTEGER`
/// columns to preserve full precision and match `BackupPayload` verbatim.
class EpochMillisConverter extends TypeConverter<DateTime, int> {
  const EpochMillisConverter();

  @override
  DateTime fromSql(int fromDb) => DateTime.fromMillisecondsSinceEpoch(fromDb);

  @override
  int toSql(DateTime value) => value.millisecondsSinceEpoch;
}

class BiologicalSexConverter extends TypeConverter<BiologicalSex, String> {
  const BiologicalSexConverter();

  @override
  BiologicalSex fromSql(String fromDb) => BiologicalSex.fromDbValue(fromDb);

  @override
  String toSql(BiologicalSex value) => value.dbValue;
}

class ActivityLevelConverter extends TypeConverter<ActivityLevel, String> {
  const ActivityLevelConverter();

  @override
  ActivityLevel fromSql(String fromDb) => ActivityLevel.fromDbValue(fromDb);

  @override
  String toSql(ActivityLevel value) => value.dbValue;
}

class FitnessGoalConverter extends TypeConverter<FitnessGoal, String> {
  const FitnessGoalConverter();

  @override
  FitnessGoal fromSql(String fromDb) => FitnessGoal.fromDbValue(fromDb);

  @override
  String toSql(FitnessGoal value) => value.dbValue;
}

class UnitSystemConverter extends TypeConverter<UnitSystem, String> {
  const UnitSystemConverter();

  @override
  UnitSystem fromSql(String fromDb) => UnitSystem.fromDbValue(fromDb);

  @override
  String toSql(UnitSystem value) => value.dbValue;
}

class AppThemeModeConverter extends TypeConverter<AppThemeMode, String> {
  const AppThemeModeConverter();

  @override
  AppThemeMode fromSql(String fromDb) => AppThemeMode.fromDbValue(fromDb);

  @override
  String toSql(AppThemeMode value) => value.dbValue;
}

class TrainingEnvironmentConverter
    extends TypeConverter<TrainingEnvironment, String> {
  const TrainingEnvironmentConverter();

  @override
  TrainingEnvironment fromSql(String fromDb) =>
      TrainingEnvironment.fromDbValue(fromDb);

  @override
  String toSql(TrainingEnvironment value) => value.dbValue;
}

class SplitTypeConverter extends TypeConverter<SplitType, String> {
  const SplitTypeConverter();

  @override
  SplitType fromSql(String fromDb) => SplitType.fromDbValue(fromDb);

  @override
  String toSql(SplitType value) => value.dbValue;
}

class SessionStatusConverter extends TypeConverter<SessionStatus, String> {
  const SessionStatusConverter();

  @override
  SessionStatus fromSql(String fromDb) => SessionStatus.fromDbValue(fromDb);

  @override
  String toSql(SessionStatus value) => value.dbValue;
}

class MovementPatternConverter extends TypeConverter<MovementPattern, String> {
  const MovementPatternConverter();

  @override
  MovementPattern fromSql(String fromDb) => MovementPattern.fromDbValue(fromDb);

  @override
  String toSql(MovementPattern value) => value.dbValue;
}

class SetupRunSourceConverter extends TypeConverter<SetupRunSource, String> {
  const SetupRunSourceConverter();

  @override
  SetupRunSource fromSql(String fromDb) => SetupRunSource.fromDbValue(fromDb);

  @override
  String toSql(SetupRunSource value) => value.dbValue;
}

/// Encodes a list of strings to a JSON array string.
String encodeStringList(List<String> values) => jsonEncode(values);

/// Safely decodes a JSON array string into a `List<String>`.
List<String> decodeStringList(String rawJson) {
  final Object? decoded = jsonDecode(rawJson);
  if (decoded is! List<Object?>) {
    throw FormatException('Expected JSON array of strings, got: $rawJson');
  }
  return decoded.map((Object? item) {
    if (item is! String) {
      throw FormatException('Expected string item in JSON array, got: $item');
    }
    return item;
  }).toList();
}

/// Encodes a list of [EquipmentTag] values to a JSON array string.
String encodeEquipmentTags(Iterable<EquipmentTag> tags) {
  return jsonEncode(tags.map((EquipmentTag t) => t.dbValue).toList());
}

/// Decodes a JSON array string into a list of [EquipmentTag] values.
List<EquipmentTag> decodeEquipmentTags(String rawJson) {
  return decodeStringList(rawJson).map(EquipmentTag.fromDbValue).toList();
}

/// 1. Single active user profile row (`id = 1` in v1).
@DataClassName('UserProfile')
class UserProfiles extends Table {
  @override
  String get tableName => 'user_profiles';

  IntColumn get id => integer().withDefault(const Constant<int>(1))();
  IntColumn get age => integer()();
  TextColumn get sex => text().map(const BiologicalSexConverter())();
  RealColumn get heightCm => real()();
  RealColumn get weightKg => real()();
  TextColumn get activityLevel => text().map(const ActivityLevelConverter())();
  TextColumn get goal => text().map(const FitnessGoalConverter())();
  IntColumn get daysPerWeek => integer()();
  TextColumn get activeEnvironment =>
      text().map(const TrainingEnvironmentConverter())();
  TextColumn get gymEquipmentJson => text()();
  TextColumn get homeEquipmentJson => text()();
  TextColumn get unitSystem => text()
      .map(const UnitSystemConverter())
      .withDefault(const Constant<String>('metric'))();
  TextColumn get themeMode => text()
      .map(const AppThemeModeConverter())
      .withDefault(const Constant<String>('system'))();
  BoolColumn get wakelockEnabled =>
      boolean().withDefault(const Constant<bool>(true))();
  IntColumn get catalogVersion =>
      integer().withDefault(const Constant<int>(0))();
  IntColumn get updatedAt => integer().map(const EpochMillisConverter())();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

/// 2. Historical body-weight log entries (canonical metric `kg`).
@DataClassName('WeightLog')
class WeightLogs extends Table {
  @override
  String get tableName => 'weight_logs';

  IntColumn get id => integer().autoIncrement()();
  RealColumn get weightKg => real()();
  IntColumn get recordedAt => integer().map(const EpochMillisConverter())();
  TextColumn get note => text().nullable()();
}

/// 3. Pre-seeded static exercise catalog.
@DataClassName('Exercise')
class Exercises extends Table {
  @override
  String get tableName => 'exercises';

  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get movementPattern =>
      text().map(const MovementPatternConverter())();
  TextColumn get primaryMuscle => text()();
  TextColumn get requiredEquipmentJson => text()();
  IntColumn get priority => integer()();
  BoolColumn get isCompound => boolean()();
  BoolColumn get isBodyweight => boolean()();
  IntColumn get defaultRepMin => integer()();
  IntColumn get defaultRepMax => integer()();
  IntColumn get defaultRestSeconds => integer()();
  TextColumn get cues => text()();
  BoolColumn get isCustom => boolean().withDefault(const Constant<bool>(false))();
  BoolColumn get isArchived =>
      boolean().withDefault(const Constant<bool>(false))();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

/// 4. Workout plan header (exactly one active plan; older ones archived).
@DataClassName('WorkoutPlan')
class WorkoutPlans extends Table {
  @override
  String get tableName => 'workout_plans';

  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  TextColumn get splitType => text().map(const SplitTypeConverter())();
  TextColumn get environment =>
      text().map(const TrainingEnvironmentConverter())();
  IntColumn get daysPerWeek => integer()();
  IntColumn get nextDayIndex => integer().withDefault(const Constant<int>(0))();
  BoolColumn get isActive => boolean().withDefault(const Constant<bool>(true))();
  IntColumn get createdAt => integer().map(const EpochMillisConverter())();
}

/// 5. Template days within a workout plan rotation.
@DataClassName('PlanDay')
class PlanDays extends Table {
  @override
  String get tableName => 'plan_days';

  IntColumn get id => integer().autoIncrement()();
  IntColumn get planId =>
      integer().references(WorkoutPlans, #id, onDelete: KeyAction.cascade)();
  IntColumn get dayIndex => integer()();
  TextColumn get label => text()();
}

/// 6. Exercise slots belonging to a [PlanDays] template.
@DataClassName('PlanExercise')
class PlanExercises extends Table {
  @override
  String get tableName => 'plan_exercises';

  IntColumn get id => integer().autoIncrement()();
  IntColumn get planDayId =>
      integer().references(PlanDays, #id, onDelete: KeyAction.cascade)();
  IntColumn get sortOrder => integer()();
  TextColumn get movementPattern =>
      text().map(const MovementPatternConverter())();
  TextColumn get exerciseId => text().references(Exercises, #id)();
  IntColumn get targetSets => integer().withDefault(const Constant<int>(3))();
  IntColumn get repMin => integer()();
  IntColumn get repMax => integer()();
  IntColumn get restSeconds => integer()();
}

/// 7. Active, completed, or discarded workout sessions.
@DataClassName('WorkoutSession')
class WorkoutSessions extends Table {
  @override
  String get tableName => 'workout_sessions';

  IntColumn get id => integer().autoIncrement()();
  IntColumn get planId => integer()
      .nullable()
      .references(WorkoutPlans, #id, onDelete: KeyAction.setNull)();
  IntColumn get planDayId => integer()
      .nullable()
      .references(PlanDays, #id, onDelete: KeyAction.setNull)();
  TextColumn get dayLabel => text()();
  TextColumn get environmentUsed =>
      text().map(const TrainingEnvironmentConverter())();
  TextColumn get status => text().map(const SessionStatusConverter())();
  IntColumn get startedAt => integer().map(const EpochMillisConverter())();
  IntColumn get completedAt =>
      integer().nullable().map(const EpochMillisConverter())();
  IntColumn get restEndEpochMs => integer().nullable()();
}

/// 8. Normalized exercise snapshot per session (supports crash recovery &
/// one-session Gym/Home overrides without mutating `plan_exercises`).
@DataClassName('SessionExercise')
class SessionExercises extends Table {
  @override
  String get tableName => 'session_exercises';

  IntColumn get id => integer().autoIncrement()();
  IntColumn get sessionId =>
      integer().references(WorkoutSessions, #id, onDelete: KeyAction.cascade)();
  IntColumn get sortOrder => integer()();
  TextColumn get movementPattern =>
      text().map(const MovementPatternConverter())();
  TextColumn get exerciseId => text().references(Exercises, #id)();
  IntColumn get targetSets => integer()();
  IntColumn get repMin => integer()();
  IntColumn get repMax => integer()();
  IntColumn get restSeconds => integer()();
}

/// 9. Individual working sets logged during a workout session.
@DataClassName('LoggedSet')
class LoggedSets extends Table {
  @override
  String get tableName => 'logged_sets';

  IntColumn get id => integer().autoIncrement()();
  IntColumn get sessionId =>
      integer().references(WorkoutSessions, #id, onDelete: KeyAction.cascade)();
  IntColumn get sessionExerciseId => integer()
      .references(SessionExercises, #id, onDelete: KeyAction.cascade)();
  TextColumn get exerciseId => text().references(Exercises, #id)();
  IntColumn get setNumber => integer()();
  RealColumn get weightKg => real().withDefault(const Constant<double>(0.0))();
  IntColumn get reps => integer().withDefault(const Constant<int>(0))();
  BoolColumn get isCompleted =>
      boolean().withDefault(const Constant<bool>(false))();
  IntColumn get completedAt =>
      integer().nullable().map(const EpochMillisConverter())();
}

/// 10. Manual daily calorie & protein entries.
@DataClassName('CalorieEntry')
class CalorieEntries extends Table {
  @override
  String get tableName => 'calorie_entries';

  IntColumn get id => integer().autoIncrement()();
  TextColumn get dateIso => text()();
  TextColumn get label => text()();
  IntColumn get calories => integer()();
  IntColumn get proteinG => integer()();
  IntColumn get createdAt => integer().map(const EpochMillisConverter())();
}

/// 11. Historical snapshots of onboarding / setup runs and plan activations.
@DataClassName('SetupRun')
class SetupRuns extends Table {
  @override
  String get tableName => 'setup_runs';

  IntColumn get id => integer().autoIncrement()();
  TextColumn get source => text().map(const SetupRunSourceConverter())();
  IntColumn get planId => integer()
      .nullable()
      .references(WorkoutPlans, #id, onDelete: KeyAction.setNull)();
  TextColumn get planName => text()();
  TextColumn get splitType => text().map(const SplitTypeConverter())();
  TextColumn get environment =>
      text().map(const TrainingEnvironmentConverter())();
  IntColumn get daysPerWeek => integer()();
  TextColumn get goal => text().map(const FitnessGoalConverter())();
  TextColumn get activityLevel => text().map(const ActivityLevelConverter())();
  RealColumn get weightKg => real()();
  IntColumn get targetCalories => integer()();
  IntColumn get proteinG => integer()();
  TextColumn get equipmentJson => text()();
  IntColumn get createdAt => integer().map(const EpochMillisConverter())();
}
