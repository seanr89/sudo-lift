import 'package:flutter_test/flutter_test.dart';
import 'package:sudo_lift/core/database/app_database.dart';
import 'package:sudo_lift/core/database/daos/workout_dao.dart';
import 'package:sudo_lift/core/domain/models/enums.dart';
import 'package:sudo_lift/core/domain/models/generated_plan.dart';
import 'package:sudo_lift/core/domain/models/progression_hint.dart';

import 'test_database_helper.dart';

GeneratedPlan _buildSamplePlan({
  required String name,
  required TrainingEnvironment environment,
}) {
  return GeneratedPlan(
    name: name,
    splitType: SplitType.fullBody,
    environment: environment,
    daysPerWeek: 2,
    days: const <GeneratedPlanDay>[
      GeneratedPlanDay(
        dayIndex: 0,
        label: 'Full Body A',
        exercises: <GeneratedPlanExercise>[
          GeneratedPlanExercise(
            sortOrder: 0,
            movementPattern: MovementPattern.kneeDominant,
            exerciseId: 'barbell_back_squat',
            exerciseName: 'Barbell Back Squat',
            targetSets: 3,
            repMin: 6,
            repMax: 8,
            restSeconds: 150,
          ),
          GeneratedPlanExercise(
            sortOrder: 1,
            movementPattern: MovementPattern.horizontalPush,
            exerciseId: 'barbell_bench_press',
            exerciseName: 'Barbell Bench Press',
            targetSets: 3,
            repMin: 6,
            repMax: 8,
            restSeconds: 150,
          ),
        ],
      ),
      GeneratedPlanDay(
        dayIndex: 1,
        label: 'Full Body B',
        exercises: <GeneratedPlanExercise>[
          GeneratedPlanExercise(
            sortOrder: 0,
            movementPattern: MovementPattern.horizontalPush,
            exerciseId: 'push_up',
            exerciseName: 'Push-Up',
            targetSets: 3,
            repMin: 10,
            repMax: 15,
            restSeconds: 90,
          ),
        ],
      ),
    ],
  );
}

void main() {
  late AppDatabase db;

  setUp(() async {
    db = await createTestDatabase();
  });

  tearDown(() async {
    await db.close();
  });

  test('save plan archives previous active plan on permanent switch', () async {
    final gymPlanId = await db.planDao.saveGeneratedPlan(
      _buildSamplePlan(
        name: 'Full Body (Gym)',
        environment: TrainingEnvironment.gym,
      ),
      createdAt: DateTime(2026, 12, 1),
    );
    final homePlanId = await db.planDao.saveGeneratedPlan(
      _buildSamplePlan(
        name: 'Full Body (Home)',
        environment: TrainingEnvironment.home,
      ),
      createdAt: DateTime(2026, 12, 2),
    );

    final active = await db.planDao.getActivePlan();
    expect(active, isNotNull);
    expect(active!.plan.id, homePlanId);
    expect(active.days, hasLength(2));
    expect(active.nextDay!.day.label, 'Full Body A');

    final gymPlan = await db.planDao.getPlanById(gymPlanId);
    expect(gymPlan!.plan.isActive, isFalse);

    // Switch back to gym plan.
    await db.planDao.setActivePlan(gymPlanId);
    final switched = await db.planDao.getActivePlan();
    expect(switched!.plan.id, gymPlanId);
    expect((await db.planDao.getPlanById(homePlanId))!.plan.isActive, isFalse);
  });

  test('plan exercise swap updates plan_exercises template', () async {
    final planId = await db.planDao.saveGeneratedPlan(
      _buildSamplePlan(
        name: 'Full Body (Gym)',
        environment: TrainingEnvironment.gym,
      ),
    );
    final plan = (await db.planDao.getPlanById(planId))!;
    final squatSlot = plan.days.first.exercises.first;

    await db.planDao.swapPlanExercise(
      planExerciseId: squatSlot.planExercise.id,
      newExerciseId: 'leg_press',
    );

    final updated = (await db.planDao.getPlanById(planId))!;
    expect(updated.days.first.exercises.first.exercise.id, 'leg_press');
  });

  test(
      'active session lifecycle: pre-fill, swap without mutating plan, '
      'resume, finish advances and wraps next_day_index', () async {
    final planId = await db.planDao.saveGeneratedPlan(
      _buildSamplePlan(
        name: 'Full Body (Gym)',
        environment: TrainingEnvironment.gym,
      ),
    );
    final plan = (await db.planDao.getPlanById(planId))!;
    final dayA = plan.days.first;

    // Start session 1 with pre-filled sets.
    final s1Id = await db.workoutDao.startSession(
      planId: planId,
      planDayId: dayA.day.id,
      dayLabel: dayA.day.label,
      environmentUsed: TrainingEnvironment.home,
      startedAt: DateTime(2026, 12, 20, 9, 0),
      exercises: const <StartSessionExerciseInput>[
        StartSessionExerciseInput(
          sortOrder: 0,
          movementPattern: MovementPattern.kneeDominant,
          exerciseId: 'barbell_back_squat',
          targetSets: 3,
          repMin: 6,
          repMax: 8,
          restSeconds: 150,
          prefilledSets: <LoggedSetSnapshot>[
            LoggedSetSnapshot(
              setNumber: 1,
              weightKg: 80,
              reps: 6,
              isCompleted: true,
            ),
            LoggedSetSnapshot(
              setNumber: 2,
              weightKg: 80,
              reps: 6,
              isCompleted: true,
            ),
          ],
        ),
        StartSessionExerciseInput(
          sortOrder: 1,
          movementPattern: MovementPattern.horizontalPush,
          exerciseId: 'barbell_bench_press',
          targetSets: 2,
          repMin: 6,
          repMax: 8,
          restSeconds: 150,
        ),
      ],
    );

    // Resume query finds active session with pre-filled uncompleted sets.
    final active1 = await db.workoutDao.getActiveSession();
    expect(active1, isNotNull);
    expect(active1!.session.id, s1Id);
    expect(active1.session.environmentUsed, TrainingEnvironment.home);

    final squatSets = active1.exercises[0].sets;
    expect(squatSets, hasLength(3));
    expect(squatSets[0].weightKg, 80);
    expect(squatSets[0].reps, 6);
    expect(squatSets[0].isCompleted, isFalse);
    expect(squatSets[1].weightKg, 80);
    expect(squatSets[2].weightKg, 0);
    expect(squatSets[2].reps, 6); // repMin pad

    // Swap squat -> leg_press mid-workout without mutating plan_exercises.
    await db.workoutDao.swapSessionExercise(
      sessionExerciseId: active1.exercises[0].sessionExercise.id,
      newExerciseId: 'leg_press',
    );

    final afterSwapPlan = (await db.planDao.getPlanById(planId))!;
    expect(
      afterSwapPlan.days.first.exercises.first.exercise.id,
      'barbell_back_squat',
    );

    final afterSwapSession = (await db.workoutDao.getActiveSession())!;
    expect(afterSwapSession.exercises[0].exercise.id, 'leg_press');
    expect(
      afterSwapSession.exercises[0].sets.every(
        (LoggedSet s) => s.exerciseId == 'leg_press',
      ),
      isTrue,
    );

    // Log sets and rest timer timestamp.
    await db.workoutDao.updateLoggedSet(
      setId: afterSwapSession.exercises[0].sets[0].id,
      weightKg: 120,
      reps: 8,
      isCompleted: true,
      completedAt: DateTime(2026, 12, 20, 9, 10),
    );
    await db.workoutDao.updateLoggedSet(
      setId: afterSwapSession.exercises[0].sets[1].id,
      weightKg: 130,
      reps: 6,
      isCompleted: true,
      completedAt: DateTime(2026, 12, 20, 9, 13),
    );
    await db.workoutDao.updateRestEndEpochMs(
      sessionId: s1Id,
      restEndEpochMs: 1797758000000,
    );

    final resumed = (await db.workoutDao.getActiveSession())!;
    expect(resumed.session.restEndEpochMs, 1797758000000);
    expect(resumed.exercises[0].sets[0].isCompleted, isTrue);
    expect(resumed.exercises[0].sets[0].weightKg, 120);

    // Finish session 1 -> clears rest timer, advances next_day_index 0 -> 1.
    await db.workoutDao.finishSession(
      s1Id,
      completedAt: DateTime(2026, 12, 20, 9, 45),
    );
    expect(await db.workoutDao.getActiveSession(), isNull);

    final finished1 = (await db.workoutDao.getSessionDetail(s1Id))!;
    expect(finished1.session.status, SessionStatus.completed);
    expect(finished1.session.restEndEpochMs, isNull);
    expect((await db.planDao.getPlanById(planId))!.plan.nextDayIndex, 1);

    // Start & finish session 2 -> wraps next_day_index 1 -> 0.
    final s2Id = await db.workoutDao.startSession(
      planId: planId,
      planDayId: plan.days[1].day.id,
      dayLabel: plan.days[1].day.label,
      environmentUsed: TrainingEnvironment.gym,
      startedAt: DateTime(2026, 12, 22, 9, 0),
      exercises: const <StartSessionExerciseInput>[
        StartSessionExerciseInput(
          sortOrder: 0,
          movementPattern: MovementPattern.kneeDominant,
          exerciseId: 'leg_press',
          targetSets: 2,
          repMin: 8,
          repMax: 12,
          restSeconds: 120,
        ),
      ],
    );
    final s2 = (await db.workoutDao.getSessionDetail(s2Id))!;
    await db.workoutDao.updateLoggedSet(
      setId: s2.exercises[0].sets[0].id,
      weightKg: 140,
      reps: 10,
      isCompleted: true,
      completedAt: DateTime(2026, 12, 22, 9, 10),
    );
    await db.workoutDao.finishSession(
      s2Id,
      completedAt: DateTime(2026, 12, 22, 9, 30),
    );
    expect((await db.planDao.getPlanById(planId))!.plan.nextDayIndex, 0);

    // Recent completed sessions sorted newest first with accurate volume.
    final history = await db.workoutDao.getRecentCompletedSessions(limit: 10);
    expect(history, hasLength(2));
    expect(history[0].session.id, s2Id);
    expect(history[0].completedSets, 1);
    expect(history[0].totalVolumeKg, 1400);
    expect(history[1].session.id, s1Id);
    expect(history[1].completedSets, 2);
    expect(history[1].totalVolumeKg, 120 * 8 + 130 * 6);

    // Last completed sets come from session 2 (most recent completed).
    final lastLegPress = await db.workoutDao.getLastCompletedSets('leg_press');
    expect(lastLegPress, hasLength(2));
    expect(lastLegPress[0].weightKg, 140);
    expect(lastLegPress[0].reps, 10);
    expect(lastLegPress[0].isCompleted, isTrue);
    expect(lastLegPress[1].isCompleted, isFalse);

    // All-time PRs across both completed sessions.
    final pr = await db.workoutDao.getExercisePr('leg_press');
    expect(pr, isNotNull);
    expect(pr!.maxWeightKg, 140);
    expect(pr.maxReps, 10);
    expect(pr.bestE1rmKg, closeTo(140 * (1 + 10 / 30), 0.001));
  });

  test('discarded sessions are excluded from active, history, and PRs',
      () async {
    final sId = await db.workoutDao.startSession(
      dayLabel: 'Ad-hoc',
      environmentUsed: TrainingEnvironment.gym,
      exercises: const <StartSessionExerciseInput>[
        StartSessionExerciseInput(
          sortOrder: 0,
          movementPattern: MovementPattern.horizontalPush,
          exerciseId: 'barbell_bench_press',
          targetSets: 1,
          repMin: 5,
          repMax: 8,
          restSeconds: 150,
        ),
      ],
    );
    final detail = (await db.workoutDao.getSessionDetail(sId))!;
    await db.workoutDao.updateLoggedSet(
      setId: detail.exercises[0].sets[0].id,
      weightKg: 200,
      reps: 10,
      isCompleted: true,
    );
    await db.workoutDao.updateRestEndEpochMs(
      sessionId: sId,
      restEndEpochMs: 1797758000000,
    );
    await db.workoutDao.discardSession(sId);

    expect(await db.workoutDao.getActiveSession(), isNull);
    expect(await db.workoutDao.getRecentCompletedSessions(), isEmpty);
    expect(await db.workoutDao.getLastCompletedSets('barbell_bench_press'),
        isEmpty);
    expect(await db.workoutDao.getExercisePr('barbell_bench_press'), isNull);
    expect(
      (await db.workoutDao.getSessionDetail(sId))!.session.restEndEpochMs,
      isNull,
    );
  });
}
