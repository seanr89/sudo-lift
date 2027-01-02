import 'package:flutter_test/flutter_test.dart';
import 'package:sudo_lift/core/database/app_database.dart';
import 'package:sudo_lift/core/database/daos/workout_dao.dart';
import 'package:sudo_lift/core/domain/models/enums.dart';
import 'package:sudo_lift/features/home/home_providers.dart';

void main() {
  final sessions = <WorkoutSessionSummary>[
    WorkoutSessionSummary(
      session: WorkoutSession(
        id: 1,
        planId: 1,
        planDayId: 1,
        dayLabel: 'Upper A',
        environmentUsed: TrainingEnvironment.gym,
        status: SessionStatus.completed,
        startedAt: DateTime(2026, 12, 28, 9, 0),
        completedAt: DateTime(2026, 12, 28, 9, 55),
      ),
      totalSets: 3,
      completedSets: 3,
      totalVolumeKg: 1200,
    ),
    WorkoutSessionSummary(
      session: WorkoutSession(
        id: 2,
        planId: 1,
        planDayId: 2,
        dayLabel: 'Lower A',
        environmentUsed: TrainingEnvironment.home,
        status: SessionStatus.discarded,
        startedAt: DateTime(2026, 12, 30, 18, 0),
      ),
      totalSets: 2,
      completedSets: 0,
      totalVolumeKg: 0,
    ),
  ];

  final weights = <WeightLog>[
    WeightLog(
      id: 10,
      weightKg: 79.5,
      recordedAt: DateTime(2026, 12, 29, 7, 30),
      note: 'Morning weigh-in',
    ),
  ];

  final meals = <CalorieEntry>[
    CalorieEntry(
      id: 100,
      dateIso: '2026-12-27',
      label: 'Oats & whey',
      calories: 500,
      proteinG: 40,
      createdAt: DateTime(2026, 12, 27, 8, 0),
    ),
    CalorieEntry(
      id: 101,
      dateIso: '2026-12-27',
      label: 'Chicken bowl',
      calories: 700,
      proteinG: 55,
      createdAt: DateTime(2026, 12, 27, 13, 0),
    ),
  ];

  test('merges workouts, weight logs, and grouped nutrition days newest first',
      () {
    final feed = buildActivityFeed(
      sessions: sessions,
      weightLogs: weights,
      calorieEntries: meals,
    );

    expect(feed, hasLength(4));
    expect(feed[0], isA<WorkoutActivityItem>());
    expect((feed[0] as WorkoutActivityItem).summary.session.id, 2);
    expect(feed[1], isA<WeightActivityItem>());
    expect(feed[2], isA<WorkoutActivityItem>());
    expect((feed[2] as WorkoutActivityItem).summary.session.id, 1);

    final nutritionItem = feed[3] as NutritionDayActivityItem;
    expect(nutritionItem.dateIso, '2026-12-27');
    expect(nutritionItem.totalCalories, 1200);
    expect(nutritionItem.totalProteinG, 95);
    expect(nutritionItem.entryCount, 2);
    expect(nutritionItem.sampleLabels, <String>['Oats & whey', 'Chicken bowl']);
  });

  test('filters by activity category', () {
    expect(
      buildActivityFeed(
        sessions: sessions,
        weightLogs: weights,
        calorieEntries: meals,
        filter: ActivityFilter.workouts,
      ),
      hasLength(2),
    );
    expect(
      buildActivityFeed(
        sessions: sessions,
        weightLogs: weights,
        calorieEntries: meals,
        filter: ActivityFilter.weight,
      ),
      hasLength(1),
    );
    expect(
      buildActivityFeed(
        sessions: sessions,
        weightLogs: weights,
        calorieEntries: meals,
        filter: ActivityFilter.nutrition,
      ),
      hasLength(1),
    );
  });

  test('search matches workout status/label, weight note, and meal label', () {
    expect(
      buildActivityFeed(
        sessions: sessions,
        weightLogs: weights,
        calorieEntries: meals,
        searchQuery: 'discarded',
      ),
      hasLength(1),
    );
    expect(
      buildActivityFeed(
        sessions: sessions,
        weightLogs: weights,
        calorieEntries: meals,
        searchQuery: 'morning',
      ),
      hasLength(1),
    );
    expect(
      buildActivityFeed(
        sessions: sessions,
        weightLogs: weights,
        calorieEntries: meals,
        searchQuery: 'chicken',
      ),
      hasLength(1),
    );
  });
}
