import 'package:collection/collection.dart';

import 'enums.dart';
import 'exercise_item.dart';

const ListEquality<GeneratedPlanExercise> _planExerciseListEq =
    ListEquality<GeneratedPlanExercise>();
const ListEquality<GeneratedPlanDay> _planDayListEq =
    ListEquality<GeneratedPlanDay>();

final class GeneratedPlanExercise {
  const GeneratedPlanExercise({
    required this.sortOrder,
    required this.movementPattern,
    required this.exerciseId,
    required this.exerciseName,
    required this.targetSets,
    required this.repMin,
    required this.repMax,
    required this.restSeconds,
  });

  factory GeneratedPlanExercise.fromJson(Map<String, dynamic> json) {
    return GeneratedPlanExercise(
      sortOrder: _requireInt(json, 'sort_order'),
      movementPattern:
          MovementPattern.fromDbValue(_requireString(json, 'movement_pattern')),
      exerciseId: _requireString(json, 'exercise_id'),
      exerciseName: _requireString(json, 'exercise_name'),
      targetSets: _requireInt(json, 'target_sets'),
      repMin: _requireInt(json, 'rep_min'),
      repMax: _requireInt(json, 'rep_max'),
      restSeconds: _requireInt(json, 'rest_seconds'),
    );
  }

  final int sortOrder;
  final MovementPattern movementPattern;
  final String exerciseId;
  final String exerciseName;
  final int targetSets;
  final int repMin;
  final int repMax;
  final int restSeconds;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'sort_order': sortOrder,
      'movement_pattern': movementPattern.dbValue,
      'exercise_id': exerciseId,
      'exercise_name': exerciseName,
      'target_sets': targetSets,
      'rep_min': repMin,
      'rep_max': repMax,
      'rest_seconds': restSeconds,
    };
  }

  GeneratedPlanExercise copyWith({
    int? sortOrder,
    MovementPattern? movementPattern,
    String? exerciseId,
    String? exerciseName,
    int? targetSets,
    int? repMin,
    int? repMax,
    int? restSeconds,
  }) {
    return GeneratedPlanExercise(
      sortOrder: sortOrder ?? this.sortOrder,
      movementPattern: movementPattern ?? this.movementPattern,
      exerciseId: exerciseId ?? this.exerciseId,
      exerciseName: exerciseName ?? this.exerciseName,
      targetSets: targetSets ?? this.targetSets,
      repMin: repMin ?? this.repMin,
      repMax: repMax ?? this.repMax,
      restSeconds: restSeconds ?? this.restSeconds,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is GeneratedPlanExercise &&
        other.sortOrder == sortOrder &&
        other.movementPattern == movementPattern &&
        other.exerciseId == exerciseId &&
        other.exerciseName == exerciseName &&
        other.targetSets == targetSets &&
        other.repMin == repMin &&
        other.repMax == repMax &&
        other.restSeconds == restSeconds;
  }

  @override
  int get hashCode => Object.hash(
        sortOrder,
        movementPattern,
        exerciseId,
        exerciseName,
        targetSets,
        repMin,
        repMax,
        restSeconds,
      );

  @override
  String toString() =>
      'GeneratedPlanExercise($sortOrder: $exerciseName, $targetSets x $repMin-$repMax)';
}

final class GeneratedPlanDay {
  const GeneratedPlanDay({
    required this.dayIndex,
    required this.label,
    required this.exercises,
  });

  factory GeneratedPlanDay.fromJson(Map<String, dynamic> json) {
    final rawExercises = _requireList(json, 'exercises');
    final exercises = List<GeneratedPlanExercise>.unmodifiable(
      rawExercises.map((Object? item) {
        if (item is! Map<String, dynamic>) {
          throw FormatException(
            'Field "exercises" must contain JSON objects, got $item',
          );
        }
        return GeneratedPlanExercise.fromJson(item);
      }),
    );

    return GeneratedPlanDay(
      dayIndex: _requireInt(json, 'day_index'),
      label: _requireString(json, 'label'),
      exercises: exercises,
    );
  }

  final int dayIndex;
  final String label;
  final List<GeneratedPlanExercise> exercises;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'day_index': dayIndex,
      'label': label,
      'exercises': exercises.map((e) => e.toJson()).toList(),
    };
  }

  GeneratedPlanDay copyWith({
    int? dayIndex,
    String? label,
    List<GeneratedPlanExercise>? exercises,
  }) {
    return GeneratedPlanDay(
      dayIndex: dayIndex ?? this.dayIndex,
      label: label ?? this.label,
      exercises: exercises ?? this.exercises,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is GeneratedPlanDay &&
        other.dayIndex == dayIndex &&
        other.label == label &&
        _planExerciseListEq.equals(other.exercises, exercises);
  }

  @override
  int get hashCode =>
      Object.hash(dayIndex, label, _planExerciseListEq.hash(exercises));

  @override
  String toString() =>
      'GeneratedPlanDay($dayIndex: $label, ${exercises.length} exercises)';
}

final class GeneratedPlan {
  const GeneratedPlan({
    required this.name,
    required this.splitType,
    required this.environment,
    required this.daysPerWeek,
    required this.days,
  });

  factory GeneratedPlan.fromJson(Map<String, dynamic> json) {
    final rawDays = _requireList(json, 'days');
    final days = List<GeneratedPlanDay>.unmodifiable(
      rawDays.map((Object? item) {
        if (item is! Map<String, dynamic>) {
          throw FormatException(
            'Field "days" must contain JSON objects, got $item',
          );
        }
        return GeneratedPlanDay.fromJson(item);
      }),
    );

    return GeneratedPlan(
      name: _requireString(json, 'name'),
      splitType: SplitType.fromDbValue(_requireString(json, 'split_type')),
      environment:
          TrainingEnvironment.fromDbValue(_requireString(json, 'environment')),
      daysPerWeek: _requireInt(json, 'days_per_week'),
      days: days,
    );
  }

  final String name;
  final SplitType splitType;
  final TrainingEnvironment environment;
  final int daysPerWeek;
  final List<GeneratedPlanDay> days;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'name': name,
      'split_type': splitType.dbValue,
      'environment': environment.dbValue,
      'days_per_week': daysPerWeek,
      'days': days.map((d) => d.toJson()).toList(),
    };
  }

  GeneratedPlan copyWith({
    String? name,
    SplitType? splitType,
    TrainingEnvironment? environment,
    int? daysPerWeek,
    List<GeneratedPlanDay>? days,
  }) {
    return GeneratedPlan(
      name: name ?? this.name,
      splitType: splitType ?? this.splitType,
      environment: environment ?? this.environment,
      daysPerWeek: daysPerWeek ?? this.daysPerWeek,
      days: days ?? this.days,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is GeneratedPlan &&
        other.name == name &&
        other.splitType == splitType &&
        other.environment == environment &&
        other.daysPerWeek == daysPerWeek &&
        _planDayListEq.equals(other.days, days);
  }

  @override
  int get hashCode => Object.hash(
        name,
        splitType,
        environment,
        daysPerWeek,
        _planDayListEq.hash(days),
      );

  @override
  String toString() =>
      'GeneratedPlan($name, ${splitType.dbValue}, ${environment.dbValue}, '
      '${daysPerWeek}d/wk, ${days.length} templates)';
}

/// Output of resolving a plan day against an alternate equipment profile
/// for a one-session Gym/Home override without mutating the saved plan.
final class ResolvedExerciseSlot {
  const ResolvedExerciseSlot({
    required this.sortOrder,
    required this.movementPattern,
    required this.originalExerciseId,
    required this.resolvedExercise,
    required this.wasSubstituted,
  });

  factory ResolvedExerciseSlot.fromJson(Map<String, dynamic> json) {
    return ResolvedExerciseSlot(
      sortOrder: _requireInt(json, 'sort_order'),
      movementPattern:
          MovementPattern.fromDbValue(_requireString(json, 'movement_pattern')),
      originalExerciseId: _requireString(json, 'original_exercise_id'),
      resolvedExercise:
          ExerciseItem.fromJson(_requireMap(json, 'resolved_exercise')),
      wasSubstituted: _requireBool(json, 'was_substituted'),
    );
  }

  final int sortOrder;
  final MovementPattern movementPattern;
  final String originalExerciseId;
  final ExerciseItem resolvedExercise;
  final bool wasSubstituted;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'sort_order': sortOrder,
      'movement_pattern': movementPattern.dbValue,
      'original_exercise_id': originalExerciseId,
      'resolved_exercise': resolvedExercise.toJson(),
      'was_substituted': wasSubstituted,
    };
  }

  ResolvedExerciseSlot copyWith({
    int? sortOrder,
    MovementPattern? movementPattern,
    String? originalExerciseId,
    ExerciseItem? resolvedExercise,
    bool? wasSubstituted,
  }) {
    return ResolvedExerciseSlot(
      sortOrder: sortOrder ?? this.sortOrder,
      movementPattern: movementPattern ?? this.movementPattern,
      originalExerciseId: originalExerciseId ?? this.originalExerciseId,
      resolvedExercise: resolvedExercise ?? this.resolvedExercise,
      wasSubstituted: wasSubstituted ?? this.wasSubstituted,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ResolvedExerciseSlot &&
        other.sortOrder == sortOrder &&
        other.movementPattern == movementPattern &&
        other.originalExerciseId == originalExerciseId &&
        other.resolvedExercise == resolvedExercise &&
        other.wasSubstituted == wasSubstituted;
  }

  @override
  int get hashCode => Object.hash(
        sortOrder,
        movementPattern,
        originalExerciseId,
        resolvedExercise,
        wasSubstituted,
      );

  @override
  String toString() =>
      'ResolvedExerciseSlot($sortOrder: $originalExerciseId -> '
      '${resolvedExercise.id}, substituted: $wasSubstituted)';
}

String _requireString(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is String) return value;
  throw FormatException('Expected String for "$key", got $value');
}

int _requireInt(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is int) return value;
  throw FormatException('Expected int for "$key", got $value');
}

bool _requireBool(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is bool) return value;
  throw FormatException('Expected bool for "$key", got $value');
}

List<Object?> _requireList(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is List<Object?>) return value;
  throw FormatException('Expected List for "$key", got $value');
}

Map<String, dynamic> _requireMap(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is Map<String, dynamic>) return value;
  throw FormatException('Expected Map for "$key", got $value');
}
