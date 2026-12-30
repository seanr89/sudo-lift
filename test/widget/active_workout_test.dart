import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sudo_lift/core/database/app_database.dart';
import 'package:sudo_lift/core/database/daos/workout_dao.dart';
import 'package:sudo_lift/core/database/exercise_seeder.dart';
import 'package:sudo_lift/core/database/tables.dart';
import 'package:sudo_lift/core/domain/models/enums.dart';
import 'package:sudo_lift/core/platform/rest_notification_service.dart';
import 'package:sudo_lift/core/platform/wakelock_service.dart';
import 'package:sudo_lift/core/providers/core_providers.dart';
import 'package:sudo_lift/core/theme/app_theme.dart';
import 'package:sudo_lift/features/plan/routine_engine.dart';
import 'package:sudo_lift/features/workouts/active_session_controller.dart';
import 'package:sudo_lift/features/workouts/progression_engine.dart';
import 'package:sudo_lift/features/workouts/workout_screen.dart';

final class FakeRestNotificationService implements RestNotificationService {
  int initCalls = 0;
  int permissionCalls = 0;
  int cancelCalls = 0;
  final List<({int sessionId, DateTime endTime, String? title, String? body})>
      scheduledCalls =
      <({int sessionId, DateTime endTime, String? title, String? body})>[];

  @override
  Future<void> initialize() async {
    initCalls++;
  }

  @override
  Future<bool> requestPermissionIfNeeded() async {
    permissionCalls++;
    return true;
  }

  @override
  Future<void> scheduleRestFinished({
    required int sessionId,
    required DateTime endTime,
    String? title,
    String? body,
  }) async {
    scheduledCalls.add((
      sessionId: sessionId,
      endTime: endTime,
      title: title,
      body: body,
    ));
  }

  @override
  Future<void> cancelRestNotification() async {
    cancelCalls++;
  }
}

final class FakeWakelockService implements WakelockService {
  int enableCalls = 0;
  int disableCalls = 0;
  final List<bool> setEnabledCalls = <bool>[];
  bool isEnabled = false;

  @override
  Future<void> enable() async {
    enableCalls++;
    isEnabled = true;
  }

  @override
  Future<void> disable() async {
    disableCalls++;
    isEnabled = false;
  }

  @override
  Future<void> setEnabled(bool enabled) async {
    setEnabledCalls.add(enabled);
    isEnabled = enabled;
  }
}

Future<void> _pumpUntilFound(
  WidgetTester tester,
  Finder finder, {
  int maxPumps = 40,
}) async {
  for (var i = 0; i < maxPumps; i++) {
    await tester.pump(const Duration(milliseconds: 50));
    if (finder.evaluate().isNotEmpty) return;
  }
}

Future<void> _unmount(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(Duration.zero);
}

Future<({int planId, int activeSessionId, int firstSetId, int secondSetId, int firstSessionExerciseId})>
    _seedProfilePlanAndSessions(
  AppDatabase db, {
  UnitSystem unitSystem = UnitSystem.metric,
  bool wakelockEnabled = true,
  DateTime? now,
}) async {
  final timestamp = now ?? DateTime(2026, 12, 30, 12, 0);

  await db.profileDao.upsertProfile(
    UserProfilesCompanion.insert(
      age: 29,
      sex: BiologicalSex.male,
      heightCm: 180,
      weightKg: 80,
      activityLevel: ActivityLevel.moderatelyActive,
      goal: FitnessGoal.maintain,
      daysPerWeek: 4,
      activeEnvironment: TrainingEnvironment.gym,
      gymEquipmentJson: encodeEquipmentTags(kDefaultGymEquipment),
      homeEquipmentJson: encodeEquipmentTags(kDefaultHomeEquipment),
      unitSystem: Value<UnitSystem>(unitSystem),
      wakelockEnabled: Value<bool>(wakelockEnabled),
      catalogVersion: const Value<int>(1),
      updatedAt: timestamp,
    ),
  );

  final catalog = await db.exerciseDao.getAllExercises();
  final generatedPlan = RoutineEngine.generatePlan(
    daysPerWeek: 4,
    environment: TrainingEnvironment.gym,
    availableEquipment: kDefaultGymEquipment.toSet(),
    catalog: catalog,
  );
  final planId = await db.planDao.saveGeneratedPlan(
    generatedPlan,
    createdAt: timestamp,
  );
  final activePlan = (await db.planDao.getActivePlan())!;
  final firstDay = activePlan.days.first;
  final firstPlanExercise = firstDay.exercises.first;

  // Seed a prior completed session where the first exercise hit repMax on all sets.
  final priorSessionId = await db.workoutDao.startSession(
    planId: planId,
    planDayId: firstDay.day.id,
    dayLabel: firstDay.day.label,
    environmentUsed: TrainingEnvironment.gym,
    startedAt: timestamp.subtract(const Duration(days: 3)),
    exercises: <StartSessionExerciseInput>[
      StartSessionExerciseInput(
        sortOrder: 0,
        movementPattern: firstPlanExercise.planExercise.movementPattern,
        exerciseId: firstPlanExercise.exercise.id,
        targetSets: firstPlanExercise.planExercise.targetSets,
        repMin: firstPlanExercise.planExercise.repMin,
        repMax: firstPlanExercise.planExercise.repMax,
        restSeconds: firstPlanExercise.planExercise.restSeconds,
      ),
    ],
  );
  final priorDetail = (await db.workoutDao.getSessionDetail(priorSessionId))!;
  for (final s in priorDetail.exercises.first.sets) {
    await db.workoutDao.updateLoggedSet(
      setId: s.id,
      weightKg: 60.0,
      reps: firstPlanExercise.planExercise.repMax,
      isCompleted: true,
      completedAt: timestamp.subtract(const Duration(days: 3)),
    );
  }
  // Finish without shifting nextDayIndex so active test starts at day 0.
  await db.workoutDao.finishSession(
    priorSessionId,
    completedAt: timestamp.subtract(const Duration(days: 3)),
  );
  await (db.update(db.workoutPlans)
        ..where(($WorkoutPlansTable t) => t.id.equals(planId)))
      .write(const WorkoutPlansCompanion(nextDayIndex: Value<int>(0)));

  // Build active in_progress session using ProgressionEngine prefill.
  final inputs = <StartSessionExerciseInput>[];
  for (final slot in firstDay.exercises.take(2)) {
    final lastSets = await db.workoutDao.getLastCompletedSets(slot.exercise.id);
    final hint = ProgressionEngine.calculate(
      exercise: slot.exercise,
      targetSets: slot.planExercise.targetSets,
      repMin: slot.planExercise.repMin,
      repMax: slot.planExercise.repMax,
      lastCompletedSets: lastSets,
      unitSystem: unitSystem,
    );
    inputs.add(
      StartSessionExerciseInput(
        sortOrder: slot.planExercise.sortOrder,
        movementPattern: slot.planExercise.movementPattern,
        exerciseId: slot.exercise.id,
        targetSets: slot.planExercise.targetSets,
        repMin: slot.planExercise.repMin,
        repMax: slot.planExercise.repMax,
        restSeconds: 90,
        prefilledSets: hint.prefilledSets,
      ),
    );
  }

  final activeSessionId = await db.workoutDao.startSession(
    planId: planId,
    planDayId: firstDay.day.id,
    dayLabel: firstDay.day.label,
    environmentUsed: TrainingEnvironment.gym,
    startedAt: timestamp,
    exercises: inputs,
  );
  final activeDetail = (await db.workoutDao.getSessionDetail(activeSessionId))!;
  final firstEx = activeDetail.exercises.first;
  return (
    planId: planId,
    activeSessionId: activeSessionId,
    firstSetId: firstEx.sets[0].id,
    secondSetId: firstEx.sets[1].id,
    firstSessionExerciseId: firstEx.sessionExercise.id,
  );
}

Widget _buildTestApp({
  required AppDatabase db,
  required FakeRestNotificationService notifications,
  required FakeWakelockService wakelock,
  required int sessionId,
  required DateTime Function() clock,
}) {
  final router = GoRouter(
    initialLocation: '/workout/$sessionId',
    routes: <RouteBase>[
      GoRoute(
        path: '/workout/:sessionId',
        builder: (BuildContext context, GoRouterState state) {
          final id = int.parse(state.pathParameters['sessionId']!);
          return WorkoutScreen(sessionId: id);
        },
      ),
      GoRoute(
        path: '/today',
        builder: (BuildContext context, GoRouterState state) =>
            const Scaffold(body: Center(child: Text('Today Destination'))),
      ),
    ],
  );

  return ProviderScope(
    overrides: [
      appDatabaseProvider.overrideWithValue(db),
      catalogSyncProvider.overrideWith((Ref ref) async {}),
      restNotificationServiceProvider.overrideWithValue(notifications),
      wakelockServiceProvider.overrideWithValue(wakelock),
      workoutClockProvider.overrideWithValue(clock),
    ],
    child: MaterialApp.router(
      theme: AppTheme.light(),
      routerConfig: router,
    ),
  );
}

void main() {
  late AppDatabase db;
  late FakeRestNotificationService notifications;
  late FakeWakelockService wakelock;
  late DateTime fakeNow;

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    final rawCatalog = await File('assets/data/exercises.json').readAsString();
    await ExerciseSeeder.seedFromJsonString(db, rawCatalog);
    notifications = FakeRestNotificationService();
    wakelock = FakeWakelockService();
    fakeNow = DateTime(2026, 12, 30, 12, 0);
  });

  tearDown(() async {
    await db.close();
  });

  testWidgets(
    'renders progression hint & pre-filled sets from prior completed session',
    (WidgetTester tester) async {
      final seeded = await _seedProfilePlanAndSessions(db, now: fakeNow);

      await tester.pumpWidget(
        _buildTestApp(
          db: db,
          notifications: notifications,
          wakelock: wakelock,
          sessionId: seeded.activeSessionId,
          clock: () => fakeNow,
        ),
      );

      await _pumpUntilFound(
        tester,
        find.byKey(Key('progression_hint_${seeded.firstSessionExerciseId}')),
      );
      await tester.pump();

      // Permission requested lazily once, wakelock enabled for active session.
      expect(notifications.permissionCalls, 1);
      expect(wakelock.isEnabled, isTrue);

      // Double-progression hint suggests +2.5 kg (62.5 kg) after hitting repMax.
      expect(find.textContaining('Hit top reps last time'), findsOneWidget);
      expect(find.textContaining('+2.5 kg'), findsOneWidget);
      expect(find.textContaining('62.5 kg'), findsOneWidget);

      // Pre-filled weight field displays 62.5 in metric.
      final weightField = tester.widget<TextField>(
        find.byKey(Key('set_weight_${seeded.firstSetId}')),
      );
      expect(weightField.controller?.text, '62.5');

      // Form cues expand on tap.
      final cuesToggle =
          find.byKey(Key('toggle_cues_${seeded.firstSessionExerciseId}'));
      expect(find.text('Form cues'), findsWidgets);
      await tester.tap(cuesToggle);
      await tester.pump();
      expect(find.text('Hide form cues'), findsOneWidget);

      await _unmount(tester);
    },
  );

  testWidgets(
    'checking off a set persists to Drift, starts rest timer, schedules '
    'notification, adjusts -15s/+15s, skips, and fires expiry alert',
    (WidgetTester tester) async {
      final seeded = await _seedProfilePlanAndSessions(db, now: fakeNow);

      await tester.pumpWidget(
        _buildTestApp(
          db: db,
          notifications: notifications,
          wakelock: wakelock,
          sessionId: seeded.activeSessionId,
          clock: () => fakeNow,
        ),
      );

      await _pumpUntilFound(
        tester,
        find.byKey(Key('set_complete_${seeded.firstSetId}')),
      );

      // Check off set 1.
      await tester.tap(find.byKey(Key('set_complete_${seeded.firstSetId}')));
      await _pumpUntilFound(
        tester,
        find.byKey(const Key('rest_timer_countdown')),
      );

      // Persisted immediately in Drift.
      var detail = (await db.workoutDao.getSessionDetail(seeded.activeSessionId))!;
      expect(detail.exercises.first.sets.first.isCompleted, isTrue);
      final initialEndMs = detail.session.restEndEpochMs!;
      expect(
        initialEndMs,
        fakeNow.millisecondsSinceEpoch + 90 * 1000,
      );
      expect(find.text('01:30'), findsOneWidget);
      expect(notifications.scheduledCalls, hasLength(1));
      expect(notifications.scheduledCalls.last.sessionId, seeded.activeSessionId);

      // +15s button extends rest_end_epoch_ms and reschedules.
      await tester.tap(find.byKey(const Key('rest_timer_plus_15')));
      await tester.pump(const Duration(milliseconds: 100));
      detail = (await db.workoutDao.getSessionDetail(seeded.activeSessionId))!;
      expect(detail.session.restEndEpochMs, initialEndMs + 15000);
      expect(find.text('01:45'), findsOneWidget);
      expect(notifications.scheduledCalls, hasLength(2));

      // -15s button reduces rest_end_epoch_ms and reschedules.
      await tester.tap(find.byKey(const Key('rest_timer_minus_15')));
      await tester.pump(const Duration(milliseconds: 100));
      detail = (await db.workoutDao.getSessionDetail(seeded.activeSessionId))!;
      expect(detail.session.restEndEpochMs, initialEndMs);
      expect(find.text('01:30'), findsOneWidget);
      expect(notifications.scheduledCalls, hasLength(3));

      // Skip clears rest_end_epoch_ms and cancels notification.
      await tester.tap(find.byKey(const Key('rest_timer_skip')));
      await tester.pump(const Duration(milliseconds: 100));
      detail = (await db.workoutDao.getSessionDetail(seeded.activeSessionId))!;
      expect(detail.session.restEndEpochMs, isNull);
      expect(find.byKey(const Key('rest_timer_countdown')), findsNothing);
      expect(notifications.cancelCalls, 1);

      // Check off set 2 and let countdown expire to verify in-app SnackBar.
      await tester.tap(find.byKey(Key('set_complete_${seeded.secondSetId}')));
      await _pumpUntilFound(
        tester,
        find.byKey(const Key('rest_timer_countdown')),
      );
      fakeNow = fakeNow.add(const Duration(seconds: 91));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(milliseconds: 200));

      expect(
        find.text('Rest finished — time for your next set!'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('rest_timer_countdown')), findsNothing);

      await _unmount(tester);
    },
  );

  testWidgets(
    'recreating widget tree resumes persisted in_progress session with checked '
    'sets and remaining rest timer intact',
    (WidgetTester tester) async {
      final seeded = await _seedProfilePlanAndSessions(db, now: fakeNow);

      await tester.pumpWidget(
        _buildTestApp(
          db: db,
          notifications: notifications,
          wakelock: wakelock,
          sessionId: seeded.activeSessionId,
          clock: () => fakeNow,
        ),
      );
      await _pumpUntilFound(
        tester,
        find.byKey(Key('set_complete_${seeded.firstSetId}')),
      );

      await tester.tap(find.byKey(Key('set_complete_${seeded.firstSetId}')));
      await _pumpUntilFound(
        tester,
        find.byKey(const Key('rest_timer_countdown')),
      );

      // Simulate OS kill / full widget tree tear-down.
      await _unmount(tester);

      // Advance time by 30 seconds and reopen the same session.
      fakeNow = fakeNow.add(const Duration(seconds: 30));
      await tester.pumpWidget(
        _buildTestApp(
          db: db,
          notifications: notifications,
          wakelock: wakelock,
          sessionId: seeded.activeSessionId,
          clock: () => fakeNow,
        ),
      );

      await _pumpUntilFound(
        tester,
        find.byKey(const Key('rest_timer_countdown')),
      );
      expect(find.text('01:00'), findsOneWidget);
      expect(find.text('1 / 6 sets done'), findsOneWidget);

      await _unmount(tester);
    },
  );

  testWidgets(
    'swap exercise updates session_exercises only without mutating plan_exercises',
    (WidgetTester tester) async {
      final seeded = await _seedProfilePlanAndSessions(db, now: fakeNow);
      final planBefore = (await db.planDao.getActivePlan())!;
      final originalPlanExId = planBefore.days.first.exercises.first.exercise.id;

      await tester.pumpWidget(
        _buildTestApp(
          db: db,
          notifications: notifications,
          wakelock: wakelock,
          sessionId: seeded.activeSessionId,
          clock: () => fakeNow,
        ),
      );
      await _pumpUntilFound(
        tester,
        find.byKey(Key('swap_exercise_${seeded.firstSessionExerciseId}')),
      );

      try {
        await tester.tap(
          find.byKey(Key('swap_exercise_${seeded.firstSessionExerciseId}')),
        );
        await tester.pumpAndSettle();

        final candidates = find.byType(ListTile);
        expect(candidates, findsWidgets);
        await tester.tap(candidates.first);
        await tester.pumpAndSettle();

        final detailAfter =
            (await db.workoutDao.getSessionDetail(seeded.activeSessionId))!;
        final swappedId = detailAfter.exercises.first.exercise.id;
        expect(swappedId, isNot(originalPlanExId));

        // Plan template remains completely unchanged.
        final planAfter = (await db.planDao.getActivePlan())!;
        expect(
          planAfter.days.first.exercises.first.exercise.id,
          originalPlanExId,
        );
      } finally {
        await _unmount(tester);
      }
    },
  );

  testWidgets(
    'finishing workout marks session completed, advances next_day_index, '
    'disables wakelock, cancels notification, and navigates to /today',
    (WidgetTester tester) async {
      final seeded = await _seedProfilePlanAndSessions(db, now: fakeNow);

      await tester.pumpWidget(
        _buildTestApp(
          db: db,
          notifications: notifications,
          wakelock: wakelock,
          sessionId: seeded.activeSessionId,
          clock: () => fakeNow,
        ),
      );
      await _pumpUntilFound(
        tester,
        find.byKey(Key('set_complete_${seeded.firstSetId}')),
      );

      // Complete a set to start rest timer & verify Finish cancels it.
      await tester.tap(find.byKey(Key('set_complete_${seeded.firstSetId}')));
      await _pumpUntilFound(
        tester,
        find.byKey(const Key('rest_timer_countdown')),
      );

      await tester.tap(find.byKey(const Key('workout_finish_button')));
      await _pumpUntilFound(
        tester,
        find.byKey(const Key('finish_summary_done_button')),
      );

      expect(find.text('Workout Complete'), findsOneWidget);
      await tester.tap(find.byKey(const Key('finish_summary_done_button')));
      await tester.pumpAndSettle();

      expect(find.text('Today Destination'), findsOneWidget);

      final finished =
          (await db.workoutDao.getSessionDetail(seeded.activeSessionId))!;
      expect(finished.session.status, SessionStatus.completed);
      expect(finished.session.restEndEpochMs, isNull);

      final plan = (await db.planDao.getActivePlan())!;
      expect(plan.plan.nextDayIndex, 1);

      expect(wakelock.disableCalls, greaterThanOrEqualTo(1));
      expect(wakelock.isEnabled, isFalse);
      expect(notifications.cancelCalls, greaterThanOrEqualTo(1));

      await _unmount(tester);
    },
  );

  testWidgets(
    'discarding workout with confirmation marks discarded without advancing '
    'next_day_index and releases wakelock',
    (WidgetTester tester) async {
      final seeded = await _seedProfilePlanAndSessions(db, now: fakeNow);

      await tester.pumpWidget(
        _buildTestApp(
          db: db,
          notifications: notifications,
          wakelock: wakelock,
          sessionId: seeded.activeSessionId,
          clock: () => fakeNow,
        ),
      );
      await _pumpUntilFound(
        tester,
        find.byKey(const Key('workout_discard_button')),
      );

      await tester.tap(find.byKey(const Key('workout_discard_button')));
      await tester.pumpAndSettle();
      expect(find.text('Discard workout?'), findsOneWidget);

      await tester.tap(find.byKey(const Key('confirm_discard_button')));
      await tester.pumpAndSettle();

      expect(find.text('Today Destination'), findsOneWidget);

      final discarded =
          (await db.workoutDao.getSessionDetail(seeded.activeSessionId))!;
      expect(discarded.session.status, SessionStatus.discarded);

      final plan = (await db.planDao.getActivePlan())!;
      expect(plan.plan.nextDayIndex, 0);
      expect(wakelock.disableCalls, greaterThanOrEqualTo(1));
      expect(wakelock.isEnabled, isFalse);
      expect(notifications.cancelCalls, greaterThanOrEqualTo(1));

      await _unmount(tester);
    },
  );
}
