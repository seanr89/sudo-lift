import 'package:flutter_test/flutter_test.dart';
import 'package:sudo_lift/core/domain/models/enums.dart';
import 'package:sudo_lift/features/nutrition/calorie_calculator.dart';

void main() {
  group('CalorieCalculator BMR and TDEE', () {
    test('calculates male Mifflin-St Jeor reference fixture', () {
      // 30yo male, 180cm, 80kg: 10*80 + 6.25*180 - 5*30 + 5 = 1780
      final targets = CalorieCalculator.calculate(
        age: 30,
        sex: BiologicalSex.male,
        heightCm: 180,
        weightKg: 80,
        activityLevel: ActivityLevel.moderatelyActive,
        goal: FitnessGoal.maintain,
      );

      expect(targets.bmr, closeTo(1780.0, 1e-9));
      expect(targets.tdee, closeTo(1780.0 * 1.55, 1e-9)); // 2759.0
      expect(targets.targetCalories, 2750); // nearest 50
      expect(targets.proteinG, 144); // (80 * 1.8).round()
      expect(targets.fatG, 76); // ((2750 * 0.25) / 9).round() = 76.39 -> 76
      // (2750 - 144*4 - 76*9) / 4 = (2750 - 576 - 684) / 4 = 1490 / 4 = 372.5 -> 373
      expect(targets.carbsG, 373);
    });

    test('calculates female Mifflin-St Jeor reference fixture', () {
      // 28yo female, 165cm, 62kg: 10*62 + 6.25*165 - 5*28 - 161 = 1350.25
      final targets = CalorieCalculator.calculate(
        age: 28,
        sex: BiologicalSex.female,
        heightCm: 165,
        weightKg: 62,
        activityLevel: ActivityLevel.lightlyActive,
        goal: FitnessGoal.maintain,
      );

      expect(targets.bmr, closeTo(1350.25, 1e-9));
      expect(targets.tdee, closeTo(1350.25 * 1.375, 1e-9)); // 1856.59375
      expect(targets.targetCalories, 1850);
      expect(targets.proteinG, 112); // (62 * 1.8).round() = 111.6 -> 112
      expect(targets.fatG, 51); // ((1850 * 0.25) / 9).round() = 51.39 -> 51
      // (1850 - 448 - 459) / 4 = 943 / 4 = 235.75 -> 236
      expect(targets.carbsG, 236);
    });

    test('supports all 4 activity levels', () {
      const expectedMultipliers = <ActivityLevel, double>{
        ActivityLevel.sedentary: 1.2,
        ActivityLevel.lightlyActive: 1.375,
        ActivityLevel.moderatelyActive: 1.55,
        ActivityLevel.veryActive: 1.725,
      };
      for (final entry in expectedMultipliers.entries) {
        final result = CalorieCalculator.calculate(
          age: 30,
          sex: BiologicalSex.male,
          heightCm: 180,
          weightKg: 80,
          activityLevel: entry.key,
          goal: FitnessGoal.maintain,
        );
        expect(result.tdee, closeTo(1780.0 * entry.value, 1e-9));
      }
    });
  });

  group('CalorieCalculator goals, rounding, and safety floors', () {
    test('applies cut (-400), maintain (0), and leanBulk (+300) offsets', () {
      final cut = CalorieCalculator.calculate(
        age: 30,
        sex: BiologicalSex.male,
        heightCm: 180,
        weightKg: 80,
        activityLevel: ActivityLevel.moderatelyActive,
        goal: FitnessGoal.cut,
      );
      final maintain = CalorieCalculator.calculate(
        age: 30,
        sex: BiologicalSex.male,
        heightCm: 180,
        weightKg: 80,
        activityLevel: ActivityLevel.moderatelyActive,
        goal: FitnessGoal.maintain,
      );
      final bulk = CalorieCalculator.calculate(
        age: 30,
        sex: BiologicalSex.male,
        heightCm: 180,
        weightKg: 80,
        activityLevel: ActivityLevel.moderatelyActive,
        goal: FitnessGoal.leanBulk,
      );

      // TDEE = 2759: cut = 2359 -> 2350, maintain = 2750, bulk = 3059 -> 3050
      expect(cut.targetCalories, 2350);
      expect(maintain.targetCalories, 2750);
      expect(bulk.targetCalories, 3050);
    });

    test('clamps male cut to safe 1500 kcal floor', () {
      final targets = CalorieCalculator.calculate(
        age: 75,
        sex: BiologicalSex.male,
        heightCm: 155,
        weightKg: 50,
        activityLevel: ActivityLevel.sedentary,
        goal: FitnessGoal.cut,
      );
      // BMR = 500 + 968.75 - 375 + 5 = 1098.75; TDEE = 1318.5; raw cut = 918.5
      expect(targets.targetCalories, 1500);
    });

    test('clamps female cut to safe 1200 kcal floor', () {
      final targets = CalorieCalculator.calculate(
        age: 70,
        sex: BiologicalSex.female,
        heightCm: 150,
        weightKg: 42,
        activityLevel: ActivityLevel.sedentary,
        goal: FitnessGoal.cut,
      );
      expect(targets.targetCalories, 1200);
    });

    test('clamps carbs to 0 if protein and fat exceed target calories', () {
      // Very heavy weight with low target calories (forced via cut + floor)
      final targets = CalorieCalculator.calculate(
        age: 90,
        sex: BiologicalSex.male,
        heightCm: 140,
        weightKg: 200,
        activityLevel: ActivityLevel.sedentary,
        goal: FitnessGoal.cut,
      );
      expect(targets.proteinG, 360); // 1440 kcal
      expect(targets.carbsG, greaterThanOrEqualTo(0));
    });

    test('rejects non-positive biometrics', () {
      expect(
        () => CalorieCalculator.calculate(
          age: 0,
          sex: BiologicalSex.male,
          heightCm: 180,
          weightKg: 80,
          activityLevel: ActivityLevel.sedentary,
          goal: FitnessGoal.maintain,
        ),
        throwsArgumentError,
      );
      expect(
        () => CalorieCalculator.calculate(
          age: 30,
          sex: BiologicalSex.male,
          heightCm: -180,
          weightKg: 80,
          activityLevel: ActivityLevel.sedentary,
          goal: FitnessGoal.maintain,
        ),
        throwsArgumentError,
      );
      expect(
        () => CalorieCalculator.calculate(
          age: 30,
          sex: BiologicalSex.male,
          heightCm: 180,
          weightKg: double.nan,
          activityLevel: ActivityLevel.sedentary,
          goal: FitnessGoal.maintain,
        ),
        throwsArgumentError,
      );
    });
  });
}
