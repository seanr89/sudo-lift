import 'package:collection/collection.dart';

const ListEquality<LoggedSetSnapshot> _setSnapshotListEq =
    ListEquality<LoggedSetSnapshot>();
const Object _unset = Object();

enum ProgressionAction {
  increaseWeight('increase_weight', 'Increase Weight'),
  increaseReps('increase_reps', 'Increase Reps'),
  maintainAndBeat('maintain_and_beat', 'Maintain & Beat'),
  initialEntry('initial_entry', 'Initial Entry');

  const ProgressionAction(this.dbValue, this.label);

  final String dbValue;
  final String label;

  static ProgressionAction fromDbValue(String value) {
    for (final entry in values) {
      if (entry.dbValue == value) return entry;
    }
    throw FormatException('Unknown ProgressionAction: "$value"', value);
  }
}

final class LoggedSetSnapshot {
  const LoggedSetSnapshot({
    required this.setNumber,
    required this.weightKg,
    required this.reps,
    required this.isCompleted,
  });

  factory LoggedSetSnapshot.fromJson(Map<String, dynamic> json) {
    return LoggedSetSnapshot(
      setNumber: _requireInt(json, 'set_number'),
      weightKg: _requireDouble(json, 'weight_kg'),
      reps: _requireInt(json, 'reps'),
      isCompleted: _requireBool(json, 'is_completed'),
    );
  }

  final int setNumber;
  final double weightKg;
  final int reps;
  final bool isCompleted;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'set_number': setNumber,
      'weight_kg': weightKg,
      'reps': reps,
      'is_completed': isCompleted,
    };
  }

  LoggedSetSnapshot copyWith({
    int? setNumber,
    double? weightKg,
    int? reps,
    bool? isCompleted,
  }) {
    return LoggedSetSnapshot(
      setNumber: setNumber ?? this.setNumber,
      weightKg: weightKg ?? this.weightKg,
      reps: reps ?? this.reps,
      isCompleted: isCompleted ?? this.isCompleted,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is LoggedSetSnapshot &&
        other.setNumber == setNumber &&
        other.weightKg == weightKg &&
        other.reps == reps &&
        other.isCompleted == isCompleted;
  }

  @override
  int get hashCode => Object.hash(setNumber, weightKg, reps, isCompleted);

  @override
  String toString() =>
      'LoggedSetSnapshot(set $setNumber: $weightKg kg x $reps, completed: $isCompleted)';
}

final class ProgressionHint {
  const ProgressionHint({
    required this.action,
    required this.message,
    this.suggestedWeightKg,
    this.suggestedReps,
    required this.prefilledSets,
  });

  factory ProgressionHint.fromJson(Map<String, dynamic> json) {
    final rawSets = _requireList(json, 'prefilled_sets');
    final prefilledSets = List<LoggedSetSnapshot>.unmodifiable(
      rawSets.map((Object? item) {
        if (item is! Map<String, dynamic>) {
          throw FormatException(
            'Field "prefilled_sets" must contain JSON objects, got $item',
          );
        }
        return LoggedSetSnapshot.fromJson(item);
      }),
    );

    return ProgressionHint(
      action: ProgressionAction.fromDbValue(_requireString(json, 'action')),
      message: _requireString(json, 'message'),
      suggestedWeightKg: _optionalDouble(json, 'suggested_weight_kg'),
      suggestedReps: _optionalInt(json, 'suggested_reps'),
      prefilledSets: prefilledSets,
    );
  }

  final ProgressionAction action;
  final String message;
  final double? suggestedWeightKg;
  final int? suggestedReps;
  final List<LoggedSetSnapshot> prefilledSets;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'action': action.dbValue,
      'message': message,
      'suggested_weight_kg': suggestedWeightKg,
      'suggested_reps': suggestedReps,
      'prefilled_sets': prefilledSets.map((s) => s.toJson()).toList(),
    };
  }

  ProgressionHint copyWith({
    ProgressionAction? action,
    String? message,
    Object? suggestedWeightKg = _unset,
    Object? suggestedReps = _unset,
    List<LoggedSetSnapshot>? prefilledSets,
  }) {
    return ProgressionHint(
      action: action ?? this.action,
      message: message ?? this.message,
      suggestedWeightKg: identical(suggestedWeightKg, _unset)
          ? this.suggestedWeightKg
          : suggestedWeightKg as double?,
      suggestedReps: identical(suggestedReps, _unset)
          ? this.suggestedReps
          : suggestedReps as int?,
      prefilledSets: prefilledSets ?? this.prefilledSets,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ProgressionHint &&
        other.action == action &&
        other.message == message &&
        other.suggestedWeightKg == suggestedWeightKg &&
        other.suggestedReps == suggestedReps &&
        _setSnapshotListEq.equals(other.prefilledSets, prefilledSets);
  }

  @override
  int get hashCode => Object.hash(
        action,
        message,
        suggestedWeightKg,
        suggestedReps,
        _setSnapshotListEq.hash(prefilledSets),
      );

  @override
  String toString() => 'ProgressionHint(${action.dbValue}: $message)';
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

double? _optionalDouble(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value == null) return null;
  if (value is num) return value.toDouble();
  throw FormatException('Expected num? for "$key", got $value');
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
