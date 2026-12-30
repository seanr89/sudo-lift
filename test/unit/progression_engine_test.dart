import 'package:flutter_test/flutter_test.dart';
import 'package:sudo_lift/core/domain/models/enums.dart';
import 'package:sudo_lift/core/domain/models/exercise_item.dart';
import 'package:sudo_lift/core/domain/models/progression_hint.dart';
import 'package:sudo_lift/core/domain/unit_converter.dart';
import 'package:sudo_lift/features/workouts/progression_engine.dart';

void main() {
  const weightedExercise = ExerciseItem(
    id: 'barbell_bench_press',
    name: 'Barbell Bench Press',
    movementPattern: MovementPattern.horizontalPush,
    primaryMuscle: 'Chest',
    requiredEquipment: <EquipmentTag>[EquipmentTag.barbell, EquipmentTag.bench],
    priority: 100,
    isCompound: true,
    isBodyweight: false,
    defaultRepMin: 6,
    defaultRepMax: 8,
    defaultRestSeconds: 150,
    cues: 'Pinch shoulder blades together.',
  );

  const pullUpExercise = ExerciseItem(
    id: 'pull_up',
    name: 'Pull-Up',
    movementPattern: MovementPattern.verticalPull,
    primaryMuscle: 'Lats',
    requiredEquipment: <EquipmentTag>[EquipmentTag.pullupBar],
    priority: 48,
    isCompound: true,
    isBodyweight: true,
    defaultRepMin: 5,
    defaultRepMax: 10,
    defaultRestSeconds: 150,
    cues: 'Drive elbows down.',
  );

  const pushUpExercise = ExerciseItem(
    id: 'push_up',
    name: 'Push-Up',
    movementPattern: MovementPattern.horizontalPush,
    primaryMuscle: 'Chest',
    requiredEquipment: <EquipmentTag>[EquipmentTag.bodyweight],
    priority: 25,
    isCompound: true,
    isBodyweight: true,
    defaultRepMin: 10,
    defaultRepMax: 15,
    defaultRestSeconds: 90,
    cues: 'Keep core braced.',
  );

  const deadBugExercise = ExerciseItem(
    id: 'dead_bug',
    name: 'Dead Bug',
    movementPattern: MovementPattern.core,
    primaryMuscle: 'Core',
    requiredEquipment: <EquipmentTag>[EquipmentTag.bodyweight],
    priority: 25,
    isCompound: false,
    isBodyweight: true,
    defaultRepMin: 8,
    defaultRepMax: 12,
    defaultRestSeconds: 60,
    cues: 'Press lower back down.',
  );

  group('ProgressionEngine initial entry', () {
    test('returns initialEntry pre-filled with 0 kg and repMin', () {
      final hint = ProgressionEngine.calculate(
        exercise: weightedExercise,
        targetSets: 3,
        repMin: 6,
        repMax: 8,
        lastCompletedSets: const <LoggedSetSnapshot>[],
        unitSystem: UnitSystem.metric,
      );

      expect(hint.action, ProgressionAction.initialEntry);
      expect(hint.suggestedWeightKg, 0.0);
      expect(hint.suggestedReps, 6);
      expect(hint.prefilledSets.length, 3);
      for (var i = 0; i < 3; i++) {
        expect(hint.prefilledSets[i].setNumber, i + 1);
        expect(hint.prefilledSets[i].weightKg, 0.0);
        expect(hint.prefilledSets[i].reps, 6);
        expect(hint.prefilledSets[i].isCompleted, isFalse);
      }
    });

    test('returns initialEntry with null suggestedWeightKg for bodyweight', () {
      final hint = ProgressionEngine.calculate(
        exercise: pushUpExercise,
        targetSets: 3,
        repMin: 10,
        repMax: 15,
        lastCompletedSets: const <LoggedSetSnapshot>[],
        unitSystem: UnitSystem.metric,
      );

      expect(hint.action, ProgressionAction.initialEntry);
      expect(hint.suggestedWeightKg, isNull);
      expect(hint.suggestedReps, 10);
      expect(hint.prefilledSets.length, 3);
    });
  });

  group('ProgressionEngine weighted progression', () {
    test('suggests +2.5 kg in metric when all target sets hit repMax', () {
      final hint = ProgressionEngine.calculate(
        exercise: weightedExercise,
        targetSets: 3,
        repMin: 6,
        repMax: 8,
        lastCompletedSets: const <LoggedSetSnapshot>[
          LoggedSetSnapshot(setNumber: 3, weightKg: 60, reps: 8, isCompleted: true),
          LoggedSetSnapshot(setNumber: 1, weightKg: 60, reps: 8, isCompleted: true),
          LoggedSetSnapshot(setNumber: 2, weightKg: 60, reps: 9, isCompleted: true),
        ],
        unitSystem: UnitSystem.metric,
      );

      expect(hint.action, ProgressionAction.increaseWeight);
      expect(hint.suggestedWeightKg, 62.5);
      expect(hint.suggestedReps, 6);
      expect(hint.message, contains('+2.5 kg'));
      expect(hint.message, contains('62.5 kg'));
      expect(hint.prefilledSets.every((s) => s.weightKg == 62.5), isTrue);
      expect(hint.prefilledSets.every((s) => s.reps == 6), isTrue);
      expect(hint.prefilledSets.every((s) => !s.isCompleted), isTrue);
    });

    test('suggests +5 lbs in imperial when all target sets hit repMax', () {
      final startKg = UnitConverter.lbsToKg(135);
      final hint = ProgressionEngine.calculate(
        exercise: weightedExercise,
        targetSets: 3,
        repMin: 6,
        repMax: 8,
        lastCompletedSets: <LoggedSetSnapshot>[
          LoggedSetSnapshot(setNumber: 1, weightKg: startKg, reps: 8, isCompleted: true),
          LoggedSetSnapshot(setNumber: 2, weightKg: startKg, reps: 8, isCompleted: true),
          LoggedSetSnapshot(setNumber: 3, weightKg: startKg, reps: 8, isCompleted: true),
        ],
        unitSystem: UnitSystem.imperial,
      );

      expect(hint.action, ProgressionAction.increaseWeight);
      expect(
        hint.suggestedWeightKg,
        closeTo(UnitConverter.lbsToKg(140), 1e-9),
      );
      expect(hint.suggestedReps, 6);
      expect(hint.message, contains('+5 lbs'));
      expect(hint.message, contains('140 lbs'));
    });

    test('progresses when first targetSets are completed even with extra incomplete bonus set', () {
      final hint = ProgressionEngine.calculate(
        exercise: weightedExercise,
        targetSets: 3,
        repMin: 6,
        repMax: 8,
        lastCompletedSets: const <LoggedSetSnapshot>[
          LoggedSetSnapshot(setNumber: 1, weightKg: 80, reps: 8, isCompleted: true),
          LoggedSetSnapshot(setNumber: 2, weightKg: 80, reps: 8, isCompleted: true),
          LoggedSetSnapshot(setNumber: 3, weightKg: 80, reps: 8, isCompleted: true),
          LoggedSetSnapshot(setNumber: 4, weightKg: 80, reps: 4, isCompleted: false),
        ],
        unitSystem: UnitSystem.metric,
      );

      expect(hint.action, ProgressionAction.increaseWeight);
      expect(hint.suggestedWeightKg, 82.5);
    });
  });

  group('ProgressionEngine bodyweight progression', () {
    test('suggests +1 rep for low-rep non-core bodyweight exercise', () {
      final hint = ProgressionEngine.calculate(
        exercise: pullUpExercise,
        targetSets: 3,
        repMin: 5,
        repMax: 10,
        lastCompletedSets: const <LoggedSetSnapshot>[
          LoggedSetSnapshot(setNumber: 1, weightKg: 0, reps: 10, isCompleted: true),
          LoggedSetSnapshot(setNumber: 2, weightKg: 0, reps: 10, isCompleted: true),
          LoggedSetSnapshot(setNumber: 3, weightKg: 0, reps: 10, isCompleted: true),
        ],
        unitSystem: UnitSystem.metric,
      );

      expect(hint.action, ProgressionAction.increaseReps);
      expect(hint.suggestedWeightKg, isNull);
      expect(hint.suggestedReps, 11);
      expect(hint.message, contains('+1'));
      expect(hint.prefilledSets.every((s) => s.reps == 11), isTrue);
    });

    test('suggests +2 reps for high-rep (>= 12) bodyweight exercise', () {
      final hint = ProgressionEngine.calculate(
        exercise: pushUpExercise,
        targetSets: 3,
        repMin: 10,
        repMax: 15,
        lastCompletedSets: const <LoggedSetSnapshot>[
          LoggedSetSnapshot(setNumber: 1, weightKg: 0, reps: 15, isCompleted: true),
          LoggedSetSnapshot(setNumber: 2, weightKg: 0, reps: 15, isCompleted: true),
          LoggedSetSnapshot(setNumber: 3, weightKg: 0, reps: 15, isCompleted: true),
        ],
        unitSystem: UnitSystem.metric,
      );

      expect(hint.action, ProgressionAction.increaseReps);
      expect(hint.suggestedReps, 17);
      expect(hint.message, contains('+2'));
    });

    test('suggests +2 reps for core bodyweight exercise even below 12 repMax', () {
      final hint = ProgressionEngine.calculate(
        exercise: deadBugExercise,
        targetSets: 3,
        repMin: 6,
        repMax: 10,
        lastCompletedSets: const <LoggedSetSnapshot>[
          LoggedSetSnapshot(setNumber: 1, weightKg: 0, reps: 10, isCompleted: true),
          LoggedSetSnapshot(setNumber: 2, weightKg: 0, reps: 10, isCompleted: true),
          LoggedSetSnapshot(setNumber: 3, weightKg: 0, reps: 10, isCompleted: true),
        ],
        unitSystem: UnitSystem.metric,
      );

      expect(hint.action, ProgressionAction.increaseReps);
      expect(hint.suggestedReps, 12);
      expect(hint.message, contains('+2'));
    });
  });

  group('ProgressionEngine maintainAndBeat', () {
    test('does not progress when one set is below repMax', () {
      final hint = ProgressionEngine.calculate(
        exercise: weightedExercise,
        targetSets: 3,
        repMin: 6,
        repMax: 8,
        lastCompletedSets: const <LoggedSetSnapshot>[
          LoggedSetSnapshot(setNumber: 1, weightKg: 60, reps: 8, isCompleted: true),
          LoggedSetSnapshot(setNumber: 2, weightKg: 60, reps: 8, isCompleted: true),
          LoggedSetSnapshot(setNumber: 3, weightKg: 60, reps: 7, isCompleted: true),
        ],
        unitSystem: UnitSystem.metric,
      );

      expect(hint.action, ProgressionAction.maintainAndBeat);
      expect(hint.prefilledSets.map((s) => s.reps), <int>[8, 8, 7]);
      expect(hint.prefilledSets.every((s) => s.weightKg == 60), isTrue);
      expect(hint.message, contains('60 kg'));
    });

    test('does not progress when a set is incomplete', () {
      final hint = ProgressionEngine.calculate(
        exercise: weightedExercise,
        targetSets: 3,
        repMin: 6,
        repMax: 8,
        lastCompletedSets: const <LoggedSetSnapshot>[
          LoggedSetSnapshot(setNumber: 1, weightKg: 60, reps: 8, isCompleted: true),
          LoggedSetSnapshot(setNumber: 2, weightKg: 60, reps: 8, isCompleted: true),
          LoggedSetSnapshot(setNumber: 3, weightKg: 60, reps: 8, isCompleted: false),
        ],
        unitSystem: UnitSystem.metric,
      );

      expect(hint.action, ProgressionAction.maintainAndBeat);
    });

    test('pads extra sets from last set when targetSets increased', () {
      final hint = ProgressionEngine.calculate(
        exercise: weightedExercise,
        targetSets: 4,
        repMin: 6,
        repMax: 8,
        lastCompletedSets: const <LoggedSetSnapshot>[
          LoggedSetSnapshot(setNumber: 1, weightKg: 60, reps: 8, isCompleted: true),
          LoggedSetSnapshot(setNumber: 2, weightKg: 57.5, reps: 8, isCompleted: true),
        ],
        unitSystem: UnitSystem.metric,
      );

      expect(hint.action, ProgressionAction.maintainAndBeat);
      expect(hint.prefilledSets.length, 4);
      expect(hint.prefilledSets[0].weightKg, 60);
      expect(hint.prefilledSets[1].weightKg, 57.5);
      expect(hint.prefilledSets[2].weightKg, 57.5);
      expect(hint.prefilledSets[3].weightKg, 57.5);
    });

    test('throws ArgumentError when targetSets < 1', () {
      expect(
        () => ProgressionEngine.calculate(
          exercise: weightedExercise,
          targetSets: 0,
          repMin: 6,
          repMax: 8,
          lastCompletedSets: const <LoggedSetSnapshot>[],
          unitSystem: UnitSystem.metric,
        ),
        throwsArgumentError,
      );
    });
  });
}
