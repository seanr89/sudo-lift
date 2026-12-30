import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/app_database.dart';
import '../../core/database/daos/workout_dao.dart';
import '../../core/database/tables.dart';
import '../../core/domain/models/enums.dart';
import '../../core/domain/models/exercise_item.dart';
import '../../core/domain/models/progression_hint.dart';
import '../../core/platform/rest_notification_service.dart';
import '../../core/platform/wakelock_service.dart';
import '../../core/providers/core_providers.dart';
import 'progression_engine.dart';

/// Clock source used by [ActiveSessionController] for rest-timer math.
///
/// Overridable in tests for deterministic countdown checks.
final workoutClockProvider = Provider<DateTime Function()>(
  (Ref ref) => DateTime.now,
);

/// Summary returned when a workout session finishes cleanly.
final class CompletedWorkoutSummary {
  const CompletedWorkoutSummary({
    required this.sessionId,
    required this.dayLabel,
    required this.environmentUsed,
    required this.completedSets,
    required this.totalSets,
    required this.totalVolumeKg,
  });

  final int sessionId;
  final String dayLabel;
  final TrainingEnvironment environmentUsed;
  final int completedSets;
  final int totalSets;
  final double totalVolumeKg;
}

/// Reactive state for an active workout session screen.
final class ActiveSessionState {
  const ActiveSessionState({
    this.isLoading = true,
    this.error,
    this.sessionDetail,
    this.unitSystem = UnitSystem.metric,
    this.availableEquipment = const <EquipmentTag>{},
    this.progressionHints = const <int, ProgressionHint>{},
    this.restRemainingSeconds = 0,
    this.restTotalSeconds = 0,
    this.restFinishedAlertCount = 0,
    this.restFinishedMessage,
    this.isActionPending = false,
  });

  static const Object _unset = Object();

  final bool isLoading;
  final Object? error;
  final HydratedWorkoutSession? sessionDetail;
  final UnitSystem unitSystem;
  final Set<EquipmentTag> availableEquipment;

  /// Keyed by `session_exercises.id`.
  final Map<int, ProgressionHint> progressionHints;

  final int restRemainingSeconds;
  final int restTotalSeconds;

  /// Monotonically incremented each time an active rest timer reaches `00:00`.
  final int restFinishedAlertCount;
  final String? restFinishedMessage;

  final bool isActionPending;

  bool get hasSession => sessionDetail != null;

  bool get isRestTimerActive =>
      (sessionDetail?.session.restEndEpochMs != null) &&
      restRemainingSeconds > 0;

  double get restProgress {
    if (!isRestTimerActive || restTotalSeconds <= 0) return 0.0;
    return (restRemainingSeconds / restTotalSeconds).clamp(0.0, 1.0);
  }

  int get totalSets {
    final detail = sessionDetail;
    if (detail == null) return 0;
    var count = 0;
    for (final item in detail.exercises) {
      count += item.sets.length;
    }
    return count;
  }

  int get completedSets {
    final detail = sessionDetail;
    if (detail == null) return 0;
    var count = 0;
    for (final item in detail.exercises) {
      for (final s in item.sets) {
        if (s.isCompleted) count++;
      }
    }
    return count;
  }

  double get totalVolumeKg {
    final detail = sessionDetail;
    if (detail == null) return 0.0;
    var volume = 0.0;
    for (final item in detail.exercises) {
      for (final s in item.sets) {
        if (s.isCompleted) {
          volume += s.weightKg * s.reps;
        }
      }
    }
    return volume;
  }

  ActiveSessionState copyWith({
    bool? isLoading,
    Object? error = _unset,
    Object? sessionDetail = _unset,
    UnitSystem? unitSystem,
    Set<EquipmentTag>? availableEquipment,
    Map<int, ProgressionHint>? progressionHints,
    int? restRemainingSeconds,
    int? restTotalSeconds,
    int? restFinishedAlertCount,
    Object? restFinishedMessage = _unset,
    bool? isActionPending,
  }) {
    return ActiveSessionState(
      isLoading: isLoading ?? this.isLoading,
      error: identical(error, _unset) ? this.error : error,
      sessionDetail: identical(sessionDetail, _unset)
          ? this.sessionDetail
          : sessionDetail as HydratedWorkoutSession?,
      unitSystem: unitSystem ?? this.unitSystem,
      availableEquipment: availableEquipment ?? this.availableEquipment,
      progressionHints: progressionHints ?? this.progressionHints,
      restRemainingSeconds: restRemainingSeconds ?? this.restRemainingSeconds,
      restTotalSeconds: restTotalSeconds ?? this.restTotalSeconds,
      restFinishedAlertCount:
          restFinishedAlertCount ?? this.restFinishedAlertCount,
      restFinishedMessage: identical(restFinishedMessage, _unset)
          ? this.restFinishedMessage
          : restFinishedMessage as String?,
      isActionPending: isActionPending ?? this.isActionPending,
    );
  }
}

/// Riverpod 3 family controller managing an active workout session by ID.
final activeSessionControllerProvider = NotifierProvider.family<
    ActiveSessionController, ActiveSessionState, int>(
  ActiveSessionController.new,
);

/// Manages live workout state, immediate Drift writes, progression hints,
/// wakelock, rest notifications, and the timestamp-driven rest timer.
final class ActiveSessionController extends Notifier<ActiveSessionState> {
  ActiveSessionController(this.sessionId);

  final int sessionId;

  Timer? _restTicker;
  StreamSubscription<HydratedWorkoutSession?>? _sessionSubscription;
  bool _disposed = false;
  bool _permissionRequested = false;
  bool _finishingOrDiscarding = false;
  bool? _lastWakelockEnabled;
  int? _armedRestEndEpochMs;
  int _restTotalSeconds = 0;

  /// Cache of previous completed sets keyed by `exercise_id`.
  final Map<String, List<LoggedSetSnapshot>> _historyCache =
      <String, List<LoggedSetSnapshot>>{};
  final Set<String> _historyInFlight = <String>{};

  late WorkoutDao _workoutDao;
  late RestNotificationService _notificationService;
  late WakelockService _wakelockService;
  late DateTime Function() _now;

  @override
  ActiveSessionState build() {
    _workoutDao = ref.watch(workoutDaoProvider);
    _notificationService = ref.watch(restNotificationServiceProvider);
    _wakelockService = ref.watch(wakelockServiceProvider);
    _now = ref.watch(workoutClockProvider);

    _disposed = false;
    _finishingOrDiscarding = false;
    _lastWakelockEnabled = null;

    final profileAsync = ref.watch(activeProfileProvider);
    final profile = profileAsync.value;
    final unitSystem = profile?.unitSystem ?? UnitSystem.metric;

    // Keep wakelock synced with profile preference while session is active.
    ref.listen<AsyncValue<UserProfile?>>(
      activeProfileProvider,
      (AsyncValue<UserProfile?>? previous, AsyncValue<UserProfile?> next) {
        if (_disposed || _finishingOrDiscarding) return;
        final updatedProfile = next.value;
        if (updatedProfile == null) return;
        final equipment = _equipmentForEnvironment(
          updatedProfile,
          state.sessionDetail?.session.environmentUsed,
        );
        final unitChanged = updatedProfile.unitSystem != state.unitSystem;
        state = state.copyWith(
          unitSystem: updatedProfile.unitSystem,
          availableEquipment: equipment,
        );
        if (unitChanged) {
          _recomputeHintsFromCache();
        }
        _syncWakelock(updatedProfile.wakelockEnabled);
      },
    );

    _requestNotificationPermissionOnce();
    _subscribeToSession();

    final wakelockService = _wakelockService;
    ref.onDispose(() {
      _disposed = true;
      _stopRestTicker();
      final sub = _sessionSubscription;
      _sessionSubscription = null;
      if (sub != null) {
        unawaited(sub.cancel());
      }
      if (_lastWakelockEnabled == true) {
        unawaited(wakelockService.disable());
      }
    });

    final initialEquipment = _equipmentForEnvironment(profile, null);
    return ActiveSessionState(
      isLoading: true,
      unitSystem: unitSystem,
      availableEquipment: initialEquipment,
    );
  }

  void _subscribeToSession() {
    _sessionSubscription = _workoutDao.watchSessionDetail(sessionId).listen(
      (HydratedWorkoutSession? detail) {
        if (_disposed) return;

        final profile = ref.read(activeProfileProvider).value;
        final unitSystem = profile?.unitSystem ?? state.unitSystem;
        final equipment = _equipmentForEnvironment(
          profile,
          detail?.session.environmentUsed,
        );

        state = state.copyWith(
          isLoading: false,
          error: null,
          sessionDetail: detail,
          unitSystem: unitSystem,
          availableEquipment: equipment,
        );

        if (detail != null) {
          if (detail.session.status == SessionStatus.inProgress &&
              !_finishingOrDiscarding) {
            _syncWakelock(profile?.wakelockEnabled ?? true);
          } else if (detail.session.status != SessionStatus.inProgress) {
            _disableWakelockIfNeeded();
          }

          _syncRestTimerFromPersistedEpoch(detail);
          _ensureProgressionHints(detail, unitSystem);
        } else {
          _stopRestTicker();
          _armedRestEndEpochMs = null;
          _disableWakelockIfNeeded();
        }
      },
      onError: (Object error, StackTrace stackTrace) {
        if (_disposed) return;
        state = state.copyWith(
          isLoading: false,
          error: error,
        );
      },
    );
  }

  void _requestNotificationPermissionOnce() {
    if (_permissionRequested) return;
    _permissionRequested = true;
    unawaited(
      _notificationService.requestPermissionIfNeeded().then<void>(
        (_) {},
        onError: (Object _) {},
      ),
    );
  }

  void _syncWakelock(bool shouldEnable) {
    if (_disposed || _finishingOrDiscarding) return;
    if (_lastWakelockEnabled == shouldEnable) return;
    _lastWakelockEnabled = shouldEnable;
    unawaited(
      _wakelockService.setEnabled(shouldEnable).then<void>(
        (_) {},
        onError: (Object _) {},
      ),
    );
  }

  void _disableWakelockIfNeeded() {
    if (_lastWakelockEnabled == false) return;
    _lastWakelockEnabled = false;
    unawaited(
      _wakelockService.disable().then<void>(
        (_) {},
        onError: (Object _) {},
      ),
    );
  }

  Set<EquipmentTag> _equipmentForEnvironment(
    UserProfile? profile,
    TrainingEnvironment? environment,
  ) {
    if (profile == null) return const <EquipmentTag>{EquipmentTag.bodyweight};
    final targetEnv = environment ?? profile.activeEnvironment;
    final rawJson = switch (targetEnv) {
      TrainingEnvironment.gym => profile.gymEquipmentJson,
      TrainingEnvironment.home => profile.homeEquipmentJson,
    };
    try {
      return <EquipmentTag>{
        ...decodeEquipmentTags(rawJson),
        EquipmentTag.bodyweight,
      };
    } catch (_) {
      return const <EquipmentTag>{EquipmentTag.bodyweight};
    }
  }

  Future<void> _ensureProgressionHints(
    HydratedWorkoutSession detail,
    UnitSystem unitSystem,
  ) async {
    final missingIds = <String>{};
    for (final item in detail.exercises) {
      final exId = item.exercise.id;
      if (!_historyCache.containsKey(exId) && !_historyInFlight.contains(exId)) {
        missingIds.add(exId);
      }
    }

    if (missingIds.isNotEmpty) {
      _historyInFlight.addAll(missingIds);
      for (final exId in missingIds) {
        try {
          final history = await _workoutDao.getLastCompletedSets(exId);
          _historyCache[exId] = history;
        } catch (_) {
          _historyCache[exId] = const <LoggedSetSnapshot>[];
        } finally {
          _historyInFlight.remove(exId);
        }
      }
    }

    if (_disposed) return;
    _recomputeHintsFromCache(overrideDetail: detail, overrideUnit: unitSystem);
  }

  void _recomputeHintsFromCache({
    HydratedWorkoutSession? overrideDetail,
    UnitSystem? overrideUnit,
  }) {
    final detail = overrideDetail ?? state.sessionDetail;
    if (detail == null) return;
    final unitSystem = overrideUnit ?? state.unitSystem;

    final hints = <int, ProgressionHint>{};
    for (final item in detail.exercises) {
      final se = item.sessionExercise;
      final history = _historyCache[item.exercise.id];
      if (history == null) continue;
      hints[se.id] = ProgressionEngine.calculate(
        exercise: item.exercise,
        targetSets: se.targetSets,
        repMin: se.repMin,
        repMax: se.repMax,
        lastCompletedSets: history,
        unitSystem: unitSystem,
      );
    }

    state = state.copyWith(progressionHints: Map<int, ProgressionHint>.unmodifiable(hints));
  }

  void _syncRestTimerFromPersistedEpoch(HydratedWorkoutSession detail) {
    final restEndEpochMs = detail.session.restEndEpochMs;
    if (restEndEpochMs == null ||
        detail.session.status != SessionStatus.inProgress) {
      _stopRestTicker();
      _armedRestEndEpochMs = null;
      _restTotalSeconds = 0;
      if (state.restRemainingSeconds != 0 || state.restTotalSeconds != 0) {
        state = state.copyWith(restRemainingSeconds: 0, restTotalSeconds: 0);
      }
      return;
    }

    final nowMs = _now().millisecondsSinceEpoch;
    final remainingSeconds = _remainingSecondsFor(restEndEpochMs, nowMs);

    if (remainingSeconds <= 0) {
      // If we were actively counting down to this exact timestamp, fire the
      // alert. Otherwise, it was already expired when the screen opened.
      if (_armedRestEndEpochMs == restEndEpochMs) {
        _handleRestTimerExpired();
      } else {
        _stopRestTicker();
        _restTotalSeconds = 0;
        if (state.restRemainingSeconds != 0 || state.restTotalSeconds != 0) {
          state = state.copyWith(restRemainingSeconds: 0, restTotalSeconds: 0);
        }
      }
      return;
    }

    if (_armedRestEndEpochMs != restEndEpochMs) {
      _armedRestEndEpochMs = restEndEpochMs;
      if (_restTotalSeconds < remainingSeconds) {
        _restTotalSeconds = remainingSeconds;
      }
    }

    state = state.copyWith(
      restRemainingSeconds: remainingSeconds,
      restTotalSeconds: math.max(_restTotalSeconds, remainingSeconds),
    );
    _ensureRestTickerRunning();
  }

  void _ensureRestTickerRunning() {
    if (_restTicker != null) return;
    _restTicker = Timer.periodic(
      const Duration(seconds: 1),
      (_) => _onRestTick(),
    );
  }

  void _stopRestTicker() {
    _restTicker?.cancel();
    _restTicker = null;
  }

  void _onRestTick() {
    if (_disposed) {
      _stopRestTicker();
      return;
    }

    final restEndEpochMs =
        _armedRestEndEpochMs ?? state.sessionDetail?.session.restEndEpochMs;
    if (restEndEpochMs == null) {
      _stopRestTicker();
      return;
    }

    final nowMs = _now().millisecondsSinceEpoch;
    final remainingSeconds = _remainingSecondsFor(restEndEpochMs, nowMs);

    if (remainingSeconds <= 0) {
      _handleRestTimerExpired();
      return;
    }

    if (remainingSeconds != state.restRemainingSeconds) {
      state = state.copyWith(
        restRemainingSeconds: remainingSeconds,
        restTotalSeconds: math.max(_restTotalSeconds, remainingSeconds),
      );
    }
  }

  void _handleRestTimerExpired() {
    _stopRestTicker();
    _armedRestEndEpochMs = null;
    _restTotalSeconds = 0;

    state = state.copyWith(
      restRemainingSeconds: 0,
      restTotalSeconds: 0,
      restFinishedAlertCount: state.restFinishedAlertCount + 1,
      restFinishedMessage: 'Rest finished — time for your next set!',
    );

    unawaited(
      _workoutDao
          .updateRestEndEpochMs(sessionId: sessionId, restEndEpochMs: null)
          .then<void>((_) {}, onError: (Object _) {}),
    );
  }

  static int _remainingSecondsFor(int restEndEpochMs, int nowMs) {
    final diffMs = restEndEpochMs - nowMs;
    if (diffMs <= 0) return 0;
    return (diffMs / 1000).ceil();
  }

  /// Persists edited weight and/or reps for a single set row immediately.
  Future<void> updateSetValues(
    int setId, {
    double? weightKg,
    int? reps,
  }) async {
    if (weightKg == null && reps == null) return;
    await _workoutDao.updateLoggedSet(
      setId: setId,
      weightKg: weightKg,
      reps: reps,
    );
  }

  /// Toggles completion state for [setRow]. When marking completed, persists
  /// `rest_end_epoch_ms` and schedules a rest-finished notification.
  Future<void> toggleSetCompleted(LoggedSet setRow, int restSeconds) async {
    final nextCompleted = !setRow.isCompleted;
    await _workoutDao.updateLoggedSet(
      setId: setRow.id,
      isCompleted: nextCompleted,
      completedAt: nextCompleted ? _now() : null,
      clearCompletedAt: !nextCompleted,
    );

    if (nextCompleted && restSeconds > 0) {
      final endTime = _now().add(Duration(seconds: restSeconds));
      final endMs = endTime.millisecondsSinceEpoch;
      _restTotalSeconds = restSeconds;
      _armedRestEndEpochMs = endMs;

      state = state.copyWith(
        restRemainingSeconds: restSeconds,
        restTotalSeconds: restSeconds,
      );
      _ensureRestTickerRunning();

      await _workoutDao.updateRestEndEpochMs(
        sessionId: sessionId,
        restEndEpochMs: endMs,
      );
      await _notificationService.scheduleRestFinished(
        sessionId: sessionId,
        endTime: endTime,
        title: 'Rest Finished',
        body: 'Time for your next set.',
      );
    }
  }

  /// Adjusts the active rest timer by [delta] (e.g. `-15s` / `+15s`).
  ///
  /// Cancels the timer if the adjusted end time is at or before now.
  Future<void> adjustRestTimer(Duration delta) async {
    final currentEndMs =
        state.sessionDetail?.session.restEndEpochMs ?? _armedRestEndEpochMs;
    if (currentEndMs == null) return;

    final nowMs = _now().millisecondsSinceEpoch;
    final newEndMs = currentEndMs + delta.inMilliseconds;
    final remainingSeconds = _remainingSecondsFor(newEndMs, nowMs);

    if (remainingSeconds <= 0) {
      await skipRestTimer();
      return;
    }

    _armedRestEndEpochMs = newEndMs;
    _restTotalSeconds = math.max(_restTotalSeconds, remainingSeconds);
    state = state.copyWith(
      restRemainingSeconds: remainingSeconds,
      restTotalSeconds: _restTotalSeconds,
    );
    _ensureRestTickerRunning();

    await _workoutDao.updateRestEndEpochMs(
      sessionId: sessionId,
      restEndEpochMs: newEndMs,
    );
    await _notificationService.scheduleRestFinished(
      sessionId: sessionId,
      endTime: DateTime.fromMillisecondsSinceEpoch(newEndMs),
      title: 'Rest Finished',
      body: 'Time for your next set.',
    );
  }

  /// Clears the active rest timer and cancels any scheduled notification.
  Future<void> skipRestTimer() async {
    _stopRestTicker();
    _armedRestEndEpochMs = null;
    _restTotalSeconds = 0;

    state = state.copyWith(
      restRemainingSeconds: 0,
      restTotalSeconds: 0,
    );

    await _workoutDao.updateRestEndEpochMs(
      sessionId: sessionId,
      restEndEpochMs: null,
    );
    await _notificationService.cancelRestNotification();
  }

  /// Swaps an exercise slot inside this session only without mutating
  /// `plan_exercises`.
  Future<void> swapSessionExercise(
    int sessionExerciseId,
    ExerciseItem replacement,
  ) async {
    final detail = state.sessionDetail;
    if (detail == null) return;

    SessionExerciseWithSets? slot;
    for (final item in detail.exercises) {
      if (item.sessionExercise.id == sessionExerciseId) {
        slot = item;
        break;
      }
    }
    if (slot == null) return;

    final history = await _workoutDao.getLastCompletedSets(replacement.id);
    _historyCache[replacement.id] = history;

    final hint = ProgressionEngine.calculate(
      exercise: replacement,
      targetSets: slot.sessionExercise.targetSets,
      repMin: slot.sessionExercise.repMin,
      repMax: slot.sessionExercise.repMax,
      lastCompletedSets: history,
      unitSystem: state.unitSystem,
    );

    await _workoutDao.swapSessionExercise(
      sessionExerciseId: sessionExerciseId,
      newExerciseId: replacement.id,
      resetSets: hint.prefilledSets,
    );

    if (!_disposed) {
      final updatedHints = Map<int, ProgressionHint>.from(state.progressionHints)
        ..[sessionExerciseId] = hint;
      state = state.copyWith(
        progressionHints: Map<int, ProgressionHint>.unmodifiable(updatedHints),
      );
    }
  }

  /// Completes the workout, cancels notifications, disables wakelock, and
  /// advances the active plan rotation.
  Future<CompletedWorkoutSummary> finishWorkout() async {
    _finishingOrDiscarding = true;
    _stopRestTicker();
    _armedRestEndEpochMs = null;
    _restTotalSeconds = 0;

    final detail = state.sessionDetail;
    final summary = CompletedWorkoutSummary(
      sessionId: sessionId,
      dayLabel: detail?.session.dayLabel ?? 'Workout',
      environmentUsed: detail?.session.environmentUsed ?? TrainingEnvironment.gym,
      completedSets: state.completedSets,
      totalSets: state.totalSets,
      totalVolumeKg: state.totalVolumeKg,
    );

    state = state.copyWith(
      isActionPending: true,
      restRemainingSeconds: 0,
      restTotalSeconds: 0,
    );

    await _notificationService.cancelRestNotification();
    await _wakelockService.disable();
    _lastWakelockEnabled = false;
    await _workoutDao.finishSession(sessionId, completedAt: _now());

    return summary;
  }

  /// Discards the active workout, cancels notifications, and disables wakelock.
  Future<void> discardWorkout() async {
    _finishingOrDiscarding = true;
    _stopRestTicker();
    _armedRestEndEpochMs = null;
    _restTotalSeconds = 0;

    state = state.copyWith(
      isActionPending: true,
      restRemainingSeconds: 0,
      restTotalSeconds: 0,
    );

    await _notificationService.cancelRestNotification();
    await _wakelockService.disable();
    _lastWakelockEnabled = false;
    await _workoutDao.discardSession(sessionId);
  }
}
