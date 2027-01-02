import 'package:collection/collection.dart';

import 'enums.dart';

const ListEquality<EquipmentTag> _equipmentListEq =
    ListEquality<EquipmentTag>();
const ListEquality<ExerciseItem> _exerciseListEq =
    ListEquality<ExerciseItem>();

final class ExerciseItem {
  const ExerciseItem({
    required this.id,
    required this.name,
    required this.movementPattern,
    required this.primaryMuscle,
    required this.requiredEquipment,
    required this.priority,
    required this.isCompound,
    required this.isBodyweight,
    required this.defaultRepMin,
    required this.defaultRepMax,
    required this.defaultRestSeconds,
    required this.cues,
    this.isCustom = false,
    this.isArchived = false,
  });

  factory ExerciseItem.fromJson(Map<String, dynamic> json) {
    final rawEquipment = _requireList(json, 'required_equipment');
    final equipment = List<EquipmentTag>.unmodifiable(
      rawEquipment.map((Object? item) {
        if (item is! String) {
          throw FormatException(
            'Field "required_equipment" must contain strings, got $item',
          );
        }
        return EquipmentTag.fromDbValue(item);
      }),
    );

    return ExerciseItem(
      id: _requireString(json, 'id'),
      name: _requireString(json, 'name'),
      movementPattern:
          MovementPattern.fromDbValue(_requireString(json, 'movement_pattern')),
      primaryMuscle: _requireString(json, 'primary_muscle'),
      requiredEquipment: equipment,
      priority: _requireInt(json, 'priority'),
      isCompound: _requireBool(json, 'is_compound'),
      isBodyweight: _requireBool(json, 'is_bodyweight'),
      defaultRepMin: _requireInt(json, 'default_rep_min'),
      defaultRepMax: _requireInt(json, 'default_rep_max'),
      defaultRestSeconds: _requireInt(json, 'default_rest_seconds'),
      cues: _requireString(json, 'cues'),
      isCustom: _optionalBool(json, 'is_custom') ?? false,
      isArchived: _optionalBool(json, 'is_archived') ?? false,
    );
  }

  final String id;
  final String name;
  final MovementPattern movementPattern;
  final String primaryMuscle;
  final List<EquipmentTag> requiredEquipment;
  final int priority;
  final bool isCompound;
  final bool isBodyweight;
  final int defaultRepMin;
  final int defaultRepMax;
  final int defaultRestSeconds;
  final String cues;
  final bool isCustom;
  final bool isArchived;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'name': name,
      'movement_pattern': movementPattern.dbValue,
      'primary_muscle': primaryMuscle,
      'required_equipment':
          requiredEquipment.map((tag) => tag.dbValue).toList(),
      'priority': priority,
      'is_compound': isCompound,
      'is_bodyweight': isBodyweight,
      'default_rep_min': defaultRepMin,
      'default_rep_max': defaultRepMax,
      'default_rest_seconds': defaultRestSeconds,
      'cues': cues,
      if (isCustom) 'is_custom': isCustom,
      if (isArchived) 'is_archived': isArchived,
    };
  }

  ExerciseItem copyWith({
    String? id,
    String? name,
    MovementPattern? movementPattern,
    String? primaryMuscle,
    List<EquipmentTag>? requiredEquipment,
    int? priority,
    bool? isCompound,
    bool? isBodyweight,
    int? defaultRepMin,
    int? defaultRepMax,
    int? defaultRestSeconds,
    String? cues,
    bool? isCustom,
    bool? isArchived,
  }) {
    return ExerciseItem(
      id: id ?? this.id,
      name: name ?? this.name,
      movementPattern: movementPattern ?? this.movementPattern,
      primaryMuscle: primaryMuscle ?? this.primaryMuscle,
      requiredEquipment: requiredEquipment ?? this.requiredEquipment,
      priority: priority ?? this.priority,
      isCompound: isCompound ?? this.isCompound,
      isBodyweight: isBodyweight ?? this.isBodyweight,
      defaultRepMin: defaultRepMin ?? this.defaultRepMin,
      defaultRepMax: defaultRepMax ?? this.defaultRepMax,
      defaultRestSeconds: defaultRestSeconds ?? this.defaultRestSeconds,
      cues: cues ?? this.cues,
      isCustom: isCustom ?? this.isCustom,
      isArchived: isArchived ?? this.isArchived,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ExerciseItem &&
        other.id == id &&
        other.name == name &&
        other.movementPattern == movementPattern &&
        other.primaryMuscle == primaryMuscle &&
        _equipmentListEq.equals(other.requiredEquipment, requiredEquipment) &&
        other.priority == priority &&
        other.isCompound == isCompound &&
        other.isBodyweight == isBodyweight &&
        other.defaultRepMin == defaultRepMin &&
        other.defaultRepMax == defaultRepMax &&
        other.defaultRestSeconds == defaultRestSeconds &&
        other.cues == cues &&
        other.isCustom == isCustom &&
        other.isArchived == isArchived;
  }

  @override
  int get hashCode => Object.hash(
        id,
        name,
        movementPattern,
        primaryMuscle,
        _equipmentListEq.hash(requiredEquipment),
        priority,
        isCompound,
        isBodyweight,
        defaultRepMin,
        defaultRepMax,
        defaultRestSeconds,
        cues,
        isCustom,
        isArchived,
      );

  @override
  String toString() =>
      'ExerciseItem(id: $id, name: $name, pattern: ${movementPattern.dbValue})';
}

final class ExerciseCatalog {
  const ExerciseCatalog({
    required this.catalogVersion,
    required this.exercises,
  });

  factory ExerciseCatalog.fromJson(Map<String, dynamic> json) {
    final rawExercises = _requireList(json, 'exercises');
    final exercises = List<ExerciseItem>.unmodifiable(
      rawExercises.map((Object? item) {
        if (item is! Map<String, dynamic>) {
          throw FormatException(
            'Field "exercises" must contain JSON objects, got $item',
          );
        }
        return ExerciseItem.fromJson(item);
      }),
    );

    return ExerciseCatalog(
      catalogVersion: _requireInt(json, 'catalog_version'),
      exercises: exercises,
    );
  }

  final int catalogVersion;
  final List<ExerciseItem> exercises;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'catalog_version': catalogVersion,
      'exercises': exercises.map((e) => e.toJson()).toList(),
    };
  }

  ExerciseCatalog copyWith({
    int? catalogVersion,
    List<ExerciseItem>? exercises,
  }) {
    return ExerciseCatalog(
      catalogVersion: catalogVersion ?? this.catalogVersion,
      exercises: exercises ?? this.exercises,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ExerciseCatalog &&
        other.catalogVersion == catalogVersion &&
        _exerciseListEq.equals(other.exercises, exercises);
  }

  @override
  int get hashCode => Object.hash(
        catalogVersion,
        _exerciseListEq.hash(exercises),
      );

  @override
  String toString() =>
      'ExerciseCatalog(version: $catalogVersion, exercises: ${exercises.length})';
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

bool? _optionalBool(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value == null) return null;
  if (value is bool) return value;
  throw FormatException('Expected bool? for "$key", got $value');
}

List<Object?> _requireList(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is List<Object?>) return value;
  throw FormatException('Expected List for "$key", got $value');
}
