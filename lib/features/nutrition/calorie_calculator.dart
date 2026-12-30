import 'dart:math' as math;

import '../../core/domain/models/enums.dart';
import '../../core/domain/models/nutrition_targets.dart';

/// Pure-Dart Mifflin–St Jeor calorie and strength-focused macro calculator.
final class CalorieCalculator {
  const CalorieCalculator._();

  static const int kMinCaloriesMale = 1500;
  static const int kMinCaloriesFemale = 1200;
  static const double kProteinGramsPerKg = 1.8;
  static const double kFatCalorieFraction = 0.25;
  static const int kCaloriesPerGramProtein = 4;
  static const int kCaloriesPerGramCarbs = 4;
  static const int kCaloriesPerGramFat = 9;
  static const int kRoundingIncrement = 50;

  static double calculateBmr({
    required int age,
    required BiologicalSex sex,
    required double heightCm,
    required double weightKg,
  }) {
    _validateBiometrics(age: age, heightCm: heightCm, weightKg: weightKg);
    final base = (10 * weightKg) + (6.25 * heightCm) - (5 * age);
    return switch (sex) {
      BiologicalSex.male => base + 5,
      BiologicalSex.female => base - 161,
    };
  }

  static double calculateTdee({
    required double bmr,
    required ActivityLevel activityLevel,
  }) {
    if (!bmr.isFinite || bmr <= 0) {
      throw ArgumentError.value(bmr, 'bmr', 'Must be a positive finite number');
    }
    return bmr * activityLevel.multiplier;
  }

  static NutritionTargets calculate({
    required int age,
    required BiologicalSex sex,
    required double heightCm,
    required double weightKg,
    required ActivityLevel activityLevel,
    required FitnessGoal goal,
  }) {
    final bmr = calculateBmr(
      age: age,
      sex: sex,
      heightCm: heightCm,
      weightKg: weightKg,
    );
    final tdee = calculateTdee(bmr: bmr, activityLevel: activityLevel);
    final rawTarget = tdee + goal.calorieOffset;
    final roundedTarget =
        (rawTarget / kRoundingIncrement).round() * kRoundingIncrement;
    final floor = switch (sex) {
      BiologicalSex.male => kMinCaloriesMale,
      BiologicalSex.female => kMinCaloriesFemale,
    };
    final targetCalories = math.max(floor, roundedTarget);

    final proteinG = (weightKg * kProteinGramsPerKg).round();
    final proteinKcal = proteinG * kCaloriesPerGramProtein;
    final fatG =
        ((targetCalories * kFatCalorieFraction) / kCaloriesPerGramFat).round();
    final fatKcal = fatG * kCaloriesPerGramFat;
    final carbsG = math.max(
      0,
      ((targetCalories - proteinKcal - fatKcal) / kCaloriesPerGramCarbs).round(),
    );

    return NutritionTargets(
      bmr: bmr,
      tdee: tdee,
      targetCalories: targetCalories,
      proteinG: proteinG,
      fatG: fatG,
      carbsG: carbsG,
    );
  }

  static void _validateBiometrics({
    required int age,
    required double heightCm,
    required double weightKg,
  }) {
    if (age <= 0) {
      throw ArgumentError.value(age, 'age', 'Must be positive');
    }
    if (!heightCm.isFinite || heightCm <= 0) {
      throw ArgumentError.value(
        heightCm,
        'heightCm',
        'Must be a positive finite number',
      );
    }
    if (!weightKg.isFinite || weightKg <= 0) {
      throw ArgumentError.value(
        weightKg,
        'weightKg',
        'Must be a positive finite number',
      );
    }
  }
}
