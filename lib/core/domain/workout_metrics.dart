import 'models/enums.dart';
import 'models/exercise_item.dart';

/// Selectable trend metrics displayed on the Exercise Progress chart.
enum ExerciseMetricType {
  weight('Weight'),
  e1rm('e1RM'),
  volume('Volume');

  const ExerciseMetricType(this.label);

  final String label;
}

/// Pure-Dart record representing a single completed set with session and
/// exercise metadata for analytics aggregation.
final class CompletedSetRecord {
  const CompletedSetRecord({
    required this.sessionId,
    required this.sessionDate,
    required this.dayLabel,
    required this.environment,
    required this.exercise,
    required this.setNumber,
    required this.weightKg,
    required this.reps,
  });

  final int sessionId;
  final DateTime sessionDate;
  final String dayLabel;
  final TrainingEnvironment environment;
  final ExerciseItem exercise;
  final int setNumber;
  final double weightKg;
  final int reps;
}

/// Per-session set entry used in the Exercise Progress session log.
typedef ExerciseSetLog = ({
  int setNumber,
  double weightKg,
  int reps,
  double e1rmKg,
});

/// Aggregated metrics for a single completed session of one exercise.
final class ExerciseSessionPoint {
  const ExerciseSessionPoint({
    required this.sessionId,
    required this.date,
    required this.dayLabel,
    required this.environment,
    required this.bestWeightKg,
    required this.bestE1rmKg,
    required this.totalVolumeKg,
    required this.maxReps,
    required this.completedSetsCount,
    required this.sets,
  });

  final int sessionId;
  final DateTime date;
  final String dayLabel;
  final TrainingEnvironment environment;
  final double bestWeightKg;
  final double bestE1rmKg;
  final double totalVolumeKg;
  final int maxReps;
  final int completedSetsCount;
  final List<ExerciseSetLog> sets;
}

/// Full progress summary and chronological session series for one exercise.
final class ExerciseProgressSummary {
  const ExerciseProgressSummary({
    required this.exercise,
    required this.points,
    required this.maxWeightKg,
    required this.bestE1rmKg,
    required this.maxReps,
    required this.totalSessions,
  });

  final ExerciseItem exercise;

  /// Chronological session points (oldest → newest).
  final List<ExerciseSessionPoint> points;
  final double maxWeightKg;
  final double bestE1rmKg;
  final int maxReps;
  final int totalSessions;
}

/// Entry on the PR leaderboard representing an exercise's all-time records.
final class PrBoardEntry {
  const PrBoardEntry({
    required this.exercise,
    required this.maxWeightKg,
    required this.bestE1rmKg,
    required this.maxReps,
    required this.achievedAt,
    required this.isRecentPr,
  });

  final ExerciseItem exercise;
  final double maxWeightKg;
  final double bestE1rmKg;
  final int maxReps;
  final DateTime achievedAt;
  final bool isRecentPr;
}

/// Completed set count bucketed by primary muscle or movement pattern.
final class WeeklySetCount {
  const WeeklySetCount({
    required this.label,
    required this.sets,
  });

  final String label;
  final int sets;
}

/// Weekly training volume bucket keyed by Monday 00:00 local time.
final class WeeklyVolumePoint {
  const WeeklyVolumePoint({
    required this.weekStart,
    required this.totalVolumeKg,
    required this.completedSets,
    required this.workoutCount,
  });

  final DateTime weekStart;
  final double totalVolumeKg;
  final int completedSets;
  final int workoutCount;
}

/// Weekly training breakdown and multi-week volume trend.
final class WeeklyTrainingSummary {
  const WeeklyTrainingSummary({
    required this.currentWeekStart,
    required this.currentWeekWorkouts,
    required this.currentWeekSets,
    required this.currentWeekVolumeKg,
    required this.setsByPrimaryMuscle,
    required this.setsByMovementPattern,
    required this.weeklyVolumeTrend,
  });

  final DateTime currentWeekStart;
  final int currentWeekWorkouts;
  final int currentWeekSets;
  final double currentWeekVolumeKg;
  final List<WeeklySetCount> setsByPrimaryMuscle;
  final List<WeeklySetCount> setsByMovementPattern;

  /// Contiguous weekly buckets (oldest → newest).
  final List<WeeklyVolumePoint> weeklyVolumeTrend;
}

/// Pure-Dart strength analytics and PR calculations.
abstract final class WorkoutMetrics {
  static const double _prEpsilon = 1e-4;

  /// Estimates 1-rep maximum using the Epley formula.
  ///
  /// Returns `0.0` when [weightKg] or [reps] is non-positive, [weightKg]
  /// verbatim for a single rep, and `weightKg * (1 + reps / 30)` otherwise.
  static double calculateE1rm(double weightKg, int reps) {
    if (weightKg <= 0 || reps <= 0) return 0.0;
    if (reps == 1) return weightKg;
    return weightKg * (1.0 + (reps / 30.0));
  }

  /// Normalizes [date] to Monday 00:00 local time of its ISO week.
  static DateTime startOfWeek(DateTime date) {
    final local = DateTime(date.year, date.month, date.day);
    return DateTime(local.year, local.month, local.day - (local.weekday - 1));
  }

  /// Aggregates chronological session points and all-time PR stats for
  /// [exercise]. Records belonging to other exercises are ignored.
  static ExerciseProgressSummary aggregateExerciseProgress({
    required ExerciseItem exercise,
    required List<CompletedSetRecord> sets,
  }) {
    final bySession = <int, List<CompletedSetRecord>>{};
    for (final record in sets) {
      if (record.exercise.id != exercise.id) continue;
      bySession
          .putIfAbsent(record.sessionId, () => <CompletedSetRecord>[])
          .add(record);
    }

    if (bySession.isEmpty) {
      return ExerciseProgressSummary(
        exercise: exercise,
        points: const <ExerciseSessionPoint>[],
        maxWeightKg: 0.0,
        bestE1rmKg: 0.0,
        maxReps: 0,
        totalSessions: 0,
      );
    }

    var allTimeMaxWeight = 0.0;
    var allTimeBestE1rm = 0.0;
    var allTimeMaxReps = 0;

    final points = <ExerciseSessionPoint>[];

    for (final entry in bySession.entries) {
      final sessionSets = entry.value.toList()
        ..sort((CompletedSetRecord a, CompletedSetRecord b) {
          return a.setNumber.compareTo(b.setNumber);
        });

      final first = sessionSets.first;
      var bestWeight = 0.0;
      var bestE1rm = 0.0;
      var totalVolume = 0.0;
      var maxReps = 0;
      final logEntries = <ExerciseSetLog>[];

      for (final s in sessionSets) {
        final e1rm = calculateE1rm(s.weightKg, s.reps);
        if (s.weightKg > bestWeight) bestWeight = s.weightKg;
        if (e1rm > bestE1rm) bestE1rm = e1rm;
        if (s.reps > maxReps) maxReps = s.reps;
        totalVolume += s.weightKg * s.reps;
        logEntries.add(
          (
            setNumber: s.setNumber,
            weightKg: s.weightKg,
            reps: s.reps,
            e1rmKg: e1rm,
          ),
        );
      }

      if (bestWeight > allTimeMaxWeight) allTimeMaxWeight = bestWeight;
      if (bestE1rm > allTimeBestE1rm) allTimeBestE1rm = bestE1rm;
      if (maxReps > allTimeMaxReps) allTimeMaxReps = maxReps;

      points.add(
        ExerciseSessionPoint(
          sessionId: entry.key,
          date: first.sessionDate,
          dayLabel: first.dayLabel,
          environment: first.environment,
          bestWeightKg: bestWeight,
          bestE1rmKg: bestE1rm,
          totalVolumeKg: totalVolume,
          maxReps: maxReps,
          completedSetsCount: sessionSets.length,
          sets: List<ExerciseSetLog>.unmodifiable(logEntries),
        ),
      );
    }

    points.sort((ExerciseSessionPoint a, ExerciseSessionPoint b) {
      final dateCmp = a.date.compareTo(b.date);
      if (dateCmp != 0) return dateCmp;
      return a.sessionId.compareTo(b.sessionId);
    });

    return ExerciseProgressSummary(
      exercise: exercise,
      points: List<ExerciseSessionPoint>.unmodifiable(points),
      maxWeightKg: allTimeMaxWeight,
      bestE1rmKg: allTimeBestE1rm,
      maxReps: allTimeMaxReps,
      totalSessions: points.length,
    );
  }

  /// Aggregates all-time PRs across all exercises in [sets], flagging entries
  /// whose best PR metric was achieved within [recentDays] of [now].
  static List<PrBoardEntry> aggregatePrBoard({
    required List<CompletedSetRecord> sets,
    DateTime? now,
    int recentDays = 14,
  }) {
    if (sets.isEmpty) return const <PrBoardEntry>[];

    final referenceNow = now ?? DateTime.now();
    final cutoff = referenceNow.subtract(Duration(days: recentDays));

    final byExercise = <String, List<CompletedSetRecord>>{};
    for (final record in sets) {
      byExercise
          .putIfAbsent(record.exercise.id, () => <CompletedSetRecord>[])
          .add(record);
    }

    final entries = <PrBoardEntry>[];
    for (final records in byExercise.values) {
      final exercise = records.first.exercise;
      var maxWeight = 0.0;
      var bestE1rm = 0.0;
      var maxReps = 0;

      for (final r in records) {
        final e1rm = calculateE1rm(r.weightKg, r.reps);
        if (r.weightKg > maxWeight) maxWeight = r.weightKg;
        if (e1rm > bestE1rm) bestE1rm = e1rm;
        if (r.reps > maxReps) maxReps = r.reps;
      }

      DateTime? achievedAt;
      for (final r in records) {
        final isBest = exercise.isBodyweight
            ? maxReps > 0 && r.reps >= maxReps
            : (maxWeight > 0 && r.weightKg >= maxWeight - _prEpsilon) ||
                (bestE1rm > 0 &&
                    calculateE1rm(r.weightKg, r.reps) >=
                        bestE1rm - _prEpsilon);
        if (!isBest) continue;
        if (achievedAt == null || r.sessionDate.isAfter(achievedAt)) {
          achievedAt = r.sessionDate;
        }
      }

      final resolvedAchievedAt = achievedAt ?? records.first.sessionDate;
      entries.add(
        PrBoardEntry(
          exercise: exercise,
          maxWeightKg: maxWeight,
          bestE1rmKg: bestE1rm,
          maxReps: maxReps,
          achievedAt: resolvedAchievedAt,
          isRecentPr: !resolvedAchievedAt.isBefore(cutoff),
        ),
      );
    }

    entries.sort((PrBoardEntry a, PrBoardEntry b) {
      if (a.isRecentPr != b.isRecentPr) {
        return a.isRecentPr ? -1 : 1;
      }
      final dateCmp = b.achievedAt.compareTo(a.achievedAt);
      if (dateCmp != 0) return dateCmp;
      return a.exercise.name.compareTo(b.exercise.name);
    });

    return List<PrBoardEntry>.unmodifiable(entries);
  }

  /// Aggregates current-week set distribution (by primary muscle and movement
  /// pattern) and a contiguous multi-week volume trend ending at [now]'s week.
  static WeeklyTrainingSummary aggregateWeeklyTrainingSummary({
    required List<CompletedSetRecord> sets,
    DateTime? now,
    int weeksCount = 8,
  }) {
    final safeWeeksCount = weeksCount < 1 ? 1 : weeksCount;
    final referenceNow = now ?? DateTime.now();
    final currentWeekStart = startOfWeek(referenceNow);

    final weekStarts = List<DateTime>.generate(
      safeWeeksCount,
      (int i) => DateTime(
        currentWeekStart.year,
        currentWeekStart.month,
        currentWeekStart.day - (safeWeeksCount - 1 - i) * 7,
      ),
      growable: false,
    );

    final volumeByWeek = <DateTime, double>{
      for (final w in weekStarts) w: 0.0,
    };
    final setsByWeek = <DateTime, int>{
      for (final w in weekStarts) w: 0,
    };
    final workoutsByWeek = <DateTime, Set<int>>{
      for (final w in weekStarts) w: <int>{},
    };

    final muscleCounts = <String, int>{};
    final patternCounts = <String, int>{};
    var currentWeekSets = 0;
    var currentWeekVolume = 0.0;
    final currentWeekWorkoutIds = <int>{};

    for (final record in sets) {
      final bucket = startOfWeek(record.sessionDate);
      if (volumeByWeek.containsKey(bucket)) {
        volumeByWeek[bucket] =
            volumeByWeek[bucket]! + (record.weightKg * record.reps);
        setsByWeek[bucket] = setsByWeek[bucket]! + 1;
        workoutsByWeek[bucket]!.add(record.sessionId);
      }

      if (bucket == currentWeekStart) {
        currentWeekSets++;
        currentWeekVolume += record.weightKg * record.reps;
        currentWeekWorkoutIds.add(record.sessionId);

        final muscle = record.exercise.primaryMuscle;
        muscleCounts[muscle] = (muscleCounts[muscle] ?? 0) + 1;

        final pattern = record.exercise.movementPattern.label;
        patternCounts[pattern] = (patternCounts[pattern] ?? 0) + 1;
      }
    }

    List<WeeklySetCount> sortCounts(Map<String, int> raw) {
      final list = raw.entries
          .map(
            (MapEntry<String, int> e) => WeeklySetCount(
              label: e.key,
              sets: e.value,
            ),
          )
          .toList();
      list.sort((WeeklySetCount a, WeeklySetCount b) {
        final countCmp = b.sets.compareTo(a.sets);
        if (countCmp != 0) return countCmp;
        return a.label.compareTo(b.label);
      });
      return List<WeeklySetCount>.unmodifiable(list);
    }

    final trend = weekStarts
        .map(
          (DateTime w) => WeeklyVolumePoint(
            weekStart: w,
            totalVolumeKg: volumeByWeek[w]!,
            completedSets: setsByWeek[w]!,
            workoutCount: workoutsByWeek[w]!.length,
          ),
        )
        .toList(growable: false);

    return WeeklyTrainingSummary(
      currentWeekStart: currentWeekStart,
      currentWeekWorkouts: currentWeekWorkoutIds.length,
      currentWeekSets: currentWeekSets,
      currentWeekVolumeKg: currentWeekVolume,
      setsByPrimaryMuscle: sortCounts(muscleCounts),
      setsByMovementPattern: sortCounts(patternCounts),
      weeklyVolumeTrend: List<WeeklyVolumePoint>.unmodifiable(trend),
    );
  }
}
