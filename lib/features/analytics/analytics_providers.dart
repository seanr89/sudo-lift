import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/daos/workout_dao.dart';
import '../../core/domain/models/enums.dart';
import '../../core/domain/workout_metrics.dart';
import '../../core/providers/core_providers.dart';

/// Filter criteria for the paginated Workout History screen.
final class WorkoutHistoryFilter {
  const WorkoutHistoryFilter({
    this.environment,
    this.dayLabel,
    this.startDate,
    this.endDate,
  });

  final TrainingEnvironment? environment;
  final String? dayLabel;
  final DateTime? startDate;
  final DateTime? endDate;

  bool get hasActiveFilters =>
      environment != null ||
      (dayLabel != null && dayLabel!.isNotEmpty) ||
      startDate != null ||
      endDate != null;

  WorkoutHistoryFilter copyWith({
    TrainingEnvironment? environment,
    bool clearEnvironment = false,
    String? dayLabel,
    bool clearDayLabel = false,
    DateTime? startDate,
    DateTime? endDate,
    bool clearDateRange = false,
  }) {
    return WorkoutHistoryFilter(
      environment:
          clearEnvironment ? null : (environment ?? this.environment),
      dayLabel: clearDayLabel ? null : (dayLabel ?? this.dayLabel),
      startDate: clearDateRange ? null : (startDate ?? this.startDate),
      endDate: clearDateRange ? null : (endDate ?? this.endDate),
    );
  }
}

/// UI state backing the paginated, filterable workout history list.
final class WorkoutHistoryState {
  const WorkoutHistoryState({
    this.items = const <WorkoutSessionSummary>[],
    this.totalCount = 0,
    this.hasMore = false,
    this.isLoading = true,
    this.isLoadingMore = false,
    this.error,
    this.filter = const WorkoutHistoryFilter(),
    this.availableDayLabels = const <String>[],
  });

  final List<WorkoutSessionSummary> items;
  final int totalCount;
  final bool hasMore;
  final bool isLoading;
  final bool isLoadingMore;
  final Object? error;
  final WorkoutHistoryFilter filter;
  final List<String> availableDayLabels;

  WorkoutHistoryState copyWith({
    List<WorkoutSessionSummary>? items,
    int? totalCount,
    bool? hasMore,
    bool? isLoading,
    bool? isLoadingMore,
    Object? error,
    bool clearError = false,
    WorkoutHistoryFilter? filter,
    List<String>? availableDayLabels,
  }) {
    return WorkoutHistoryState(
      items: items ?? this.items,
      totalCount: totalCount ?? this.totalCount,
      hasMore: hasMore ?? this.hasMore,
      isLoading: isLoading ?? this.isLoading,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      error: clearError ? null : (error ?? this.error),
      filter: filter ?? this.filter,
      availableDayLabels: availableDayLabels ?? this.availableDayLabels,
    );
  }
}

/// Riverpod notifier managing filtered pagination for Workout History.
class WorkoutHistoryController extends Notifier<WorkoutHistoryState> {
  static const int pageSize = 20;
  int _requestToken = 0;

  @override
  WorkoutHistoryState build() {
    Future<void>.microtask(_loadInitial);
    return const WorkoutHistoryState();
  }

  Future<void> _loadInitial() async {
    await _reload(filter: state.filter, refreshLabels: true);
  }

  Future<void> refresh() async {
    await _reload(filter: state.filter, refreshLabels: true);
  }

  Future<void> setEnvironment(TrainingEnvironment? environment) async {
    final nextFilter = environment == null
        ? state.filter.copyWith(clearEnvironment: true)
        : state.filter.copyWith(environment: environment);
    await _reload(filter: nextFilter);
  }

  Future<void> setDayLabel(String? dayLabel) async {
    final nextFilter = (dayLabel == null || dayLabel.isEmpty)
        ? state.filter.copyWith(clearDayLabel: true)
        : state.filter.copyWith(dayLabel: dayLabel);
    await _reload(filter: nextFilter);
  }

  Future<void> setDateRange({DateTime? startDate, DateTime? endDate}) async {
    final nextFilter = (startDate == null && endDate == null)
        ? state.filter.copyWith(clearDateRange: true)
        : state.filter.copyWith(
            startDate: startDate,
            endDate: endDate,
          );
    await _reload(filter: nextFilter);
  }

  Future<void> clearFilters() async {
    await _reload(filter: const WorkoutHistoryFilter());
  }

  Future<void> loadMore() async {
    if (state.isLoading || state.isLoadingMore || !state.hasMore) return;
    final token = _requestToken;
    state = state.copyWith(isLoadingMore: true, clearError: true);

    try {
      final dao = ref.read(workoutDaoProvider);
      final page = await dao.getCompletedSessionsPage(
        environment: state.filter.environment,
        dayLabel: state.filter.dayLabel,
        startDate: state.filter.startDate,
        endDate: state.filter.endDate,
        limit: pageSize,
        offset: state.items.length,
      );
      if (token != _requestToken || !ref.mounted) return;
      state = state.copyWith(
        items: List<WorkoutSessionSummary>.unmodifiable(
          <WorkoutSessionSummary>[...state.items, ...page.items],
        ),
        totalCount: page.totalCount,
        hasMore: page.hasMore,
        isLoadingMore: false,
      );
    } catch (error) {
      if (token != _requestToken || !ref.mounted) return;
      state = state.copyWith(isLoadingMore: false, error: error);
    }
  }

  Future<void> _reload({
    required WorkoutHistoryFilter filter,
    bool refreshLabels = false,
  }) async {
    final token = ++_requestToken;
    state = state.copyWith(
      filter: filter,
      isLoading: true,
      isLoadingMore: false,
      clearError: true,
    );

    try {
      final dao = ref.read(workoutDaoProvider);
      final page = await dao.getCompletedSessionsPage(
        environment: filter.environment,
        dayLabel: filter.dayLabel,
        startDate: filter.startDate,
        endDate: filter.endDate,
        limit: pageSize,
        offset: 0,
      );
      final labels = refreshLabels
          ? await dao.getDistinctCompletedDayLabels()
          : state.availableDayLabels;
      if (token != _requestToken || !ref.mounted) return;
      state = state.copyWith(
        items: page.items,
        totalCount: page.totalCount,
        hasMore: page.hasMore,
        availableDayLabels: labels,
        isLoading: false,
        isLoadingMore: false,
      );
    } catch (error) {
      if (token != _requestToken || !ref.mounted) return;
      state = state.copyWith(
        isLoading: false,
        isLoadingMore: false,
        error: error,
      );
    }
  }
}

final workoutHistoryControllerProvider =
    NotifierProvider<WorkoutHistoryController, WorkoutHistoryState>(
  WorkoutHistoryController.new,
);

/// Streams chronological progress and all-time PR stats for one exercise.
final exerciseProgressProvider =
    StreamProvider.family<ExerciseProgressSummary?, String>(
  (Ref ref, String exerciseId) async* {
    final exercise = await ref.watch(exerciseDaoProvider).getExerciseById(
          exerciseId,
        );
    if (exercise == null) {
      yield null;
      return;
    }

    final workoutDao = ref.watch(workoutDaoProvider);
    await for (final records
        in workoutDao.watchCompletedSetsForExercise(exerciseId)) {
      yield WorkoutMetrics.aggregateExerciseProgress(
        exercise: exercise,
        sets: records,
      );
    }
  },
);

/// Streams the all-time PR leaderboard across all exercises.
final prBoardProvider = StreamProvider<List<PrBoardEntry>>((Ref ref) {
  return ref
      .watch(workoutDaoProvider)
      .watchAllCompletedSetsWithContext()
      .map(
        (List<CompletedSetRecord> records) =>
            WorkoutMetrics.aggregatePrBoard(sets: records),
      );
});

/// Streams current-week muscle/pattern set counts and 8-week volume trend.
final weeklyTrainingSummaryProvider =
    StreamProvider<WeeklyTrainingSummary>((Ref ref) {
  return ref
      .watch(workoutDaoProvider)
      .watchAllCompletedSetsWithContext()
      .map(
        (List<CompletedSetRecord> records) =>
            WorkoutMetrics.aggregateWeeklyTrainingSummary(sets: records),
      );
});
