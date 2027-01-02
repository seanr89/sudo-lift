import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sudo_lift/core/domain/backup_codec.dart';
import 'package:sudo_lift/core/domain/models/backup_payload.dart';

void main() {
  const knownIds = <String>{
    'barbell_back_squat',
    'barbell_bench_press',
    'db_goblet_squat',
  };

  BackupPayload buildValidPayload() {
    return const BackupPayload(
      backupVersion: kBackupVersion,
      app: kBackupAppName,
      exportedAtIso: '2026-12-30T12:00:00.000Z',
      data: BackupData(
        userProfile: BackupUserProfile(
          id: 1,
          age: 30,
          sex: 'male',
          heightCm: 180,
          weightKg: 80.5,
          activityLevel: 'moderately_active',
          goal: 'lean_bulk',
          daysPerWeek: 4,
          activeEnvironment: 'gym',
          gymEquipmentJson: '["barbell","dumbbells","bench"]',
          homeEquipmentJson: '["bodyweight","dumbbells"]',
          unitSystem: 'metric',
          themeMode: 'system',
          wakelockEnabled: true,
          catalogVersion: 1,
          updatedAt: 1798632000000,
        ),
        weightLogs: <BackupWeightLog>[
          BackupWeightLog(
            id: 1,
            weightKg: 80.5,
            recordedAt: 1798632000000,
            note: 'Morning weigh-in',
          ),
        ],
        workoutPlans: <BackupWorkoutPlan>[
          BackupWorkoutPlan(
            id: 10,
            name: 'Upper / Lower (Gym)',
            splitType: 'upper_lower',
            environment: 'gym',
            daysPerWeek: 4,
            nextDayIndex: 1,
            isActive: true,
            createdAt: 1798545600000,
          ),
        ],
        planDays: <BackupPlanDay>[
          BackupPlanDay(id: 100, planId: 10, dayIndex: 0, label: 'Upper A'),
        ],
        planExercises: <BackupPlanExercise>[
          BackupPlanExercise(
            id: 1000,
            planDayId: 100,
            sortOrder: 0,
            movementPattern: 'horizontal_push',
            exerciseId: 'barbell_bench_press',
            targetSets: 3,
            repMin: 6,
            repMax: 8,
            restSeconds: 150,
          ),
        ],
        workoutSessions: <BackupWorkoutSession>[
          BackupWorkoutSession(
            id: 500,
            planId: 10,
            planDayId: 100,
            dayLabel: 'Upper A',
            environmentUsed: 'gym',
            status: 'completed',
            startedAt: 1798545600000,
            completedAt: 1798549200000,
          ),
        ],
        sessionExercises: <BackupSessionExercise>[
          BackupSessionExercise(
            id: 5000,
            sessionId: 500,
            sortOrder: 0,
            movementPattern: 'horizontal_push',
            exerciseId: 'barbell_bench_press',
            targetSets: 3,
            repMin: 6,
            repMax: 8,
            restSeconds: 150,
          ),
        ],
        loggedSets: <BackupLoggedSet>[
          BackupLoggedSet(
            id: 9000,
            sessionId: 500,
            sessionExerciseId: 5000,
            exerciseId: 'barbell_bench_press',
            setNumber: 1,
            weightKg: 80.0,
            reps: 8,
            isCompleted: true,
            completedAt: 1798546000000,
          ),
        ],
        calorieEntries: <BackupCalorieEntry>[
          BackupCalorieEntry(
            id: 700,
            dateIso: '2026-12-30',
            label: 'Chicken & rice',
            calories: 650,
            proteinG: 52,
            createdAt: 1798632000000,
          ),
        ],
      ),
    );
  }

  Uint8List encodeMap(Map<String, dynamic> map) {
    return Uint8List.fromList(utf8.encode(jsonEncode(map)));
  }

  group('BackupCodec round-trip', () {
    test('encodes pretty JSON and decodes back with exact summary', () {
      final original = buildValidPayload();
      final bytes = BackupCodec.encode(original);

      final text = utf8.decode(bytes);
      expect(text, contains('\n  '));

      final result = BackupCodec.decodeAndValidate(
        bytes,
        knownExerciseIds: knownIds,
      );

      expect(result.isValid, isTrue, reason: '${result.errors}');
      expect(result.errors, isEmpty);
      expect(result.payload, original);
      expect(
        result.summary,
        const BackupSummary(
          exportedAtIso: '2026-12-30T12:00:00.000Z',
          workoutSessionCount: 1,
          calorieEntryCount: 1,
          weightLogCount: 1,
          hasProfile: true,
          profileWeightKg: 80.5,
          profileGoal: 'lean_bulk',
        ),
      );
    });

    test('accepts empty backup with null profile', () {
      const empty = BackupPayload(
        backupVersion: kBackupVersion,
        app: kBackupAppName,
        exportedAtIso: '2026-12-30T12:00:00.000Z',
        data: BackupData(
          weightLogs: <BackupWeightLog>[],
          workoutPlans: <BackupWorkoutPlan>[],
          planDays: <BackupPlanDay>[],
          planExercises: <BackupPlanExercise>[],
          workoutSessions: <BackupWorkoutSession>[],
          sessionExercises: <BackupSessionExercise>[],
          loggedSets: <BackupLoggedSet>[],
          calorieEntries: <BackupCalorieEntry>[],
        ),
      );

      final result = BackupCodec.decodeAndValidate(
        BackupCodec.encode(empty),
        knownExerciseIds: knownIds,
      );
      expect(result.isValid, isTrue);
      expect(result.summary!.hasProfile, isFalse);
      expect(result.summary!.workoutSessionCount, 0);
    });
  });

  group('BackupCodec rejection cases', () {
    test('rejects invalid UTF-8 bytes', () {
      final result = BackupCodec.decodeAndValidate(
        Uint8List.fromList(<int>[0xFF, 0xFE, 0xFD]),
        knownExerciseIds: knownIds,
      );
      expect(result.isValid, isFalse);
      expect(result.errors.first, contains('UTF-8'));
    });

    test('rejects malformed JSON syntax and non-object root', () {
      final malformed = BackupCodec.decodeAndValidate(
        Uint8List.fromList(utf8.encode('{bad json')),
        knownExerciseIds: knownIds,
      );
      expect(malformed.isValid, isFalse);
      expect(malformed.errors.first, contains('JSON'));

      final arrayRoot = BackupCodec.decodeAndValidate(
        Uint8List.fromList(utf8.encode('[1, 2, 3]')),
        knownExerciseIds: knownIds,
      );
      expect(arrayRoot.isValid, isFalse);
      expect(arrayRoot.errors.first, contains('object'));
    });

    test('rejects wrong app name and unsupported backup_version', () {
      final map = buildValidPayload().toJson();
      map['app'] = 'other_app';
      map['backup_version'] = 99;

      final result = BackupCodec.decodeAndValidate(
        encodeMap(map),
        knownExerciseIds: knownIds,
      );
      expect(result.isValid, isFalse);
      expect(result.errors.any((e) => e.contains('app')), isTrue);
      expect(result.errors.any((e) => e.contains('backup_version')), isTrue);

      final v0 = buildValidPayload().toJson()..['backup_version'] = 0;
      expect(
        BackupCodec.decodeAndValidate(
          encodeMap(v0),
          knownExerciseIds: knownIds,
        ).isValid,
        isFalse,
      );
    });

    test('rejects invalid exported_at_iso timestamp', () {
      final map = buildValidPayload().toJson()
        ..['exported_at_iso'] = 'not-a-timestamp';
      final result = BackupCodec.decodeAndValidate(
        encodeMap(map),
        knownExerciseIds: knownIds,
      );
      expect(result.isValid, isFalse);
      expect(result.errors.any((e) => e.contains('exported_at_iso')), isTrue);
    });

    test('rejects unknown exercise_id references', () {
      final base = buildValidPayload();
      final bad = base.copyWith(
        data: base.data.copyWith(
          planExercises: <BackupPlanExercise>[
            const BackupPlanExercise(
              id: 1000,
              planDayId: 100,
              sortOrder: 0,
              movementPattern: 'horizontal_push',
              exerciseId: 'nonexistent_lift',
              targetSets: 3,
              repMin: 6,
              repMax: 8,
              restSeconds: 150,
            ),
          ],
        ),
      );

      final result = BackupCodec.decodeAndValidate(
        BackupCodec.encode(bad),
        knownExerciseIds: knownIds,
      );
      expect(result.isValid, isFalse);
      expect(
        result.errors.any((e) => e.contains('nonexistent_lift')),
        isTrue,
      );
    });

    test('rejects invalid enum values and bad equipment JSON', () {
      final map = buildValidPayload().toJson();
      final data = map['data'] as Map<String, dynamic>;
      final profile = data['user_profile'] as Map<String, dynamic>;
      profile['goal'] = 'bulk_forever';
      profile['home_equipment_json'] = '["laser_beam"]';

      final result = BackupCodec.decodeAndValidate(
        encodeMap(map),
        knownExerciseIds: knownIds,
      );
      expect(result.isValid, isFalse);
      expect(result.errors.any((e) => e.contains('user_profile.goal')), isTrue);
      expect(
        result.errors.any((e) => e.contains('laser_beam')),
        isTrue,
      );
    });

    test('rejects broken internal foreign keys and cross-session mismatch', () {
      final base = buildValidPayload();
      final bad = base.copyWith(
        data: base.data.copyWith(
          planDays: <BackupPlanDay>[
            const BackupPlanDay(
              id: 100,
              planId: 999, // missing plan
              dayIndex: 0,
              label: 'Upper A',
            ),
          ],
          workoutSessions: <BackupWorkoutSession>[
            ...base.data.workoutSessions,
            const BackupWorkoutSession(
              id: 501,
              planId: 10,
              planDayId: 100,
              dayLabel: 'Lower A',
              environmentUsed: 'gym',
              status: 'completed',
              startedAt: 1798545600000,
            ),
          ],
          loggedSets: <BackupLoggedSet>[
            const BackupLoggedSet(
              id: 9000,
              sessionId: 501, // mismatch: sessionExercise 5000 belongs to 500!
              sessionExerciseId: 5000,
              exerciseId: 'barbell_bench_press',
              setNumber: 1,
              weightKg: 80.0,
              reps: 8,
              isCompleted: true,
            ),
          ],
        ),
      );

      final result = BackupCodec.decodeAndValidate(
        BackupCodec.encode(bad),
        knownExerciseIds: knownIds,
      );
      expect(result.isValid, isFalse);
      expect(
        result.errors.any((e) => e.contains('plan_days[100].plan_id')),
        isTrue,
      );
      expect(
        result.errors.any((e) => e.contains('owned by session 500')),
        isTrue,
      );
    });

    test('rejects invalid calorie date_iso, duplicate ids, and bad rep ranges', () {
      final base = buildValidPayload();
      final bad = base.copyWith(
        data: base.data.copyWith(
          calorieEntries: const <BackupCalorieEntry>[
            BackupCalorieEntry(
              id: 700,
              dateIso: '30-12-2026',
              label: 'Bad date',
              calories: -10,
              proteinG: 20,
              createdAt: 1798632000000,
            ),
            BackupCalorieEntry(
              id: 700,
              dateIso: '2026-12-30',
              label: 'Dup id',
              calories: 100,
              proteinG: 10,
              createdAt: 1798632000000,
            ),
          ],
          planExercises: const <BackupPlanExercise>[
            BackupPlanExercise(
              id: 1000,
              planDayId: 100,
              sortOrder: 0,
              movementPattern: 'horizontal_push',
              exerciseId: 'barbell_bench_press',
              targetSets: 3,
              repMin: 12,
              repMax: 8,
              restSeconds: 150,
            ),
          ],
        ),
      );

      final result = BackupCodec.decodeAndValidate(
        BackupCodec.encode(bad),
        knownExerciseIds: knownIds,
      );
      expect(result.isValid, isFalse);
      expect(result.errors.any((e) => e.contains('YYYY-MM-DD')), isTrue);
      expect(result.errors.any((e) => e.contains('calories')), isTrue);
      expect(
        result.errors.any((e) => e.contains('Duplicate calorie_entries.id')),
        isTrue,
      );
      expect(result.errors.any((e) => e.contains('rep_max')), isTrue);
    });

    test('validates v3 backup with custom exercises referenced by plan, session, and sets',
        () {
      const customEx = BackupCustomExercise(
        id: 'custom_landmine_press',
        name: 'Landmine Press',
        movementPattern: 'horizontal_push',
        primaryMuscle: 'Chest',
        requiredEquipmentJson: '["barbell"]',
        priority: 50,
        isCompound: true,
        isBodyweight: false,
        defaultRepMin: 8,
        defaultRepMax: 12,
        defaultRestSeconds: 90,
        cues: 'Press up and forward.',
      );

      final base = buildValidPayload();
      final withCustom = base.copyWith(
        data: base.data.copyWith(
          customExercises: const <BackupCustomExercise>[customEx],
          planExercises: const <BackupPlanExercise>[
            BackupPlanExercise(
              id: 1000,
              planDayId: 100,
              sortOrder: 0,
              movementPattern: 'horizontal_push',
              exerciseId: 'custom_landmine_press',
              targetSets: 3,
              repMin: 8,
              repMax: 12,
              restSeconds: 90,
            ),
          ],
          sessionExercises: const <BackupSessionExercise>[
            BackupSessionExercise(
              id: 5000,
              sessionId: 500,
              sortOrder: 0,
              movementPattern: 'horizontal_push',
              exerciseId: 'custom_landmine_press',
              targetSets: 3,
              repMin: 8,
              repMax: 12,
              restSeconds: 90,
            ),
          ],
          loggedSets: const <BackupLoggedSet>[
            BackupLoggedSet(
              id: 9000,
              sessionId: 500,
              sessionExerciseId: 5000,
              exerciseId: 'custom_landmine_press',
              setNumber: 1,
              weightKg: 35.0,
              reps: 10,
              isCompleted: true,
              completedAt: 1798546000000,
            ),
          ],
        ),
      );

      final result = BackupCodec.decodeAndValidate(
        BackupCodec.encode(withCustom),
        knownExerciseIds: knownIds,
      );
      expect(result.isValid, isTrue, reason: '${result.errors}');
      expect(result.summary!.customExerciseCount, 1);
      expect(result.payload!.data.customExercises, hasLength(1));
    });

    test('accepts legacy v2 payload without custom_exercises key', () {
      final map = buildValidPayload().toJson();
      map['backup_version'] = 2;
      (map['data'] as Map<String, dynamic>).remove('custom_exercises');

      final result = BackupCodec.decodeAndValidate(
        encodeMap(map),
        knownExerciseIds: knownIds,
      );
      expect(result.isValid, isTrue, reason: '${result.errors}');
      expect(result.payload!.data.customExercises, isEmpty);
      expect(result.summary!.customExerciseCount, 0);
    });

    test('rejects invalid custom exercise entries', () {
      final bad = buildValidPayload().copyWith(
        data: buildValidPayload().data.copyWith(
          customExercises: const <BackupCustomExercise>[
            BackupCustomExercise(
              id: 'custom_bad',
              name: '',
              movementPattern: 'invalid_pattern',
              primaryMuscle: '',
              requiredEquipmentJson: '["not_equipment"]',
              priority: 50,
              isCompound: true,
              isBodyweight: false,
              defaultRepMin: 12,
              defaultRepMax: 8,
              defaultRestSeconds: -5,
              cues: '',
            ),
            BackupCustomExercise(
              id: 'custom_bad',
              name: 'Dup',
              movementPattern: 'core',
              primaryMuscle: 'Abs',
              requiredEquipmentJson: '["bodyweight"]',
              priority: 50,
              isCompound: false,
              isBodyweight: true,
              defaultRepMin: 10,
              defaultRepMax: 12,
              defaultRestSeconds: 60,
              cues: '',
            ),
          ],
        ),
      );

      final result = BackupCodec.decodeAndValidate(
        BackupCodec.encode(bad),
        knownExerciseIds: knownIds,
      );
      expect(result.isValid, isFalse);
      expect(result.errors.any((e) => e.contains('Duplicate custom_exercises')), isTrue);
      expect(result.errors.any((e) => e.contains('movement_pattern')), isTrue);
      expect(result.errors.any((e) => e.contains('default_rep_max')), isTrue);
      expect(result.errors.any((e) => e.contains('default_rest_seconds')), isTrue);
    });
  });
}
