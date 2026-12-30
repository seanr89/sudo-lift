import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/app_database.dart';
import '../../core/database/daos/nutrition_dao.dart';
import '../../core/database/daos/plan_dao.dart';
import '../../core/database/daos/workout_dao.dart';
import '../../core/domain/models/enums.dart';
import '../../core/domain/models/exercise_item.dart';
import '../../core/domain/models/generated_plan.dart';
import '../../core/domain/models/nutrition_targets.dart';
import '../../core/providers/core_providers.dart';
import '../nutrition/calorie_calculator.dart';
import '../plan/plan_providers.dart';
import '../plan/routine_engine.dart';
import '../workouts/progression_engine.dart';

/// Formats a local calendar [DateTime] as `'YYYY-MM-DD'`.
String formatLocalDateIso(DateTime date) {
  final year = date.year.toString().padLeft(4, '0');
  final month = date.month.toString().padLeft(2, '0');
  final day = date.day.toString().padLeft(2, '0');
  return '$year-$month-$day';
}

/// One-session Gym/Home override for the Today screen.
///
/// `null` means use the active plan's saved environment.
class SessionEnvironmentOverrideNotifier
    extends Notifier<TrainingEnvironment?> {
  @override
  TrainingEnvironment? build() => null;

  void setOverride(TrainingEnvironment? environment) => state = environment;

  void clear() => state = null;
}

final sessionEnvironmentOverrideProvider =
    NotifierProvider<SessionEnvironmentOverrideNotifier, TrainingEnvironment?>(
  SessionEnvironmentOverrideNotifier.new,
);

/// Resolved preview slot for the next workout day.
final class ResolvedNextWorkoutExercise {
  const ResolvedNextWorkoutExercise({
    required this.sortOrder,
    required this.movementPattern,
    required this.originalExercise,
    required this.resolvedExercise,
    required this.wasSubstituted,
    required this.targetSets,
    required this.repMin,
    required this.repMax,
    required this.restSeconds,
  });

  final int sortOrder;
  final MovementPattern movementPattern;
  final ExerciseItem originalExercise;
  final ExerciseItem resolvedExercise;
  final bool wasSubstituted;
  final int targetSets;
  final int repMin;
  final int repMax;
  final int restSeconds;
}

/// Next sequential workout day resolved with any active one-session override.
final class ResolvedNextWorkout {
  const ResolvedNextWorkout({
    required this.plan,
    required this.planDay,
    required this.dayIndex,
    required this.totalDays,
    required this.baseEnvironment,
    required this.effectiveEnvironment,
    required this.isOverridden,
    required this.slots,
  });

  final WorkoutPlan plan;
  final PlanDay planDay;
  final int dayIndex;
  final int totalDays;
  final TrainingEnvironment baseEnvironment;
  final TrainingEnvironment effectiveEnvironment;
  final bool isOverridden;
  final List<ResolvedNextWorkoutExercise> slots;
}

/// Resolves the next sequential day from the active plan without mutating
/// saved `plan_exercises`.
final nextWorkoutDayProvider = Provider<AsyncValue<ResolvedNextWorkout?>>(
  (Ref ref) {
    final planAsync = ref.watch(activePlanProvider);
    final profileAsync = ref.watch(activeProfileProvider);
    final exercisesAsync = ref.watch(allExercisesProvider);
    final envOverride = ref.watch(sessionEnvironmentOverrideProvider);

    if (planAsync.isLoading ||
        profileAsync.isLoading ||
        exercisesAsync.isLoading) {
      return const AsyncValue<ResolvedNextWorkout?>.loading();
    }
    if (planAsync.hasError) {
      return AsyncValue<ResolvedNextWorkout?>.error(
        planAsync.error!,
        planAsync.stackTrace!,
      );
    }
    if (profileAsync.hasError) {
      return AsyncValue<ResolvedNextWorkout?>.error(
        profileAsync.error!,
        profileAsync.stackTrace!,
      );
    }
    if (exercisesAsync.hasError) {
      return AsyncValue<ResolvedNextWorkout?>.error(
        exercisesAsync.error!,
        exercisesAsync.stackTrace!,
      );
    }

    final hydratedPlan = planAsync.value;
    final profile = profileAsync.value;
    final catalog = exercisesAsync.value ?? const <ExerciseItem>[];

    if (hydratedPlan == null || hydratedPlan.days.isEmpty || profile == null) {
      return const AsyncValue<ResolvedNextWorkout?>.data(null);
    }

    final safeIndex = hydratedPlan.plan.nextDayIndex % hydratedPlan.days.length;
    final nextDay = hydratedPlan.days[safeIndex];
    final baseEnv = hydratedPlan.plan.environment;
    final effectiveEnv = envOverride ?? baseEnv;
    final isOverridden = envOverride != null && envOverride != baseEnv;

    final List<ResolvedNextWorkoutExercise> slots;
    if (isOverridden && catalog.isNotEmpty) {
      final generatedDay = GeneratedPlanDay(
        dayIndex: nextDay.day.dayIndex,
        label: nextDay.day.label,
        exercises: nextDay.exercises
            .map(
              (PlanExerciseWithDetail detail) => GeneratedPlanExercise(
                sortOrder: detail.planExercise.sortOrder,
                movementPattern: detail.planExercise.movementPattern,
                exerciseId: detail.exercise.id,
                exerciseName: detail.exercise.name,
                targetSets: detail.planExercise.targetSets,
                repMin: detail.planExercise.repMin,
                repMax: detail.planExercise.repMax,
                restSeconds: detail.planExercise.restSeconds,
              ),
            )
            .toList(growable: false),
      );
      final targetEquipment = equipmentSetForEnvironment(profile, effectiveEnv);
      final resolved = RoutineEngine.resolveDayForEquipment(
        planDay: generatedDay,
        availableEquipment: targetEquipment,
        catalog: catalog,
      );
      final resolvedByOrder = <int, ResolvedExerciseSlot>{
        for (final slot in resolved) slot.sortOrder: slot,
      };
      slots = nextDay.exercises.map((PlanExerciseWithDetail detail) {
        final pe = detail.planExercise;
        final match = resolvedByOrder[pe.sortOrder];
        return ResolvedNextWorkoutExercise(
          sortOrder: pe.sortOrder,
          movementPattern: pe.movementPattern,
          originalExercise: detail.exercise,
          resolvedExercise: match?.resolvedExercise ?? detail.exercise,
          wasSubstituted: match?.wasSubstituted ?? false,
          targetSets: pe.targetSets,
          repMin: pe.repMin,
          repMax: pe.repMax,
          restSeconds: pe.restSeconds,
        );
      }).toList(growable: false);
    } else {
      slots = nextDay.exercises
          .map(
            (PlanExerciseWithDetail detail) => ResolvedNextWorkoutExercise(
              sortOrder: detail.planExercise.sortOrder,
              movementPattern: detail.planExercise.movementPattern,
              originalExercise: detail.exercise,
              resolvedExercise: detail.exercise,
              wasSubstituted: false,
              targetSets: detail.planExercise.targetSets,
              repMin: detail.planExercise.repMin,
              repMax: detail.planExercise.repMax,
              restSeconds: detail.planExercise.restSeconds,
            ),
          )
          .toList(growable: false);
    }

    return AsyncValue<ResolvedNextWorkout?>.data(
      ResolvedNextWorkout(
        plan: hydratedPlan.plan,
        planDay: nextDay.day,
        dayIndex: safeIndex,
        totalDays: hydratedPlan.days.length,
        baseEnvironment: baseEnv,
        effectiveEnvironment: effectiveEnv,
        isOverridden: isOverridden,
        slots: List<ResolvedNextWorkoutExercise>.unmodifiable(slots),
      ),
    );
  },
);

/// Watches the currently active `in_progress` workout session, if any.
final inProgressSessionProvider = StreamProvider<HydratedWorkoutSession?>(
  (Ref ref) => ref.watch(workoutDaoProvider).watchActiveSession(),
);

/// Combined summary of today's nutrition targets and logged totals.
final class TodayNutritionSummary {
  const TodayNutritionSummary({
    required this.dateIso,
    required this.targets,
    required this.totals,
  });

  final String dateIso;
  final NutritionTargets targets;
  final DailyNutritionTotals totals;
}

final todayTotalsStreamProvider = StreamProvider<DailyNutritionTotals>(
  (Ref ref) {
    final todayIso = formatLocalDateIso(DateTime.now());
    return ref.watch(nutritionDaoProvider).watchDailyTotals(todayIso);
  },
);

/// Combines `activeProfileProvider`, `CalorieCalculator.calculate(...)`, and
/// today's `nutritionDao.watchDailyTotals(todayIso)`.
final todayNutritionSummaryProvider =
    Provider<AsyncValue<TodayNutritionSummary?>>((Ref ref) {
  final profileAsync = ref.watch(activeProfileProvider);
  final totalsAsync = ref.watch(todayTotalsStreamProvider);

  if (profileAsync.isLoading || totalsAsync.isLoading) {
    return const AsyncValue<TodayNutritionSummary?>.loading();
  }
  if (profileAsync.hasError) {
    return AsyncValue<TodayNutritionSummary?>.error(
      profileAsync.error!,
      profileAsync.stackTrace!,
    );
  }
  if (totalsAsync.hasError) {
    return AsyncValue<TodayNutritionSummary?>.error(
      totalsAsync.error!,
      totalsAsync.stackTrace!,
    );
  }

  final profile = profileAsync.value;
  if (profile == null) {
    return const AsyncValue<TodayNutritionSummary?>.data(null);
  }

  final targets = CalorieCalculator.calculate(
    age: profile.age,
    sex: profile.sex,
    heightCm: profile.heightCm,
    weightKg: profile.weightKg,
    activityLevel: profile.activityLevel,
    goal: profile.goal,
  );

  return AsyncValue<TodayNutritionSummary?>.data(
    TodayNutritionSummary(
      dateIso: formatLocalDateIso(DateTime.now()),
      targets: targets,
      totals: totalsAsync.value ?? DailyNutritionTotals.zero,
    ),
  );
});

/// Watches the 10 most recent completed workout sessions.
final recentCompletedSessionsProvider =
    StreamProvider<List<WorkoutSessionSummary>>(
  (Ref ref) => ref.watch(workoutDaoProvider).watchRecentCompletedSessions(
        limit: 10,
      ),
);

/// Actions invoked from the Today screen.
final todayActionsProvider = Provider<TodayActions>(TodayActions.new);

final class TodayActions {
  const TodayActions(this._ref);

  final Ref _ref;

  /// Starts a workout session from the resolved next workout day, pre-filling
  /// sets via [ProgressionEngine.calculate], clearing any one-session
  /// environment override, and returning the new `sessionId`.
  Future<int> startWorkout({ResolvedNextWorkout? resolvedOverride}) async {
    final profile = await _ref.read(profileDaoProvider).getProfile();
    if (profile == null) {
      throw StateError('No active user profile found.');
    }

    final resolved =
        resolvedOverride ?? _ref.read(nextWorkoutDayProvider).value;
    if (resolved == null) {
      throw StateError('No active workout plan available to start.');
    }

    final workoutDao = _ref.read(workoutDaoProvider);
    final inputs = <StartSessionExerciseInput>[];

    for (final slot in resolved.slots) {
      final lastSets = await workoutDao.getLastCompletedSets(
        slot.resolvedExercise.id,
      );
      final hint = ProgressionEngine.calculate(
        exercise: slot.resolvedExercise,
        targetSets: slot.targetSets,
        repMin: slot.repMin,
        repMax: slot.repMax,
        lastCompletedSets: lastSets,
        unitSystem: profile.unitSystem,
      );
      inputs.add(
        StartSessionExerciseInput(
          sortOrder: slot.sortOrder,
          movementPattern: slot.movementPattern,
          exerciseId: slot.resolvedExercise.id,
          targetSets: slot.targetSets,
          repMin: slot.repMin,
          repMax: slot.repMax,
          restSeconds: slot.restSeconds,
          prefilledSets: hint.prefilledSets,
        ),
      );
    }

    final sessionId = await workoutDao.startSession(
      planId: resolved.plan.id,
      planDayId: resolved.planDay.id,
      dayLabel: resolved.planDay.label,
      environmentUsed: resolved.effectiveEnvironment,
      exercises: inputs,
    );

    _ref.read(sessionEnvironmentOverrideProvider.notifier).clear();
    return sessionId;
  }
}

/// Convenience helper wrapping [TodayActions.startWorkout].
Future<int> startWorkout(
  WidgetRef ref, {
  ResolvedNextWorkout? resolvedOverride,
}) {
  return ref
      .read(todayActionsProvider)
      .startWorkout(resolvedOverride: resolvedOverride);
}

/// Per-exercise PR match metadata for a completed session.
final class SessionExerciseDetail {
  const SessionExerciseDetail({
    required this.exerciseWithSets,
    required this.allTimePr,
    required this.isPr,
    required this.prLabel,
  });

  final SessionExerciseWithSets exerciseWithSets;
  final ExercisePr? allTimePr;
  final bool isPr;
  final String? prLabel;
}

/// Hydrated workout session detail with per-exercise all-time PR indicators.
final class SessionDetailData {
  const SessionDetailData({
    required this.hydratedSession,
    required this.exerciseDetails,
    required this.completedSetsCount,
    required this.totalVolumeKg,
  });

  final HydratedWorkoutSession hydratedSession;
  final List<SessionExerciseDetail> exerciseDetails;
  final int completedSetsCount;
  final double totalVolumeKg;
}

/// Streams a hydrated workout session with per-exercise all-time PR indicators.
final sessionDetailProvider = StreamProvider.family<SessionDetailData?, int>(
  (Ref ref, int sessionId) {
    final workoutDao = ref.watch(workoutDaoProvider);
    return workoutDao.watchSessionDetail(sessionId).asyncMap(
      (HydratedWorkoutSession? hydrated) async {
        if (hydrated == null) return null;

        final exerciseIds = hydrated.exercises
            .map((SessionExerciseWithSets e) => e.exercise.id)
            .toSet();
        final prs = await workoutDao.getAllTimePrs(exerciseIds: exerciseIds);

        var completedCount = 0;
        var volumeKg = 0.0;
        final details = <SessionExerciseDetail>[];

        for (final entry in hydrated.exercises) {
          final completedSets = entry.sets
              .where((LoggedSet s) => s.isCompleted)
              .toList(growable: false);
          for (final s in completedSets) {
            completedCount++;
            volumeKg += s.weightKg * s.reps;
          }

          final pr = prs[entry.exercise.id];
          final prResult = _evaluatePr(
            exercise: entry.exercise,
            completedSets: completedSets,
            allTimePr: pr,
            sessionCompleted: hydrated.session.status == SessionStatus.completed,
          );

          details.add(
            SessionExerciseDetail(
              exerciseWithSets: entry,
              allTimePr: pr,
              isPr: prResult.isPr,
              prLabel: prResult.label,
            ),
          );
        }

        return SessionDetailData(
          hydratedSession: hydrated,
          exerciseDetails: List<SessionExerciseDetail>.unmodifiable(details),
          completedSetsCount: completedCount,
          totalVolumeKg: volumeKg,
        );
      },
    );
  },
);

const double _kPrEpsilon = 1e-4;

double _calculateE1rm(double weightKg, int reps) {
  if (weightKg <= 0 || reps <= 0) return 0.0;
  if (reps == 1) return weightKg;
  return weightKg * (1.0 + (reps / 30.0));
}

({bool isPr, String? label}) _evaluatePr({
  required ExerciseItem exercise,
  required List<LoggedSet> completedSets,
  required ExercisePr? allTimePr,
  required bool sessionCompleted,
}) {
  if (!sessionCompleted || allTimePr == null || completedSets.isEmpty) {
    return (isPr: false, label: null);
  }

  if (exercise.isBodyweight) {
    final hitRepsPr = allTimePr.maxReps > 0 &&
        completedSets.any((LoggedSet s) => s.reps >= allTimePr.maxReps);
    return (isPr: hitRepsPr, label: hitRepsPr ? 'PR · Reps' : null);
  }

  final hitWeightPr = allTimePr.maxWeightKg > 0 &&
      completedSets.any(
        (LoggedSet s) => s.weightKg >= allTimePr.maxWeightKg - _kPrEpsilon,
      );
  final hitE1rmPr = allTimePr.bestE1rmKg > 0 &&
      completedSets.any(
        (LoggedSet s) =>
            _calculateE1rm(s.weightKg, s.reps) >=
            allTimePr.bestE1rmKg - _kPrEpsilon,
      );

  if (hitWeightPr) {
    return (isPr: true, label: 'PR · Weight');
  }
  if (hitE1rmPr) {
    return (isPr: true, label: 'PR · e1RM');
  }
  return (isPr: false, label: null);
}
