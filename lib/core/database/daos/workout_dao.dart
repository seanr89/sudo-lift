import 'package:drift/drift.dart';

import '../../domain/models/enums.dart';
import '../../domain/models/exercise_item.dart';
import '../../domain/models/progression_hint.dart';
import '../../domain/workout_metrics.dart';
import '../app_database.dart';
import '../tables.dart';
import 'exercise_dao.dart';

part 'workout_dao.g.dart';

final class StartSessionExerciseInput {
  const StartSessionExerciseInput({
    required this.sortOrder,
    required this.movementPattern,
    required this.exerciseId,
    required this.targetSets,
    required this.repMin,
    required this.repMax,
    required this.restSeconds,
    this.prefilledSets = const <LoggedSetSnapshot>[],
  });

  final int sortOrder;
  final MovementPattern movementPattern;
  final String exerciseId;
  final int targetSets;
  final int repMin;
  final int repMax;
  final int restSeconds;
  final List<LoggedSetSnapshot> prefilledSets;
}

final class SessionExerciseWithSets {
  const SessionExerciseWithSets({
    required this.sessionExercise,
    required this.exercise,
    required this.sets,
  });

  final SessionExercise sessionExercise;
  final ExerciseItem exercise;
  final List<LoggedSet> sets;
}

final class HydratedWorkoutSession {
  const HydratedWorkoutSession({
    required this.session,
    required this.exercises,
  });

  final WorkoutSession session;
  final List<SessionExerciseWithSets> exercises;
}

final class WorkoutSessionSummary {
  const WorkoutSessionSummary({
    required this.session,
    required this.totalSets,
    required this.completedSets,
    required this.totalVolumeKg,
  });

  final WorkoutSession session;
  final int totalSets;
  final int completedSets;
  final double totalVolumeKg;
}

final class WorkoutHistoryPage {
  const WorkoutHistoryPage({
    required this.items,
    required this.totalCount,
    required this.hasMore,
  });

  final List<WorkoutSessionSummary> items;
  final int totalCount;
  final bool hasMore;
}

final class ExercisePr {
  const ExercisePr({
    required this.exerciseId,
    required this.maxWeightKg,
    required this.maxReps,
    required this.bestE1rmKg,
  });

  final String exerciseId;
  final double maxWeightKg;
  final int maxReps;
  final double bestE1rmKg;
}

@DriftAccessor(
  tables: <Type>[
    WorkoutPlans,
    PlanDays,
    WorkoutSessions,
    SessionExercises,
    LoggedSets,
    Exercises,
  ],
)
class WorkoutDao extends DatabaseAccessor<AppDatabase> with _$WorkoutDaoMixin {
  WorkoutDao(super.db);

  /// Starts a new `in_progress` workout session with normalized
  /// `session_exercises` and pre-filled uncompleted `logged_sets` in a single
  /// transaction.
  Future<int> startSession({
    int? planId,
    int? planDayId,
    required String dayLabel,
    required TrainingEnvironment environmentUsed,
    required List<StartSessionExerciseInput> exercises,
    DateTime? startedAt,
  }) {
    final timestamp = startedAt ?? DateTime.now();
    return transaction(() async {
      final sessionId = await into(workoutSessions).insert(
        WorkoutSessionsCompanion.insert(
          planId: Value<int?>(planId),
          planDayId: Value<int?>(planDayId),
          dayLabel: dayLabel,
          environmentUsed: environmentUsed,
          status: SessionStatus.inProgress,
          startedAt: timestamp,
        ),
      );

      for (final item in exercises) {
        final sessionExerciseId = await into(sessionExercises).insert(
          SessionExercisesCompanion.insert(
            sessionId: sessionId,
            sortOrder: item.sortOrder,
            movementPattern: item.movementPattern,
            exerciseId: item.exerciseId,
            targetSets: item.targetSets,
            repMin: item.repMin,
            repMax: item.repMax,
            restSeconds: item.restSeconds,
          ),
        );

        final totalRows = item.prefilledSets.length > item.targetSets
            ? item.prefilledSets.length
            : item.targetSets;

        for (var i = 0; i < totalRows; i++) {
          final prefill = i < item.prefilledSets.length
              ? item.prefilledSets[i]
              : null;
          await into(loggedSets).insert(
            LoggedSetsCompanion.insert(
              sessionId: sessionId,
              sessionExerciseId: sessionExerciseId,
              exerciseId: item.exerciseId,
              setNumber: i + 1,
              weightKg: Value<double>(prefill?.weightKg ?? 0.0),
              reps: Value<int>(prefill?.reps ?? item.repMin),
              isCompleted: const Value<bool>(false),
              completedAt: const Value<DateTime?>(null),
            ),
          );
        }
      }

      return sessionId;
    });
  }

  Stream<HydratedWorkoutSession?> watchActiveSession() {
    return customSelect(
      'SELECT 1',
      readsFrom: <ResultSetImplementation<Table, dynamic>>{
        workoutSessions,
        sessionExercises,
        loggedSets,
        exercises,
      },
    ).watch().asyncMap((_) => getActiveSession());
  }

  Future<HydratedWorkoutSession?> getActiveSession() async {
    final session = await (select(workoutSessions)
          ..where(
            ($WorkoutSessionsTable t) =>
                t.status.equalsValue(SessionStatus.inProgress),
          )
          ..orderBy(<OrderingTerm Function($WorkoutSessionsTable)>[
            ($WorkoutSessionsTable t) => OrderingTerm.desc(t.startedAt),
            ($WorkoutSessionsTable t) => OrderingTerm.desc(t.id),
          ])
          ..limit(1))
        .getSingleOrNull();
    if (session == null) return null;
    return _hydrateSession(session);
  }

  Stream<HydratedWorkoutSession?> watchSessionDetail(int sessionId) {
    return customSelect(
      'SELECT 1',
      readsFrom: <ResultSetImplementation<Table, dynamic>>{
        workoutSessions,
        sessionExercises,
        loggedSets,
        exercises,
      },
    ).watch().asyncMap((_) => getSessionDetail(sessionId));
  }

  Future<HydratedWorkoutSession?> getSessionDetail(int sessionId) async {
    final session = await (select(workoutSessions)
          ..where(($WorkoutSessionsTable t) => t.id.equals(sessionId)))
        .getSingleOrNull();
    if (session == null) return null;
    return _hydrateSession(session);
  }

  /// Swaps an exercise inside an active session without mutating
  /// `plan_exercises`. Also updates denormalized `logged_sets.exercise_id`.
  Future<void> swapSessionExercise({
    required int sessionExerciseId,
    required String newExerciseId,
    List<LoggedSetSnapshot>? resetSets,
    bool clearCompletion = false,
  }) {
    return transaction(() async {
      final sessionExercise = await (select(sessionExercises)
            ..where(
              ($SessionExercisesTable t) => t.id.equals(sessionExerciseId),
            ))
          .getSingleOrNull();
      if (sessionExercise == null) {
        throw StateError('SessionExercise $sessionExerciseId not found.');
      }

      await (update(sessionExercises)
            ..where(
              ($SessionExercisesTable t) => t.id.equals(sessionExerciseId),
            ))
          .write(
        SessionExercisesCompanion(exerciseId: Value<String>(newExerciseId)),
      );

      if (resetSets != null) {
        await (delete(loggedSets)
              ..where(
                ($LoggedSetsTable t) =>
                    t.sessionExerciseId.equals(sessionExerciseId),
              ))
            .go();
        for (var i = 0; i < resetSets.length; i++) {
          final snap = resetSets[i];
          await into(loggedSets).insert(
            LoggedSetsCompanion.insert(
              sessionId: sessionExercise.sessionId,
              sessionExerciseId: sessionExerciseId,
              exerciseId: newExerciseId,
              setNumber: i + 1,
              weightKg: Value<double>(snap.weightKg),
              reps: Value<int>(snap.reps),
              isCompleted: const Value<bool>(false),
              completedAt: const Value<DateTime?>(null),
            ),
          );
        }
      } else {
        await (update(loggedSets)
              ..where(
                ($LoggedSetsTable t) =>
                    t.sessionExerciseId.equals(sessionExerciseId),
              ))
            .write(
          LoggedSetsCompanion(
            exerciseId: Value<String>(newExerciseId),
            isCompleted: clearCompletion
                ? const Value<bool>(false)
                : const Value<bool>.absent(),
            completedAt: clearCompletion
                ? const Value<DateTime?>(null)
                : const Value<DateTime?>.absent(),
          ),
        );
      }
    });
  }

  /// Immediately updates an individual set row.
  ///
  /// When toggling [isCompleted] to `true` without an explicit [completedAt],
  /// `DateTime.now()` is recorded. When toggling to `false`, `completedAt` is
  /// cleared unless explicitly provided.
  Future<int> updateLoggedSet({
    required int setId,
    double? weightKg,
    int? reps,
    bool? isCompleted,
    DateTime? completedAt,
    bool clearCompletedAt = false,
  }) {
    Value<DateTime?> completedAtValue = const Value<DateTime?>.absent();
    if (clearCompletedAt) {
      completedAtValue = const Value<DateTime?>(null);
    } else if (completedAt != null) {
      completedAtValue = Value<DateTime?>(completedAt);
    } else if (isCompleted == true) {
      completedAtValue = Value<DateTime?>(DateTime.now());
    } else if (isCompleted == false) {
      completedAtValue = const Value<DateTime?>(null);
    }

    return (update(loggedSets)
          ..where(($LoggedSetsTable t) => t.id.equals(setId)))
        .write(
      LoggedSetsCompanion(
        weightKg: weightKg == null
            ? const Value<double>.absent()
            : Value<double>(weightKg),
        reps: reps == null ? const Value<int>.absent() : Value<int>(reps),
        isCompleted: isCompleted == null
            ? const Value<bool>.absent()
            : Value<bool>(isCompleted),
        completedAt: completedAtValue,
      ),
    );
  }

  Future<int> updateRestEndEpochMs({
    required int sessionId,
    required int? restEndEpochMs,
  }) {
    return (update(workoutSessions)
          ..where(($WorkoutSessionsTable t) => t.id.equals(sessionId)))
        .write(
      WorkoutSessionsCompanion(
        restEndEpochMs: Value<int?>(restEndEpochMs),
      ),
    );
  }

  /// Marks a session as completed, clears any persisted rest timer timestamp,
  /// and advances `workout_plans.next_day_index` modulo day count if linked to
  /// a plan — all in one transaction.
  Future<void> finishSession(int sessionId, {DateTime? completedAt}) {
    final timestamp = completedAt ?? DateTime.now();
    return transaction(() async {
      final session = await (select(workoutSessions)
            ..where(($WorkoutSessionsTable t) => t.id.equals(sessionId)))
          .getSingleOrNull();
      if (session == null) {
        throw StateError('WorkoutSession $sessionId not found.');
      }

      await (update(workoutSessions)
            ..where(($WorkoutSessionsTable t) => t.id.equals(sessionId)))
          .write(
        WorkoutSessionsCompanion(
          status: const Value<SessionStatus>(SessionStatus.completed),
          completedAt: Value<DateTime?>(timestamp),
          restEndEpochMs: const Value<int?>(null),
        ),
      );

      final planId = session.planId;
      if (planId != null) {
        final plan = await (select(workoutPlans)
              ..where(($WorkoutPlansTable t) => t.id.equals(planId)))
            .getSingleOrNull();
        if (plan != null) {
          final days = await (select(planDays)
                ..where(($PlanDaysTable t) => t.planId.equals(planId)))
              .get();
          if (days.isNotEmpty) {
            final nextIndex = (plan.nextDayIndex + 1) % days.length;
            await (update(workoutPlans)
                  ..where(($WorkoutPlansTable t) => t.id.equals(planId)))
                .write(
              WorkoutPlansCompanion(nextDayIndex: Value<int>(nextIndex)),
            );
          }
        }
      }
    });
  }

  Future<int> discardSession(int sessionId) {
    return (update(workoutSessions)
          ..where(($WorkoutSessionsTable t) => t.id.equals(sessionId)))
        .write(
      const WorkoutSessionsCompanion(
        status: Value<SessionStatus>(SessionStatus.discarded),
        restEndEpochMs: Value<int?>(null),
      ),
    );
  }

  Future<int> deleteSession(int sessionId) {
    return (delete(workoutSessions)
          ..where(($WorkoutSessionsTable t) => t.id.equals(sessionId)))
        .go();
  }

  /// Streams all workout sessions across all statuses (`in_progress`,
  /// `completed`, `discarded`), ordered newest first.
  Stream<List<WorkoutSessionSummary>> watchAllSessions() {
    return customSelect(
      'SELECT 1',
      readsFrom: <ResultSetImplementation<Table, dynamic>>{
        workoutSessions,
        loggedSets,
      },
    ).watch().asyncMap((_) => getAllSessions());
  }

  Future<List<WorkoutSessionSummary>> getAllSessions() async {
    final sessions = await (select(workoutSessions)
          ..orderBy(<OrderingTerm Function($WorkoutSessionsTable)>[
            ($WorkoutSessionsTable t) => OrderingTerm.desc(t.startedAt),
            ($WorkoutSessionsTable t) => OrderingTerm.desc(t.id),
          ]))
        .get();

    if (sessions.isEmpty) return const <WorkoutSessionSummary>[];

    final sessionIds = sessions.map((WorkoutSession s) => s.id).toList();
    final sets = await (select(loggedSets)
          ..where(($LoggedSetsTable t) => t.sessionId.isIn(sessionIds)))
        .get();

    final setsBySession = <int, List<LoggedSet>>{};
    for (final s in sets) {
      setsBySession.putIfAbsent(s.sessionId, () => <LoggedSet>[]).add(s);
    }

    return sessions.map((WorkoutSession session) {
      final sessionSets = setsBySession[session.id] ?? const <LoggedSet>[];
      var completedCount = 0;
      var volumeKg = 0.0;
      for (final s in sessionSets) {
        if (s.isCompleted) {
          completedCount++;
          volumeKg += s.weightKg * s.reps;
        }
      }
      return WorkoutSessionSummary(
        session: session,
        totalSets: sessionSets.length,
        completedSets: completedCount,
        totalVolumeKg: volumeKg,
      );
    }).toList(growable: false);
  }

  Stream<List<WorkoutSessionSummary>> watchRecentCompletedSessions({
    int limit = 10,
  }) {
    return customSelect(
      'SELECT 1',
      readsFrom: <ResultSetImplementation<Table, dynamic>>{
        workoutSessions,
        loggedSets,
      },
    ).watch().asyncMap((_) => getRecentCompletedSessions(limit: limit));
  }

  Future<List<WorkoutSessionSummary>> getRecentCompletedSessions({
    int limit = 10,
  }) async {
    final sessions = await (select(workoutSessions)
          ..where(
            ($WorkoutSessionsTable t) =>
                t.status.equalsValue(SessionStatus.completed),
          )
          ..orderBy(<OrderingTerm Function($WorkoutSessionsTable)>[
            ($WorkoutSessionsTable t) => OrderingTerm.desc(t.completedAt),
            ($WorkoutSessionsTable t) => OrderingTerm.desc(t.startedAt),
            ($WorkoutSessionsTable t) => OrderingTerm.desc(t.id),
          ])
          ..limit(limit))
        .get();

    if (sessions.isEmpty) return const <WorkoutSessionSummary>[];

    return _hydrateSessionSummaries(sessions);
  }

  /// Queries a paginated, filtered slice of completed workout sessions.
  ///
  /// [endDate] is treated inclusively through `23:59:59.999` local time.
  Future<WorkoutHistoryPage> getCompletedSessionsPage({
    TrainingEnvironment? environment,
    String? dayLabel,
    DateTime? startDate,
    DateTime? endDate,
    int limit = 20,
    int offset = 0,
  }) async {
    Expression<bool> buildPredicate($WorkoutSessionsTable t) {
      Expression<bool> predicate =
          t.status.equalsValue(SessionStatus.completed);
      if (environment != null) {
        predicate = predicate & t.environmentUsed.equalsValue(environment);
      }
      if (dayLabel != null && dayLabel.isNotEmpty) {
        predicate = predicate & t.dayLabel.equals(dayLabel);
      }
      if (startDate != null) {
        final startMs = DateTime(
          startDate.year,
          startDate.month,
          startDate.day,
        ).millisecondsSinceEpoch;
        predicate = predicate &
            (t.completedAt.isBiggerOrEqualValue(startMs) |
                (t.completedAt.isNull() &
                    t.startedAt.isBiggerOrEqualValue(startMs)));
      }
      if (endDate != null) {
        final endMs = DateTime(
          endDate.year,
          endDate.month,
          endDate.day,
          23,
          59,
          59,
          999,
        ).millisecondsSinceEpoch;
        predicate = predicate &
            (t.completedAt.isSmallerOrEqualValue(endMs) |
                (t.completedAt.isNull() &
                    t.startedAt.isSmallerOrEqualValue(endMs)));
      }
      return predicate;
    }

    final countExpr = workoutSessions.id.count();
    final countQuery = selectOnly(workoutSessions)
      ..addColumns(<Expression<Object>>[countExpr])
      ..where(buildPredicate(workoutSessions));
    final countRow = await countQuery.getSingle();
    final totalCount = countRow.read(countExpr) ?? 0;

    if (totalCount == 0 || offset >= totalCount) {
      return WorkoutHistoryPage(
        items: const <WorkoutSessionSummary>[],
        totalCount: totalCount,
        hasMore: false,
      );
    }

    final sessions = await (select(workoutSessions)
          ..where(buildPredicate)
          ..orderBy(<OrderingTerm Function($WorkoutSessionsTable)>[
            ($WorkoutSessionsTable t) => OrderingTerm.desc(t.completedAt),
            ($WorkoutSessionsTable t) => OrderingTerm.desc(t.startedAt),
            ($WorkoutSessionsTable t) => OrderingTerm.desc(t.id),
          ])
          ..limit(limit, offset: offset))
        .get();

    final items = await _hydrateSessionSummaries(sessions);
    return WorkoutHistoryPage(
      items: items,
      totalCount: totalCount,
      hasMore: offset + items.length < totalCount,
    );
  }

  /// Returns sorted distinct `day_label` values across completed sessions.
  Future<List<String>> getDistinctCompletedDayLabels() async {
    final query = selectOnly(workoutSessions, distinct: true)
      ..addColumns(<Expression<Object>>[workoutSessions.dayLabel])
      ..where(workoutSessions.status.equalsValue(SessionStatus.completed))
      ..orderBy(<OrderingTerm>[OrderingTerm.asc(workoutSessions.dayLabel)]);
    final rows = await query.get();
    return rows
        .map((TypedResult row) => row.read(workoutSessions.dayLabel)!)
        .toList(growable: false);
  }

  /// Streams completed set records for [exerciseId], ordered chronologically.
  Stream<List<CompletedSetRecord>> watchCompletedSetsForExercise(
    String exerciseId,
  ) {
    return customSelect(
      'SELECT 1',
      readsFrom: <ResultSetImplementation<Table, dynamic>>{
        workoutSessions,
        loggedSets,
        exercises,
      },
    ).watch().asyncMap((_) => getCompletedSetsForExercise(exerciseId));
  }

  /// Fetches completed set records for [exerciseId], ordered chronologically.
  Future<List<CompletedSetRecord>> getCompletedSetsForExercise(
    String exerciseId,
  ) async {
    final query = select(loggedSets).join(<Join<HasResultSet, dynamic>>[
      innerJoin(
        workoutSessions,
        workoutSessions.id.equalsExp(loggedSets.sessionId),
      ),
      innerJoin(
        exercises,
        exercises.id.equalsExp(loggedSets.exerciseId),
      ),
    ])
      ..where(
        loggedSets.exerciseId.equals(exerciseId) &
            workoutSessions.status.equalsValue(SessionStatus.completed) &
            loggedSets.isCompleted.equals(true),
      )
      ..orderBy(<OrderingTerm>[
        OrderingTerm.asc(workoutSessions.completedAt),
        OrderingTerm.asc(workoutSessions.startedAt),
        OrderingTerm.asc(workoutSessions.id),
        OrderingTerm.asc(loggedSets.setNumber),
        OrderingTerm.asc(loggedSets.id),
      ]);

    final rows = await query.get();
    return _rowsToCompletedSetRecords(rows);
  }

  /// Streams all completed sets with session and exercise context.
  Stream<List<CompletedSetRecord>> watchAllCompletedSetsWithContext({
    DateTime? since,
  }) {
    return customSelect(
      'SELECT 1',
      readsFrom: <ResultSetImplementation<Table, dynamic>>{
        workoutSessions,
        loggedSets,
        exercises,
      },
    ).watch().asyncMap((_) => getAllCompletedSetsWithContext(since: since));
  }

  /// Fetches all completed sets with session and exercise context, optionally
  /// constrained to sessions completed/started on or after [since].
  Future<List<CompletedSetRecord>> getAllCompletedSetsWithContext({
    DateTime? since,
  }) async {
    Expression<bool> predicate =
        workoutSessions.status.equalsValue(SessionStatus.completed) &
            loggedSets.isCompleted.equals(true);
    if (since != null) {
      final sinceMs = since.millisecondsSinceEpoch;
      predicate = predicate &
          (workoutSessions.completedAt.isBiggerOrEqualValue(sinceMs) |
              (workoutSessions.completedAt.isNull() &
                  workoutSessions.startedAt.isBiggerOrEqualValue(sinceMs)));
    }

    final query = select(loggedSets).join(<Join<HasResultSet, dynamic>>[
      innerJoin(
        workoutSessions,
        workoutSessions.id.equalsExp(loggedSets.sessionId),
      ),
      innerJoin(
        exercises,
        exercises.id.equalsExp(loggedSets.exerciseId),
      ),
    ])
      ..where(predicate)
      ..orderBy(<OrderingTerm>[
        OrderingTerm.asc(workoutSessions.completedAt),
        OrderingTerm.asc(workoutSessions.startedAt),
        OrderingTerm.asc(workoutSessions.id),
        OrderingTerm.asc(loggedSets.setNumber),
        OrderingTerm.asc(loggedSets.id),
      ]);

    final rows = await query.get();
    return _rowsToCompletedSetRecords(rows);
  }

  Future<List<WorkoutSessionSummary>> _hydrateSessionSummaries(
    List<WorkoutSession> sessions,
  ) async {
    if (sessions.isEmpty) return const <WorkoutSessionSummary>[];

    final sessionIds = sessions.map((WorkoutSession s) => s.id).toList();
    final sets = await (select(loggedSets)
          ..where(($LoggedSetsTable t) => t.sessionId.isIn(sessionIds)))
        .get();

    final setsBySession = <int, List<LoggedSet>>{};
    for (final s in sets) {
      setsBySession.putIfAbsent(s.sessionId, () => <LoggedSet>[]).add(s);
    }

    return sessions.map((WorkoutSession session) {
      final sessionSets = setsBySession[session.id] ?? const <LoggedSet>[];
      var completedCount = 0;
      var volumeKg = 0.0;
      for (final s in sessionSets) {
        if (s.isCompleted) {
          completedCount++;
          volumeKg += s.weightKg * s.reps;
        }
      }
      return WorkoutSessionSummary(
        session: session,
        totalSets: sessionSets.length,
        completedSets: completedCount,
        totalVolumeKg: volumeKg,
      );
    }).toList(growable: false);
  }

  List<CompletedSetRecord> _rowsToCompletedSetRecords(List<TypedResult> rows) {
    final exerciseCache = <String, ExerciseItem>{};
    return rows.map((TypedResult row) {
      final s = row.readTable(loggedSets);
      final session = row.readTable(workoutSessions);
      final exRow = row.readTable(exercises);
      final exercise = exerciseCache.putIfAbsent(
        exRow.id,
        () => ExerciseDao.rowToItem(exRow),
      );
      return CompletedSetRecord(
        sessionId: session.id,
        sessionDate: session.completedAt ?? session.startedAt,
        dayLabel: session.dayLabel,
        environment: session.environmentUsed,
        exercise: exercise,
        setNumber: s.setNumber,
        weightKg: s.weightKg,
        reps: s.reps,
      );
    }).toList(growable: false);
  }

  /// Returns the sets from the most recent `completed` workout session that
  /// contained [exerciseId], ordered by `set_number ASC`.
  Future<List<LoggedSetSnapshot>> getLastCompletedSets(
    String exerciseId,
  ) async {
    final recentSessionRow = await (select(loggedSets).join(
      <Join<HasResultSet, dynamic>>[
        innerJoin(
          workoutSessions,
          workoutSessions.id.equalsExp(loggedSets.sessionId),
        ),
      ],
    )
          ..where(
            loggedSets.exerciseId.equals(exerciseId) &
                workoutSessions.status.equalsValue(SessionStatus.completed),
          )
          ..orderBy(<OrderingTerm>[
            OrderingTerm.desc(workoutSessions.completedAt),
            OrderingTerm.desc(workoutSessions.startedAt),
            OrderingTerm.desc(workoutSessions.id),
          ])
          ..limit(1))
        .getSingleOrNull();

    if (recentSessionRow == null) return const <LoggedSetSnapshot>[];

    final lastSessionId = recentSessionRow.readTable(workoutSessions).id;
    final rows = await (select(loggedSets)
          ..where(
            ($LoggedSetsTable t) =>
                t.sessionId.equals(lastSessionId) &
                t.exerciseId.equals(exerciseId),
          )
          ..orderBy(<OrderingTerm Function($LoggedSetsTable)>[
            ($LoggedSetsTable t) => OrderingTerm.asc(t.setNumber),
            ($LoggedSetsTable t) => OrderingTerm.asc(t.id),
          ]))
        .get();

    return rows
        .map(
          (LoggedSet s) => LoggedSetSnapshot(
            setNumber: s.setNumber,
            weightKg: s.weightKg,
            reps: s.reps,
            isCompleted: s.isCompleted,
          ),
        )
        .toList(growable: false);
  }

  /// Computes all-time PRs (`maxWeightKg`, `maxReps`, `bestE1rmKg`) across all
  /// completed sets inside completed workout sessions.
  Future<Map<String, ExercisePr>> getAllTimePrs({
    Iterable<String>? exerciseIds,
  }) async {
    final idList = exerciseIds?.toSet().toList(growable: false);
    if (idList != null && idList.isEmpty) return const <String, ExercisePr>{};

    final query = select(loggedSets).join(<Join<HasResultSet, dynamic>>[
      innerJoin(
        workoutSessions,
        workoutSessions.id.equalsExp(loggedSets.sessionId),
      ),
    ]);

    Expression<bool> predicate =
        workoutSessions.status.equalsValue(SessionStatus.completed) &
            loggedSets.isCompleted.equals(true);
    if (idList != null) {
      predicate = predicate & loggedSets.exerciseId.isIn(idList);
    }
    query.where(predicate);

    final rows = await query.get();
    final acc = <String, ({double maxWeight, int maxReps, double bestE1rm})>{};

    for (final row in rows) {
      final s = row.readTable(loggedSets);
      final e1rm = WorkoutMetrics.calculateE1rm(s.weightKg, s.reps);
      final current = acc[s.exerciseId];
      if (current == null) {
        acc[s.exerciseId] = (
          maxWeight: s.weightKg,
          maxReps: s.reps,
          bestE1rm: e1rm,
        );
      } else {
        acc[s.exerciseId] = (
          maxWeight:
              s.weightKg > current.maxWeight ? s.weightKg : current.maxWeight,
          maxReps: s.reps > current.maxReps ? s.reps : current.maxReps,
          bestE1rm: e1rm > current.bestE1rm ? e1rm : current.bestE1rm,
        );
      }
    }

    return acc.map(
      (String id, ({double bestE1rm, int maxReps, double maxWeight}) stats) =>
          MapEntry<String, ExercisePr>(
        id,
        ExercisePr(
          exerciseId: id,
          maxWeightKg: stats.maxWeight,
          maxReps: stats.maxReps,
          bestE1rmKg: stats.bestE1rm,
        ),
      ),
    );
  }

  Future<ExercisePr?> getExercisePr(String exerciseId) async {
    final map = await getAllTimePrs(exerciseIds: <String>[exerciseId]);
    return map[exerciseId];
  }

  Future<HydratedWorkoutSession> _hydrateSession(WorkoutSession session) async {
    final joinedExercises = await (select(sessionExercises).join(
      <Join<HasResultSet, dynamic>>[
        innerJoin(
          exercises,
          exercises.id.equalsExp(sessionExercises.exerciseId),
        ),
      ],
    )
          ..where(sessionExercises.sessionId.equals(session.id))
          ..orderBy(<OrderingTerm>[
            OrderingTerm.asc(sessionExercises.sortOrder),
            OrderingTerm.asc(sessionExercises.id),
          ]))
        .get();

    final sets = await (select(loggedSets)
          ..where(($LoggedSetsTable t) => t.sessionId.equals(session.id))
          ..orderBy(<OrderingTerm Function($LoggedSetsTable)>[
            ($LoggedSetsTable t) => OrderingTerm.asc(t.setNumber),
            ($LoggedSetsTable t) => OrderingTerm.asc(t.id),
          ]))
        .get();

    final setsByExerciseId = <int, List<LoggedSet>>{};
    for (final s in sets) {
      setsByExerciseId
          .putIfAbsent(s.sessionExerciseId, () => <LoggedSet>[])
          .add(s);
    }

    final hydratedExercises = joinedExercises.map((TypedResult row) {
      final se = row.readTable(sessionExercises);
      final ex = row.readTable(exercises);
      return SessionExerciseWithSets(
        sessionExercise: se,
        exercise: ExerciseDao.rowToItem(ex),
        sets: List<LoggedSet>.unmodifiable(
          setsByExerciseId[se.id] ?? const <LoggedSet>[],
        ),
      );
    }).toList(growable: false);

    return HydratedWorkoutSession(
      session: session,
      exercises: List<SessionExerciseWithSets>.unmodifiable(hydratedExercises),
    );
  }
}
