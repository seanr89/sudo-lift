import 'package:drift/drift.dart';

import '../../domain/models/exercise_item.dart';
import '../../domain/models/generated_plan.dart';
import '../app_database.dart';
import '../tables.dart';
import 'exercise_dao.dart';

part 'plan_dao.g.dart';

final class PlanExerciseWithDetail {
  const PlanExerciseWithDetail({
    required this.planExercise,
    required this.exercise,
  });

  final PlanExercise planExercise;
  final ExerciseItem exercise;
}

final class HydratedPlanDay {
  const HydratedPlanDay({
    required this.day,
    required this.exercises,
  });

  final PlanDay day;
  final List<PlanExerciseWithDetail> exercises;
}

final class HydratedWorkoutPlan {
  const HydratedWorkoutPlan({
    required this.plan,
    required this.days,
  });

  final WorkoutPlan plan;
  final List<HydratedPlanDay> days;

  HydratedPlanDay? get nextDay {
    if (days.isEmpty) return null;
    final safeIndex = plan.nextDayIndex % days.length;
    return days[safeIndex];
  }
}

@DriftAccessor(
  tables: <Type>[WorkoutPlans, PlanDays, PlanExercises, Exercises],
)
class PlanDao extends DatabaseAccessor<AppDatabase> with _$PlanDaoMixin {
  PlanDao(super.db);

  /// Persists a [GeneratedPlan] inside a single transaction.
  ///
  /// When [setActive] is `true`, any previously active plan is archived
  /// (`is_active = false`).
  Future<int> saveGeneratedPlan(
    GeneratedPlan plan, {
    bool setActive = true,
    DateTime? createdAt,
  }) {
    final timestamp = createdAt ?? DateTime.now();
    return transaction(() async {
      if (setActive) {
        await (update(workoutPlans)
              ..where(($WorkoutPlansTable t) => t.isActive.equals(true)))
            .write(const WorkoutPlansCompanion(isActive: Value<bool>(false)));
      }

      final planId = await into(workoutPlans).insert(
        WorkoutPlansCompanion.insert(
          name: plan.name,
          splitType: plan.splitType,
          environment: plan.environment,
          daysPerWeek: plan.daysPerWeek,
          nextDayIndex: const Value<int>(0),
          isActive: Value<bool>(setActive),
          createdAt: timestamp,
        ),
      );

      for (final day in plan.days) {
        final planDayId = await into(planDays).insert(
          PlanDaysCompanion.insert(
            planId: planId,
            dayIndex: day.dayIndex,
            label: day.label,
          ),
        );

        for (final ex in day.exercises) {
          await into(planExercises).insert(
            PlanExercisesCompanion.insert(
              planDayId: planDayId,
              sortOrder: ex.sortOrder,
              movementPattern: ex.movementPattern,
              exerciseId: ex.exerciseId,
              targetSets: Value<int>(ex.targetSets),
              repMin: ex.repMin,
              repMax: ex.repMax,
              restSeconds: ex.restSeconds,
            ),
          );
        }
      }

      return planId;
    });
  }

  Stream<HydratedWorkoutPlan?> watchActivePlan() {
    return customSelect(
      'SELECT 1',
      readsFrom: <ResultSetImplementation<Table, dynamic>>{
        workoutPlans,
        planDays,
        planExercises,
        exercises,
      },
    ).watch().asyncMap((_) => getActivePlan());
  }

  Future<HydratedWorkoutPlan?> getActivePlan() async {
    final plan = await (select(workoutPlans)
          ..where(($WorkoutPlansTable t) => t.isActive.equals(true))
          ..orderBy(<OrderingTerm Function($WorkoutPlansTable)>[
            ($WorkoutPlansTable t) => OrderingTerm.desc(t.createdAt),
            ($WorkoutPlansTable t) => OrderingTerm.desc(t.id),
          ])
          ..limit(1))
        .getSingleOrNull();
    if (plan == null) return null;
    return _hydratePlan(plan);
  }

  Future<HydratedWorkoutPlan?> getPlanById(int planId) async {
    final plan = await (select(workoutPlans)
          ..where(($WorkoutPlansTable t) => t.id.equals(planId)))
        .getSingleOrNull();
    if (plan == null) return null;
    return _hydratePlan(plan);
  }

  Future<List<WorkoutPlan>> getAllPlans() {
    return (select(workoutPlans)
          ..orderBy(<OrderingTerm Function($WorkoutPlansTable)>[
            ($WorkoutPlansTable t) => OrderingTerm.desc(t.createdAt),
            ($WorkoutPlansTable t) => OrderingTerm.desc(t.id),
          ]))
        .get();
  }

  Future<int> swapPlanExercise({
    required int planExerciseId,
    required String newExerciseId,
  }) {
    return (update(planExercises)
          ..where(($PlanExercisesTable t) => t.id.equals(planExerciseId)))
        .write(PlanExercisesCompanion(exerciseId: Value<String>(newExerciseId)));
  }

  /// Advances `workout_plans.next_day_index` modulo the plan's day count.
  /// Returns the updated `next_day_index`.
  Future<int> advanceNextDayIndex(int planId) {
    return transaction(() async {
      final plan = await (select(workoutPlans)
            ..where(($WorkoutPlansTable t) => t.id.equals(planId)))
          .getSingleOrNull();
      if (plan == null) {
        throw StateError('WorkoutPlan $planId not found.');
      }

      final days = await (select(planDays)
            ..where(($PlanDaysTable t) => t.planId.equals(planId)))
          .get();
      if (days.isEmpty) return 0;

      final nextIndex = (plan.nextDayIndex + 1) % days.length;
      await (update(workoutPlans)
            ..where(($WorkoutPlansTable t) => t.id.equals(planId)))
          .write(WorkoutPlansCompanion(nextDayIndex: Value<int>(nextIndex)));
      return nextIndex;
    });
  }

  /// Switches the active plan to [planId], archiving all other plans.
  Future<void> setActivePlan(int planId) {
    return transaction(() async {
      final existing = await (select(workoutPlans)
            ..where(($WorkoutPlansTable t) => t.id.equals(planId)))
          .getSingleOrNull();
      if (existing == null) {
        throw StateError('WorkoutPlan $planId not found.');
      }

      await (update(workoutPlans)
            ..where(($WorkoutPlansTable t) => t.isActive.equals(true)))
          .write(const WorkoutPlansCompanion(isActive: Value<bool>(false)));

      await (update(workoutPlans)
            ..where(($WorkoutPlansTable t) => t.id.equals(planId)))
          .write(const WorkoutPlansCompanion(isActive: Value<bool>(true)));
    });
  }

  Future<int> archivePlan(int planId) {
    return (update(workoutPlans)
          ..where(($WorkoutPlansTable t) => t.id.equals(planId)))
        .write(const WorkoutPlansCompanion(isActive: Value<bool>(false)));
  }

  Future<HydratedWorkoutPlan> _hydratePlan(WorkoutPlan plan) async {
    final days = await (select(planDays)
          ..where(($PlanDaysTable t) => t.planId.equals(plan.id))
          ..orderBy(<OrderingTerm Function($PlanDaysTable)>[
            ($PlanDaysTable t) => OrderingTerm.asc(t.dayIndex),
            ($PlanDaysTable t) => OrderingTerm.asc(t.id),
          ]))
        .get();

    if (days.isEmpty) {
      return HydratedWorkoutPlan(plan: plan, days: const <HydratedPlanDay>[]);
    }

    final dayIds = days.map((PlanDay d) => d.id).toList(growable: false);
    final joinedRows = await (select(planExercises).join(<Join<HasResultSet, dynamic>>[
      innerJoin(
        exercises,
        exercises.id.equalsExp(planExercises.exerciseId),
      ),
    ])
          ..where(planExercises.planDayId.isIn(dayIds))
          ..orderBy(<OrderingTerm>[
            OrderingTerm.asc(planExercises.sortOrder),
            OrderingTerm.asc(planExercises.id),
          ]))
        .get();

    final byDayId = <int, List<PlanExerciseWithDetail>>{};
    for (final row in joinedRows) {
      final pe = row.readTable(planExercises);
      final ex = row.readTable(exercises);
      byDayId
          .putIfAbsent(pe.planDayId, () => <PlanExerciseWithDetail>[])
          .add(
            PlanExerciseWithDetail(
              planExercise: pe,
              exercise: ExerciseDao.rowToItem(ex),
            ),
          );
    }

    final hydratedDays = days
        .map(
          (PlanDay day) => HydratedPlanDay(
            day: day,
            exercises: List<PlanExerciseWithDetail>.unmodifiable(
              byDayId[day.id] ?? const <PlanExerciseWithDetail>[],
            ),
          ),
        )
        .toList(growable: false);

    return HydratedWorkoutPlan(
      plan: plan,
      days: List<HydratedPlanDay>.unmodifiable(hydratedDays),
    );
  }
}
