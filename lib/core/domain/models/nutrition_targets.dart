final class NutritionTargets {
  const NutritionTargets({
    required this.bmr,
    required this.tdee,
    required this.targetCalories,
    required this.proteinG,
    required this.fatG,
    required this.carbsG,
  });

  factory NutritionTargets.fromJson(Map<String, dynamic> json) {
    return NutritionTargets(
      bmr: _requireDouble(json, 'bmr'),
      tdee: _requireDouble(json, 'tdee'),
      targetCalories: _requireInt(json, 'target_calories'),
      proteinG: _requireInt(json, 'protein_g'),
      fatG: _requireInt(json, 'fat_g'),
      carbsG: _requireInt(json, 'carbs_g'),
    );
  }

  final double bmr;
  final double tdee;
  final int targetCalories;
  final int proteinG;
  final int fatG;
  final int carbsG;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'bmr': bmr,
      'tdee': tdee,
      'target_calories': targetCalories,
      'protein_g': proteinG,
      'fat_g': fatG,
      'carbs_g': carbsG,
    };
  }

  NutritionTargets copyWith({
    double? bmr,
    double? tdee,
    int? targetCalories,
    int? proteinG,
    int? fatG,
    int? carbsG,
  }) {
    return NutritionTargets(
      bmr: bmr ?? this.bmr,
      tdee: tdee ?? this.tdee,
      targetCalories: targetCalories ?? this.targetCalories,
      proteinG: proteinG ?? this.proteinG,
      fatG: fatG ?? this.fatG,
      carbsG: carbsG ?? this.carbsG,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is NutritionTargets &&
        other.bmr == bmr &&
        other.tdee == tdee &&
        other.targetCalories == targetCalories &&
        other.proteinG == proteinG &&
        other.fatG == fatG &&
        other.carbsG == carbsG;
  }

  @override
  int get hashCode =>
      Object.hash(bmr, tdee, targetCalories, proteinG, fatG, carbsG);

  @override
  String toString() =>
      'NutritionTargets(target: $targetCalories kcal, P: ${proteinG}g, '
      'F: ${fatG}g, C: ${carbsG}g)';
}

double _requireDouble(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is num) return value.toDouble();
  throw FormatException('Expected num for "$key", got $value');
}

int _requireInt(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is int) return value;
  throw FormatException('Expected int for "$key", got $value');
}
