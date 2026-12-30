import 'dart:math' as math;

import '../../core/domain/models/enums.dart';
import '../../core/domain/models/exercise_item.dart';
import '../../core/domain/models/progression_hint.dart';
import '../../core/domain/unit_converter.dart';

/// Pure-Dart double-progression and set pre-fill engine.
final class ProgressionEngine {
  const ProgressionEngine._();

  static const double kMetricWeightIncrementKg = 2.5;
  static const double kImperialWeightIncrementLbs = 5.0;

  static ProgressionHint calculate({
    required ExerciseItem exercise,
    required int targetSets,
    required int repMin,
    required int repMax,
    required List<LoggedSetSnapshot> lastCompletedSets,
    required UnitSystem unitSystem,
  }) {
    if (targetSets < 1) {
      throw ArgumentError.value(targetSets, 'targetSets', 'Must be >= 1');
    }

    if (lastCompletedSets.isEmpty) {
      final prefilled = List<LoggedSetSnapshot>.unmodifiable(
        List<LoggedSetSnapshot>.generate(
          targetSets,
          (int index) => LoggedSetSnapshot(
            setNumber: index + 1,
            weightKg: 0.0,
            reps: repMin,
            isCompleted: false,
          ),
        ),
      );
      final message = exercise.isBodyweight
          ? 'First session — aim for $targetSets×$repMin–$repMax reps'
          : 'First session — pick a starting weight for $targetSets×$repMin–$repMax';
      return ProgressionHint(
        action: ProgressionAction.initialEntry,
        message: message,
        suggestedWeightKg: exercise.isBodyweight ? null : 0.0,
        suggestedReps: repMin,
        prefilledSets: prefilled,
      );
    }

    final sortedSets = List<LoggedSetSnapshot>.from(lastCompletedSets)
      ..sort((a, b) => a.setNumber.compareTo(b.setNumber));

    final hasEnoughSets = sortedSets.length >= targetSets;
    final targetWindow =
        hasEnoughSets ? sortedSets.take(targetSets).toList() : sortedSets;
    final shouldProgress = hasEnoughSets &&
        targetWindow.every((set) => set.isCompleted && set.reps >= repMax);

    if (shouldProgress) {
      if (exercise.isBodyweight) {
        final maxReps = targetWindow.map((set) => set.reps).reduce(math.max);
        final repBump = exercise.movementPattern == MovementPattern.core ||
                repMax >= 12 ||
                maxReps >= 12
            ? 2
            : 1;
        final nextReps = maxReps + repBump;
        final prefilled = List<LoggedSetSnapshot>.unmodifiable(
          List<LoggedSetSnapshot>.generate(
            targetSets,
            (int index) => LoggedSetSnapshot(
              setNumber: index + 1,
              weightKg: 0.0,
              reps: nextReps,
              isCompleted: false,
            ),
          ),
        );
        return ProgressionHint(
          action: ProgressionAction.increaseReps,
          message:
              'Hit target reps last time — try +$repBump reps per set ($nextReps reps)',
          suggestedWeightKg: null,
          suggestedReps: nextReps,
          prefilledSets: prefilled,
        );
      }

      final baseWeightKg =
          targetWindow.map((set) => set.weightKg).reduce(math.max);
      final incrementKg = switch (unitSystem) {
        UnitSystem.metric => kMetricWeightIncrementKg,
        UnitSystem.imperial =>
          UnitConverter.lbsToKg(kImperialWeightIncrementLbs),
      };
      final nextWeightKg = baseWeightKg + incrementKg;
      final incrementLabel = switch (unitSystem) {
        UnitSystem.metric => '+2.5 kg',
        UnitSystem.imperial => '+5 lbs',
      };
      final nextWeightLabel = UnitConverter.formatWeight(
        nextWeightKg,
        unitSystem,
      );
      final prefilled = List<LoggedSetSnapshot>.unmodifiable(
        List<LoggedSetSnapshot>.generate(
          targetSets,
          (int index) => LoggedSetSnapshot(
            setNumber: index + 1,
            weightKg: nextWeightKg,
            reps: repMin,
            isCompleted: false,
          ),
        ),
      );
      return ProgressionHint(
        action: ProgressionAction.increaseWeight,
        message:
            'Hit top reps last time — try $incrementLabel ($nextWeightLabel × $repMin)',
        suggestedWeightKg: nextWeightKg,
        suggestedReps: repMin,
        prefilledSets: prefilled,
      );
    }

    final prefilled = List<LoggedSetSnapshot>.unmodifiable(
      List<LoggedSetSnapshot>.generate(
        targetSets,
        (int index) {
          final source =
              index < sortedSets.length ? sortedSets[index] : sortedSets.last;
          return LoggedSetSnapshot(
            setNumber: index + 1,
            weightKg: exercise.isBodyweight ? 0.0 : source.weightKg,
            reps: source.reps,
            isCompleted: false,
          );
        },
      ),
    );

    final referenceSet = sortedSets.first;
    final referenceMessage = exercise.isBodyweight
        ? 'Last session: ${sortedSets.length}×${referenceSet.reps} reps — aim to beat reps'
        : 'Last session: ${sortedSets.length}×${referenceSet.reps} @ '
            '${UnitConverter.formatWeight(referenceSet.weightKg, unitSystem)} '
            '— aim to beat reps';

    return ProgressionHint(
      action: ProgressionAction.maintainAndBeat,
      message: referenceMessage,
      suggestedWeightKg: exercise.isBodyweight ? null : referenceSet.weightKg,
      suggestedReps: referenceSet.reps,
      prefilledSets: prefilled,
    );
  }
}
