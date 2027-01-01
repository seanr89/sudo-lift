import 'package:flutter_test/flutter_test.dart';
import 'package:sudo_lift/core/domain/models/enums.dart';
import 'package:sudo_lift/core/domain/models/exercise_item.dart';
import 'package:sudo_lift/core/domain/workout_metrics.dart';

const ExerciseItem _bench = ExerciseItem(
  id: 'barbell_bench_press',
  name: 'Barbell Bench Press',
  movementPattern: MovementPattern.horizontalPush,
  primaryMuscle: 'Chest',
  requiredEquipment: <EquipmentTag>[EquipmentTag.barbell, EquipmentTag.bench],
  priority: 10,
  isCompound: true,
  isBodyweight: false,
  defaultRepMin: 6,
  defaultRepMax: 8,
  defaultRestSeconds: 150,
  cues: 'Keep shoulder blades retracted.',
);

const ExerciseItem _squat = ExerciseItem(
  id: 'barbell_back_squat',
  name: 'Barbell Back Squat',
  movementPattern: MovementPattern.kneeDominant,
  primaryMuscle: 'Quads',
  requiredEquipment: <EquipmentTag>[EquipmentTag.barbell],
  priority: 10,
  isCompound: true,
  isBodyweight: false,
  defaultRepMin: 6,
  defaultRepMax: 8,
  defaultRestSeconds: 180,
  cues: 'Brace core before descent.',
);

const ExerciseItem _pushUp = ExerciseItem(
  id: 'push_up',
  name: 'Push-Up',
  movementPattern: MovementPattern.horizontalPush,
  primaryMuscle: 'Chest',
  requiredEquipment: <EquipmentTag>[EquipmentTag.bodyweight],
  priority: 8,
  isCompound: true,
  isBodyweight: true,
  defaultRepMin: 10,
  defaultRepMax: 15,
  defaultRestSeconds: 90,
  cues: 'Keep body in a straight line.',
);

void main() {
  group('WorkoutMetrics.calculateE1rm', () {
    test('returns 0 for zero or negative weight or reps', () {
      expect(WorkoutMetrics.calculateE1rm(0, 8), 0.0);
      expect(WorkoutMetrics.calculateE1rm(-20, 5), 0.0);
      expect(WorkoutMetrics.calculateE1rm(100, 0), 0.0);
      expect(WorkoutMetrics.calculateE1rm(100, -3), 0.0);
    });

    test('returns weight verbatim for 1 rep', () {
      expect(WorkoutMetrics.calculateE1rm(120.0, 1), 120.0);
    });

    test('computes Epley formula for multi-rep sets', () {
      expect(
        WorkoutMetrics.calculateE1rm(100.0, 10),
        closeTo(100.0 * (1.0 + 10 / 30.0), 1e-6),
      );
      expect(
        WorkoutMetrics.calculateE1rm(80.0, 6),
        closeTo(96.0, 1e-6),
      );
    });
  });

  group('WorkoutMetrics.aggregateExerciseProgress', () {
    test('returns empty summary when no matching sets exist', () {
      final summary = WorkoutMetrics.aggregateExerciseProgress(
        exercise: _bench,
        sets: <CompletedSetRecord>[
          CompletedSetRecord(
            sessionId: 1,
            sessionDate: DateTime(2026, 12, 10),
            dayLabel: 'Lower A',
            environment: TrainingEnvironment.gym,
            exercise: _squat,
            setNumber: 1,
            weightKg: 100,
            reps: 5,
          ),
        ],
      );

      expect(summary.points, isEmpty);
      expect(summary.totalSessions, 0);
      expect(summary.maxWeightKg, 0.0);
      expect(summary.bestE1rmKg, 0.0);
      expect(summary.maxReps, 0);
    });

    test('orders points chronologically and computes per-session & all-time stats', () {
      // Deliberately out of chronological and set-number order.
      final records = <CompletedSetRecord>[
        CompletedSetRecord(
          sessionId: 2,
          sessionDate: DateTime(2026, 12, 20, 10),
          dayLabel: 'Upper B',
          environment: TrainingEnvironment.gym,
          exercise: _bench,
          setNumber: 2,
          weightKg: 85,
          reps: 6,
        ),
        CompletedSetRecord(
          sessionId: 1,
          sessionDate: DateTime(2026, 12, 13, 10),
          dayLabel: 'Upper A',
          environment: TrainingEnvironment.gym,
          exercise: _bench,
          setNumber: 1,
          weightKg: 80,
          reps: 8,
        ),
        CompletedSetRecord(
          sessionId: 2,
          sessionDate: DateTime(2026, 12, 20, 10),
          dayLabel: 'Upper B',
          environment: TrainingEnvironment.gym,
          exercise: _bench,
          setNumber: 1,
          weightKg: 80,
          reps: 10,
        ),
      ];

      final summary = WorkoutMetrics.aggregateExerciseProgress(
        exercise: _bench,
        sets: records,
      );

      expect(summary.totalSessions, 2);
      expect(summary.points.map((p) => p.sessionId).toList(), <int>[1, 2]);
      expect(summary.points[0].bestWeightKg, 80);
      expect(summary.points[0].totalVolumeKg, 640);
      expect(summary.points[0].bestE1rmKg, closeTo(80 * (1 + 8 / 30), 1e-6));

      expect(summary.points[1].sets.map((s) => s.setNumber).toList(), <int>[1, 2]);
      expect(summary.points[1].bestWeightKg, 85);
      expect(summary.points[1].totalVolumeKg, (80 * 10) + (85 * 6));
      expect(
        summary.points[1].bestE1rmKg,
        closeTo(80 * (1 + 10 / 30), 1e-6), // 106.67 > 85*(1+6/30)=102
      );

      expect(summary.maxWeightKg, 85);
      expect(summary.maxReps, 10);
      expect(summary.bestE1rmKg, closeTo(80 * (1 + 10 / 30), 1e-6));
    });
  });

  group('WorkoutMetrics.aggregatePrBoard', () {
    test('flags recent PRs, handles bodyweight exercises, and sorts recent first', () {
      final now = DateTime(2026, 12, 30, 12);
      final records = <CompletedSetRecord>[
        // Older squat PR (30 days ago) — not recent.
        CompletedSetRecord(
          sessionId: 1,
          sessionDate: now.subtract(const Duration(days: 30)),
          dayLabel: 'Lower A',
          environment: TrainingEnvironment.gym,
          exercise: _squat,
          setNumber: 1,
          weightKg: 140,
          reps: 5,
        ),
        // Bench PR hit 3 days ago — recent.
        CompletedSetRecord(
          sessionId: 2,
          sessionDate: now.subtract(const Duration(days: 3)),
          dayLabel: 'Upper A',
          environment: TrainingEnvironment.gym,
          exercise: _bench,
          setNumber: 1,
          weightKg: 90,
          reps: 5,
        ),
        // Earlier bench set (not PR) — shouldn't affect achievedAt.
        CompletedSetRecord(
          sessionId: 3,
          sessionDate: now.subtract(const Duration(days: 20)),
          dayLabel: 'Upper A',
          environment: TrainingEnvironment.gym,
          exercise: _bench,
          setNumber: 1,
          weightKg: 80,
          reps: 5,
        ),
        // Bodyweight push-up PR hit 5 days ago — recent, ranked by reps.
        CompletedSetRecord(
          sessionId: 4,
          sessionDate: now.subtract(const Duration(days: 5)),
          dayLabel: 'Home Full Body',
          environment: TrainingEnvironment.home,
          exercise: _pushUp,
          setNumber: 1,
          weightKg: 0,
          reps: 25,
        ),
        CompletedSetRecord(
          sessionId: 5,
          sessionDate: now.subtract(const Duration(days: 1)),
          dayLabel: 'Home Full Body',
          environment: TrainingEnvironment.home,
          exercise: _pushUp,
          setNumber: 1,
          weightKg: 0,
          reps: 15,
        ),
      ];

      final board = WorkoutMetrics.aggregatePrBoard(
        sets: records,
        now: now,
        recentDays: 14,
      );

      expect(board, hasLength(3));
      // Recent PRs first, sorted by achievedAt desc: bench (3d), pushUp (5d), squat (30d).
      expect(board[0].exercise.id, _bench.id);
      expect(board[0].isRecentPr, isTrue);
      expect(board[0].maxWeightKg, 90);

      expect(board[1].exercise.id, _pushUp.id);
      expect(board[1].isRecentPr, isTrue);
      expect(board[1].maxReps, 25);
      expect(board[1].achievedAt, now.subtract(const Duration(days: 5)));

      expect(board[2].exercise.id, _squat.id);
      expect(board[2].isRecentPr, isFalse);
      expect(board[2].maxWeightKg, 140);
    });
  });

  group('WorkoutMetrics.aggregateWeeklyTrainingSummary', () {
    test('groups current-week sets by muscle and pattern and builds contiguous weekly trend', () {
      // Wednesday 2026-12-30 -> week starts Monday 2026-12-28.
      final now = DateTime(2026, 12, 30, 18);
      final records = <CompletedSetRecord>[
        // Current week: 2 bench sets (Chest / Horizontal Push) + 1 push-up set (Chest / Horizontal Push)
        CompletedSetRecord(
          sessionId: 10,
          sessionDate: DateTime(2026, 12, 28, 9), // Monday
          dayLabel: 'Upper A',
          environment: TrainingEnvironment.gym,
          exercise: _bench,
          setNumber: 1,
          weightKg: 80,
          reps: 8,
        ),
        CompletedSetRecord(
          sessionId: 10,
          sessionDate: DateTime(2026, 12, 28, 9),
          dayLabel: 'Upper A',
          environment: TrainingEnvironment.gym,
          exercise: _bench,
          setNumber: 2,
          weightKg: 80,
          reps: 8,
        ),
        CompletedSetRecord(
          sessionId: 11,
          sessionDate: DateTime(2026, 12, 30, 9), // Wednesday
          dayLabel: 'Home A',
          environment: TrainingEnvironment.home,
          exercise: _pushUp,
          setNumber: 1,
          weightKg: 0,
          reps: 15,
        ),
        // Current week: 1 squat set (Quads / Knee Dominant)
        CompletedSetRecord(
          sessionId: 11,
          sessionDate: DateTime(2026, 12, 30, 9),
          dayLabel: 'Home A',
          environment: TrainingEnvironment.home,
          exercise: _squat,
          setNumber: 1,
          weightKg: 100,
          reps: 5,
        ),
        // Previous week (Sunday 2026-12-27 -> week starts Monday 2026-12-21)
        CompletedSetRecord(
          sessionId: 9,
          sessionDate: DateTime(2026, 12, 27, 20),
          dayLabel: 'Lower A',
          environment: TrainingEnvironment.gym,
          exercise: _squat,
          setNumber: 1,
          weightKg: 100,
          reps: 6,
        ),
        // 10 weeks ago (outside 8-week trend window)
        CompletedSetRecord(
          sessionId: 1,
          sessionDate: DateTime(2026, 10, 15, 10),
          dayLabel: 'Old',
          environment: TrainingEnvironment.gym,
          exercise: _squat,
          setNumber: 1,
          weightKg: 90,
          reps: 5,
        ),
      ];

      final summary = WorkoutMetrics.aggregateWeeklyTrainingSummary(
        sets: records,
        now: now,
        weeksCount: 8,
      );

      expect(summary.currentWeekStart, DateTime(2026, 12, 28));
      expect(summary.currentWeekWorkouts, 2);
      expect(summary.currentWeekSets, 4);
      expect(summary.currentWeekVolumeKg, (80 * 8 * 2) + (100 * 5));

      expect(summary.setsByPrimaryMuscle, hasLength(2));
      expect(summary.setsByPrimaryMuscle[0].label, 'Chest');
      expect(summary.setsByPrimaryMuscle[0].sets, 3);
      expect(summary.setsByPrimaryMuscle[1].label, 'Quads');
      expect(summary.setsByPrimaryMuscle[1].sets, 1);

      expect(summary.setsByMovementPattern, hasLength(2));
      expect(summary.setsByMovementPattern[0].label, 'Horizontal Push');
      expect(summary.setsByMovementPattern[0].sets, 3);
      expect(summary.setsByMovementPattern[1].label, 'Knee Dominant');
      expect(summary.setsByMovementPattern[1].sets, 1);

      expect(summary.weeklyVolumeTrend, hasLength(8));
      expect(summary.weeklyVolumeTrend.last.weekStart, DateTime(2026, 12, 28));
      expect(summary.weeklyVolumeTrend.last.totalVolumeKg, 1780);
      expect(summary.weeklyVolumeTrend[6].weekStart, DateTime(2026, 12, 21));
      expect(summary.weeklyVolumeTrend[6].totalVolumeKg, 600);
      expect(summary.weeklyVolumeTrend[6].workoutCount, 1);
      expect(summary.weeklyVolumeTrend.first.totalVolumeKg, 0);
    });
  });
}
