import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/database/app_database.dart';
import '../../core/database/daos/plan_dao.dart';
import '../../core/database/daos/workout_dao.dart';
import '../../core/providers/core_providers.dart';

enum ActivityFilter {
  all('All'),
  workouts('Workouts'),
  weight('Weight'),
  nutrition('Nutrition');

  const ActivityFilter(this.label);

  final String label;
}

/// Unified activity timeline item rendered on the base homepage.
sealed class ActivityFeedItem {
  const ActivityFeedItem({required this.timestamp});

  final DateTime timestamp;
}

final class WorkoutActivityItem extends ActivityFeedItem {
  const WorkoutActivityItem({
    required this.summary,
    required super.timestamp,
  });

  final WorkoutSessionSummary summary;
}

final class WeightActivityItem extends ActivityFeedItem {
  const WeightActivityItem({
    required this.weightLog,
    required super.timestamp,
  });

  final WeightLog weightLog;
}

final class NutritionDayActivityItem extends ActivityFeedItem {
  const NutritionDayActivityItem({
    required this.dateIso,
    required this.date,
    required this.totalCalories,
    required this.totalProteinG,
    required this.entryCount,
    required this.sampleLabels,
    required super.timestamp,
  });

  final String dateIso;
  final DateTime date;
  final int totalCalories;
  final int totalProteinG;
  final int entryCount;
  final List<String> sampleLabels;
}

/// Builds a reverse-chronological unified activity feed from raw rows.
List<ActivityFeedItem> buildActivityFeed({
  required List<WorkoutSessionSummary> sessions,
  required List<WeightLog> weightLogs,
  required List<CalorieEntry> calorieEntries,
  ActivityFilter filter = ActivityFilter.all,
  String searchQuery = '',
}) {
  final items = <ActivityFeedItem>[];

  if (filter == ActivityFilter.all || filter == ActivityFilter.workouts) {
    for (final summary in sessions) {
      items.add(
        WorkoutActivityItem(
          summary: summary,
          timestamp: summary.session.completedAt ?? summary.session.startedAt,
        ),
      );
    }
  }

  if (filter == ActivityFilter.all || filter == ActivityFilter.weight) {
    for (final log in weightLogs) {
      items.add(
        WeightActivityItem(
          weightLog: log,
          timestamp: log.recordedAt,
        ),
      );
    }
  }

  if (filter == ActivityFilter.all || filter == ActivityFilter.nutrition) {
    final grouped = <String, List<CalorieEntry>>{};
    for (final entry in calorieEntries) {
      grouped.putIfAbsent(entry.dateIso, () => <CalorieEntry>[]).add(entry);
    }
    for (final MapEntry<String, List<CalorieEntry>> mapEntry
        in grouped.entries) {
      final list = mapEntry.value;
      var calories = 0;
      var protein = 0;
      var latest = list.first.createdAt;
      final labels = <String>[];
      for (final e in list) {
        calories += e.calories;
        protein += e.proteinG;
        if (e.createdAt.isAfter(latest)) latest = e.createdAt;
        if (labels.length < 3 && e.label.trim().isNotEmpty) {
          labels.add(e.label.trim());
        }
      }
      final parsedDate = DateTime.tryParse(mapEntry.key) ?? latest;
      items.add(
        NutritionDayActivityItem(
          dateIso: mapEntry.key,
          date: parsedDate,
          totalCalories: calories,
          totalProteinG: protein,
          entryCount: list.length,
          sampleLabels: List<String>.unmodifiable(labels),
          timestamp: latest,
        ),
      );
    }
  }

  items.sort((ActivityFeedItem a, ActivityFeedItem b) {
    return b.timestamp.compareTo(a.timestamp);
  });

  final trimmed = searchQuery.trim().toLowerCase();
  if (trimmed.isEmpty) {
    return List<ActivityFeedItem>.unmodifiable(items);
  }

  final dateFmt = DateFormat.yMMMd();
  return List<ActivityFeedItem>.unmodifiable(
    items.where((ActivityFeedItem item) {
      final dateStr = dateFmt.format(item.timestamp).toLowerCase();
      return switch (item) {
        WorkoutActivityItem(:final summary) =>
          summary.session.dayLabel.toLowerCase().contains(trimmed) ||
              summary.session.environmentUsed.label
                  .toLowerCase()
                  .contains(trimmed) ||
              summary.session.status.label.toLowerCase().contains(trimmed) ||
              dateStr.contains(trimmed),
        WeightActivityItem(:final weightLog) =>
          (weightLog.note?.toLowerCase().contains(trimmed) ?? false) ||
              'weight'.contains(trimmed) ||
              dateStr.contains(trimmed),
        NutritionDayActivityItem(:final dateIso, :final sampleLabels) =>
          dateIso.toLowerCase().contains(trimmed) ||
              'nutrition'.contains(trimmed) ||
              'calories'.contains(trimmed) ||
              'meals'.contains(trimmed) ||
              dateStr.contains(trimmed) ||
              sampleLabels.any((String l) => l.toLowerCase().contains(trimmed)),
      };
    }),
  );
}

final allWorkoutSessionsStreamProvider =
    StreamProvider<List<WorkoutSessionSummary>>(
  (Ref ref) => ref.watch(workoutDaoProvider).watchAllSessions(),
);

final allCalorieEntriesStreamProvider = StreamProvider<List<CalorieEntry>>(
  (Ref ref) => ref.watch(nutritionDaoProvider).watchAllEntries(),
);

final allWeightLogsStreamProvider = StreamProvider<List<WeightLog>>(
  (Ref ref) => ref.watch(profileDaoProvider).watchWeightLogs(),
);

final setupRunsStreamProvider = StreamProvider<List<SetupRunWithStatus>>(
  (Ref ref) => ref.watch(planDaoProvider).watchSetupRuns(),
);

class ActivityFilterNotifier extends Notifier<ActivityFilter> {
  @override
  ActivityFilter build() => ActivityFilter.all;

  void setFilter(ActivityFilter next) => state = next;
}

final activityFilterProvider =
    NotifierProvider<ActivityFilterNotifier, ActivityFilter>(
  ActivityFilterNotifier.new,
);

class ActivitySearchNotifier extends Notifier<String> {
  @override
  String build() => '';

  void setQuery(String query) => state = query;

  void clear() => state = '';
}

final activitySearchProvider =
    NotifierProvider<ActivitySearchNotifier, String>(
  ActivitySearchNotifier.new,
);

final unifiedActivityFeedProvider =
    Provider<AsyncValue<List<ActivityFeedItem>>>((Ref ref) {
  final sessionsAsync = ref.watch(allWorkoutSessionsStreamProvider);
  final weightsAsync = ref.watch(allWeightLogsStreamProvider);
  final caloriesAsync = ref.watch(allCalorieEntriesStreamProvider);
  final filter = ref.watch(activityFilterProvider);
  final query = ref.watch(activitySearchProvider);

  if (sessionsAsync.isLoading ||
      weightsAsync.isLoading ||
      caloriesAsync.isLoading) {
    return const AsyncValue<List<ActivityFeedItem>>.loading();
  }
  if (sessionsAsync.hasError) {
    return AsyncValue<List<ActivityFeedItem>>.error(
      sessionsAsync.error!,
      sessionsAsync.stackTrace!,
    );
  }
  if (weightsAsync.hasError) {
    return AsyncValue<List<ActivityFeedItem>>.error(
      weightsAsync.error!,
      weightsAsync.stackTrace!,
    );
  }
  if (caloriesAsync.hasError) {
    return AsyncValue<List<ActivityFeedItem>>.error(
      caloriesAsync.error!,
      caloriesAsync.stackTrace!,
    );
  }

  return AsyncValue<List<ActivityFeedItem>>.data(
    buildActivityFeed(
      sessions: sessionsAsync.value ?? const <WorkoutSessionSummary>[],
      weightLogs: weightsAsync.value ?? const <WeightLog>[],
      calorieEntries: caloriesAsync.value ?? const <CalorieEntry>[],
      filter: filter,
      searchQuery: query,
    ),
  );
});

/// Actions used by the base homepage (`HomeScreen`).
final homeActionsProvider = Provider<HomeActions>(HomeActions.new);

final class HomeActions {
  const HomeActions(this._ref);

  final Ref _ref;

  Future<void> activateSetupRunPlan(int planId) {
    return _ref.read(planDaoProvider).setActivePlan(planId);
  }

  Future<int> deleteSetupRun(int id) {
    return _ref.read(planDaoProvider).deleteSetupRun(id);
  }

  Future<void> clearArchivedSetupRuns() {
    return _ref
        .read(planDaoProvider)
        .clearArchivedSetupRuns(includeArchivedPlans: true);
  }

  Future<int> deleteWorkoutSession(int sessionId) {
    return _ref.read(workoutDaoProvider).deleteSession(sessionId);
  }

  Future<int> deleteWeightLog(int id) {
    return _ref.read(profileDaoProvider).deleteWeightLog(id);
  }

  Future<int> deleteNutritionDay(String dateIso) {
    return _ref.read(nutritionDaoProvider).deleteEntriesForDate(dateIso);
  }
}
