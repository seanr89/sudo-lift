import 'package:flutter_test/flutter_test.dart';
import 'package:sudo_lift/core/database/app_database.dart';
import 'package:sudo_lift/core/database/daos/workout_dao.dart';
import 'package:sudo_lift/core/domain/models/enums.dart';

import 'test_database_helper.dart';

Future<int> _insertCompletedSession(
  AppDatabase db, {
  required String dayLabel,
  required TrainingEnvironment environment,
  required DateTime completedAt,
  String exerciseId = 'barbell_bench_press',
  double weightKg = 80.0,
  int reps = 8,
  int sets = 2,
}) async {
  final sessionId = await db.workoutDao.startSession(
    dayLabel: dayLabel,
    environmentUsed: environment,
    startedAt: completedAt.subtract(const Duration(minutes: 45)),
    exercises: <StartSessionExerciseInput>[
      StartSessionExerciseInput(
        sortOrder: 0,
        movementPattern: MovementPattern.horizontalPush,
        exerciseId: exerciseId,
        targetSets: sets,
        repMin: 6,
        repMax: 10,
        restSeconds: 120,
      ),
    ],
  );

  final detail = (await db.workoutDao.getSessionDetail(sessionId))!;
  for (var i = 0; i < detail.exercises.first.sets.length; i++) {
    await db.workoutDao.updateLoggedSet(
      setId: detail.exercises.first.sets[i].id,
      weightKg: weightKg,
      reps: reps,
      isCompleted: true,
      completedAt: completedAt.subtract(Duration(minutes: 30 - i * 3)),
    );
  }
  await db.workoutDao.finishSession(sessionId, completedAt: completedAt);
  return sessionId;
}

void main() {
  late AppDatabase db;

  setUp(() async {
    db = await createTestDatabase();
  });

  tearDown(() async {
    await db.close();
  });

  test('getCompletedSessionsPage paginates, filters, and excludes non-completed sessions', () async {
    await _insertCompletedSession(
      db,
      dayLabel: 'Upper A',
      environment: TrainingEnvironment.gym,
      completedAt: DateTime(2026, 12, 10, 10),
      weightKg: 70,
    );
    await _insertCompletedSession(
      db,
      dayLabel: 'Upper B',
      environment: TrainingEnvironment.home,
      completedAt: DateTime(2026, 12, 12, 18),
      weightKg: 60,
      exerciseId: 'push_up',
    );
    await _insertCompletedSession(
      db,
      dayLabel: 'Upper A',
      environment: TrainingEnvironment.gym,
      completedAt: DateTime(2026, 12, 15, 22, 30),
      weightKg: 80,
    );
    await _insertCompletedSession(
      db,
      dayLabel: 'Lower A',
      environment: TrainingEnvironment.gym,
      completedAt: DateTime(2026, 12, 20, 9),
      weightKg: 100,
      exerciseId: 'barbell_back_squat',
    );

    // Non-completed sessions must be excluded.
    await db.workoutDao.startSession(
      dayLabel: 'Upper A',
      environmentUsed: TrainingEnvironment.gym,
      startedAt: DateTime(2026, 12, 25, 9),
      exercises: const <StartSessionExerciseInput>[],
    );
    final discardedId = await db.workoutDao.startSession(
      dayLabel: 'Upper A',
      environmentUsed: TrainingEnvironment.gym,
      startedAt: DateTime(2026, 12, 26, 9),
      exercises: const <StartSessionExerciseInput>[],
    );
    await db.workoutDao.discardSession(discardedId);

    // Page 1 (limit 2, offset 0)
    final page1 = await db.workoutDao.getCompletedSessionsPage(limit: 2, offset: 0);
    expect(page1.totalCount, 4);
    expect(page1.hasMore, isTrue);
    expect(page1.items.map((e) => e.session.dayLabel).toList(), <String>['Lower A', 'Upper A']);

    // Page 2 (limit 2, offset 2)
    final page2 = await db.workoutDao.getCompletedSessionsPage(limit: 2, offset: 2);
    expect(page2.totalCount, 4);
    expect(page2.hasMore, isFalse);
    expect(page2.items.map((e) => e.session.dayLabel).toList(), <String>['Upper B', 'Upper A']);

    // Environment filter
    final homeOnly = await db.workoutDao.getCompletedSessionsPage(
      environment: TrainingEnvironment.home,
    );
    expect(homeOnly.totalCount, 1);
    expect(homeOnly.items.first.session.dayLabel, 'Upper B');

    // Day label filter
    final upperAOnly = await db.workoutDao.getCompletedSessionsPage(
      dayLabel: 'Upper A',
    );
    expect(upperAOnly.totalCount, 2);

    // Date range filter (inclusive through endDate 23:59:59.999)
    final rangePage = await db.workoutDao.getCompletedSessionsPage(
      startDate: DateTime(2026, 12, 12),
      endDate: DateTime(2026, 12, 15),
    );
    expect(rangePage.totalCount, 2);
    expect(rangePage.items.map((e) => e.session.dayLabel).toList(), <String>['Upper A', 'Upper B']);

    // Distinct day labels
    final labels = await db.workoutDao.getDistinctCompletedDayLabels();
    expect(labels, <String>['Lower A', 'Upper A', 'Upper B']);
  });

  test('getCompletedSetsForExercise and getAllCompletedSetsWithContext return chronological completed sets', () async {
    final s1 = await _insertCompletedSession(
      db,
      dayLabel: 'Upper A',
      environment: TrainingEnvironment.gym,
      completedAt: DateTime(2026, 12, 10, 10),
      weightKg: 75,
      reps: 8,
      sets: 2,
    );
    await _insertCompletedSession(
      db,
      dayLabel: 'Upper B',
      environment: TrainingEnvironment.gym,
      completedAt: DateTime(2026, 12, 17, 10),
      weightKg: 80,
      reps: 8,
      sets: 1,
    );
    await _insertCompletedSession(
      db,
      dayLabel: 'Lower A',
      environment: TrainingEnvironment.gym,
      completedAt: DateTime(2026, 12, 18, 10),
      exerciseId: 'barbell_back_squat',
      weightKg: 100,
      reps: 5,
      sets: 1,
    );

    // Leave an uncompleted set in s1 — must not be returned.
    final detail = (await db.workoutDao.getSessionDetail(s1))!;
    await db.workoutDao.updateLoggedSet(
      setId: detail.exercises.first.sets.last.id,
      isCompleted: false,
    );

    final benchRecords = await db.workoutDao.getCompletedSetsForExercise(
      'barbell_bench_press',
    );
    expect(benchRecords, hasLength(2));
    expect(benchRecords[0].weightKg, 75);
    expect(benchRecords[1].weightKg, 80);

    final allRecords = await db.workoutDao.getAllCompletedSetsWithContext();
    expect(allRecords, hasLength(3));

    final recentOnly = await db.workoutDao.getAllCompletedSetsWithContext(
      since: DateTime(2026, 12, 17),
    );
    expect(recentOnly, hasLength(2));
  });
}
