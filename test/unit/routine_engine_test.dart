import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sudo_lift/core/domain/models/enums.dart';
import 'package:sudo_lift/core/domain/models/exercise_item.dart';
import 'package:sudo_lift/core/domain/models/generated_plan.dart';
import 'package:sudo_lift/features/plan/routine_engine.dart';

void main() {
  late ExerciseCatalog catalog;
  late Map<String, ExerciseItem> byId;

  setUpAll(() {
    final jsonString = File('assets/data/exercises.json').readAsStringSync();
    final decoded = jsonDecode(jsonString) as Map<String, dynamic>;
    catalog = ExerciseCatalog.fromJson(decoded);
    byId = <String, ExerciseItem>{
      for (final exercise in catalog.exercises) exercise.id: exercise,
    };
  });

  final equipmentProfiles = <String, Set<EquipmentTag>>{
    'gym_full': kDefaultGymEquipment.toSet(),
    'gym_minimal': <EquipmentTag>{EquipmentTag.barbell, EquipmentTag.bench},
    'home_dumbbells': <EquipmentTag>{
      EquipmentTag.dumbbells,
      EquipmentTag.bodyweight,
    },
    'home_bands_pullup': <EquipmentTag>{
      EquipmentTag.resistanceBands,
      EquipmentTag.pullupBar,
    },
    'home_bodyweight_only': <EquipmentTag>{},
  };

  group('RoutineEngine matrix (days 2..6 x 5 equipment profiles)', () {
    for (var days = 2; days <= 6; days++) {
      for (final entry in equipmentProfiles.entries) {
        final profileName = entry.key;
        final equipment = entry.value;
        final environment = profileName.startsWith('gym')
            ? TrainingEnvironment.gym
            : TrainingEnvironment.home;

        test('days=$days profile=$profileName produces valid complete plan', () {
          final plan = RoutineEngine.generatePlan(
            daysPerWeek: days,
            environment: environment,
            availableEquipment: equipment,
            catalog: catalog.exercises,
          );

          expect(plan.daysPerWeek, days);
          expect(plan.environment, environment);

          if (days == 2) {
            expect(plan.splitType, SplitType.fullBody);
            expect(plan.days.map((d) => d.label), <String>[
              'Full Body A',
              'Full Body B',
            ]);
          } else if (days == 3) {
            expect(plan.splitType, SplitType.fullBody);
            expect(plan.days.map((d) => d.label), <String>[
              'Full Body A',
              'Full Body B',
              'Full Body C',
            ]);
          } else if (days == 4) {
            expect(plan.splitType, SplitType.upperLower);
            expect(plan.days.map((d) => d.label), <String>[
              'Upper A',
              'Lower A',
              'Upper B',
              'Lower B',
            ]);
          } else {
            expect(plan.splitType, SplitType.ppl);
            expect(plan.days.map((d) => d.label), <String>[
              'Push',
              'Pull',
              'Legs',
            ]);
          }

          final effective = <EquipmentTag>{
            ...equipment,
            EquipmentTag.bodyweight,
          };

          for (var i = 0; i < plan.days.length; i++) {
            final day = plan.days[i];
            expect(day.dayIndex, i);
            expect(day.exercises, isNotEmpty);

            final seenIds = <String>{};
            for (var j = 0; j < day.exercises.length; j++) {
              final slot = day.exercises[j];
              expect(slot.sortOrder, j);
              expect(slot.targetSets, RoutineEngine.kDefaultTargetSets);

              final exercise = byId[slot.exerciseId];
              expect(exercise, isNotNull);
              expect(exercise!.movementPattern, slot.movementPattern);
              expect(
                exercise.requiredEquipment.every(effective.contains),
                isTrue,
                reason: '${exercise.id} requires ${exercise.requiredEquipment}, '
                    'available: $effective',
              );
              expect(
                seenIds.add(slot.exerciseId),
                isTrue,
                reason: 'Duplicate ${slot.exerciseId} in ${day.label}',
              );
            }
          }

          // Deterministic regardless of catalog ordering
          final reversedPlan = RoutineEngine.generatePlan(
            daysPerWeek: days,
            environment: environment,
            availableEquipment: equipment,
            catalog: catalog.exercises.reversed.toList(),
          );
          expect(reversedPlan, plan);
        });
      }
    }
  });

  group('RoutineEngine validation and variety', () {
    test('throws ArgumentError for daysPerWeek outside 2..6', () {
      for (final invalid in <int>[-1, 0, 1, 7, 10]) {
        expect(
          () => RoutineEngine.generatePlan(
            daysPerWeek: invalid,
            environment: TrainingEnvironment.gym,
            availableEquipment: kDefaultGymEquipment.toSet(),
            catalog: catalog.exercises,
          ),
          throwsArgumentError,
        );
      }
    });

    test('varies exercises across Full Body A/B/C on full gym profile', () {
      final plan = RoutineEngine.generatePlan(
        daysPerWeek: 3,
        environment: TrainingEnvironment.gym,
        availableEquipment: kDefaultGymEquipment.toSet(),
        catalog: catalog.exercises,
      );

      final dayAKnee = plan.days[0].exercises
          .firstWhere((e) => e.movementPattern == MovementPattern.kneeDominant)
          .exerciseId;
      final dayBKnee = plan.days[1].exercises
          .firstWhere((e) => e.movementPattern == MovementPattern.kneeDominant)
          .exerciseId;
      final dayCKnee = plan.days[2].exercises
          .firstWhere((e) => e.movementPattern == MovementPattern.kneeDominant)
          .exerciseId;

      expect(<String>{dayAKnee, dayBKnee, dayCKnee}.length, 3);
    });
  });

  group('RoutineEngine.resolveDayForEquipment', () {
    test('keeps compatible exercises and substitutes only incompatible ones', () {
      final gymPlan = RoutineEngine.generatePlan(
        daysPerWeek: 4,
        environment: TrainingEnvironment.gym,
        availableEquipment: kDefaultGymEquipment.toSet(),
        catalog: catalog.exercises,
      );
      final lowerA = gymPlan.days[1]; // Lower A: knee, hinge, knee, hinge, core

      final resolved = RoutineEngine.resolveDayForEquipment(
        planDay: lowerA,
        availableEquipment: <EquipmentTag>{
          EquipmentTag.dumbbells,
          EquipmentTag.bodyweight,
        },
        catalog: catalog.exercises,
      );

      expect(resolved.length, lowerA.exercises.length);
      final seenIds = <String>{};
      for (final slot in resolved) {
        final original = byId[slot.originalExerciseId]!;
        final wasOriginallyCompatible = RoutineEngine.isCompatible(
          original,
          const <EquipmentTag>{EquipmentTag.dumbbells, EquipmentTag.bodyweight},
        );
        expect(slot.wasSubstituted, !wasOriginallyCompatible);
        expect(
          slot.resolvedExercise.movementPattern,
          slot.movementPattern,
        );
        expect(
          RoutineEngine.isCompatible(
            slot.resolvedExercise,
            const <EquipmentTag>{
              EquipmentTag.dumbbells,
              EquipmentTag.bodyweight,
            },
          ),
          isTrue,
        );
        if (wasOriginallyCompatible) {
          expect(slot.resolvedExercise.id, slot.originalExerciseId);
        }
        expect(seenIds.add(slot.resolvedExercise.id), isTrue);
      }
    });

    test('reserves compatible later slot so earlier substitution avoids collision', () {
      const customDay = GeneratedPlanDay(
        dayIndex: 0,
        label: 'Custom',
        exercises: <GeneratedPlanExercise>[
          GeneratedPlanExercise(
            sortOrder: 0,
            movementPattern: MovementPattern.kneeDominant,
            exerciseId: 'barbell_back_squat', // incompatible with dumbbells only
            exerciseName: 'Barbell Back Squat',
            targetSets: 3,
            repMin: 6,
            repMax: 8,
            restSeconds: 150,
          ),
          GeneratedPlanExercise(
            sortOrder: 1,
            movementPattern: MovementPattern.kneeDominant,
            exerciseId: 'db_goblet_squat', // compatible with dumbbells only!
            exerciseName: 'Dumbbell Goblet Squat',
            targetSets: 3,
            repMin: 10,
            repMax: 12,
            restSeconds: 120,
          ),
        ],
      );

      final resolved = RoutineEngine.resolveDayForEquipment(
        planDay: customDay,
        availableEquipment: <EquipmentTag>{EquipmentTag.dumbbells},
        catalog: catalog.exercises,
      );

      expect(resolved[1].wasSubstituted, isFalse);
      expect(resolved[1].resolvedExercise.id, 'db_goblet_squat');
      expect(resolved[0].wasSubstituted, isTrue);
      expect(resolved[0].resolvedExercise.id, isNot('db_goblet_squat'));
      expect(
        resolved[0].resolvedExercise.movementPattern,
        MovementPattern.kneeDominant,
      );
    });
  });

  group('RoutineEngine.listSwapCandidates', () {
    test('filters by pattern, excludes current exercise, respects equipment, and sorts by priority', () {
      final candidates = RoutineEngine.listSwapCandidates(
        movementPattern: MovementPattern.horizontalPush,
        currentExerciseId: 'barbell_bench_press',
        availableEquipment: kDefaultGymEquipment.toSet(),
        catalog: catalog.exercises,
      );

      expect(candidates, isNotEmpty);
      expect(
        candidates.every((e) => e.id != 'barbell_bench_press'),
        isTrue,
      );
      expect(
        candidates.every(
          (e) => e.movementPattern == MovementPattern.horizontalPush,
        ),
        isTrue,
      );
      expect(
        candidates.every(
          (e) => RoutineEngine.isCompatible(e, kDefaultGymEquipment.toSet()),
        ),
        isTrue,
      );

      for (var i = 1; i < candidates.length; i++) {
        final prev = candidates[i - 1];
        final curr = candidates[i];
        expect(prev.priority >= curr.priority, isTrue);
        if (prev.priority == curr.priority) {
          expect(prev.id.compareTo(curr.id) <= 0, isTrue);
        }
      }
    });

    test('returns only bodyweight alternatives when equipment is empty', () {
      final candidates = RoutineEngine.listSwapCandidates(
        movementPattern: MovementPattern.horizontalPush,
        currentExerciseId: 'push_up',
        availableEquipment: const <EquipmentTag>{},
        catalog: catalog.exercises,
      );

      expect(candidates, isNotEmpty);
      expect(
        candidates.every(
          (e) =>
              e.requiredEquipment.length == 1 &&
              e.requiredEquipment.first == EquipmentTag.bodyweight,
        ),
        isTrue,
      );
    });

    test('includes active custom exercises and excludes archived ones', () {
      const activeCustom = ExerciseItem(
        id: 'custom_svend_press',
        name: 'Svend Press',
        movementPattern: MovementPattern.horizontalPush,
        primaryMuscle: 'Chest',
        requiredEquipment: <EquipmentTag>[EquipmentTag.dumbbells],
        priority: 50,
        isCompound: false,
        isBodyweight: false,
        defaultRepMin: 10,
        defaultRepMax: 15,
        defaultRestSeconds: 60,
        cues: 'Squeeze plates together.',
        isCustom: true,
        isArchived: false,
      );
      const archivedCustom = ExerciseItem(
        id: 'custom_archived_press',
        name: 'Archived Press',
        movementPattern: MovementPattern.horizontalPush,
        primaryMuscle: 'Chest',
        requiredEquipment: <EquipmentTag>[EquipmentTag.dumbbells],
        priority: 999,
        isCompound: true,
        isBodyweight: false,
        defaultRepMin: 8,
        defaultRepMax: 12,
        defaultRestSeconds: 90,
        cues: 'Do not pick.',
        isCustom: true,
        isArchived: true,
      );

      final augmented = <ExerciseItem>[
        ...catalog.exercises,
        activeCustom,
        archivedCustom,
      ];

      final candidates = RoutineEngine.listSwapCandidates(
        movementPattern: MovementPattern.horizontalPush,
        currentExerciseId: 'barbell_bench_press',
        availableEquipment: <EquipmentTag>{EquipmentTag.dumbbells},
        catalog: augmented,
      );
      final candidateIds = candidates.map((e) => e.id).toSet();
      expect(candidateIds.contains(activeCustom.id), isTrue);
      expect(candidateIds.contains(archivedCustom.id), isFalse);

      final plan = RoutineEngine.generatePlan(
        daysPerWeek: 3,
        environment: TrainingEnvironment.home,
        availableEquipment: <EquipmentTag>{EquipmentTag.dumbbells},
        catalog: augmented,
      );
      final allPlanIds = plan.days
          .expand((d) => d.exercises)
          .map((e) => e.exerciseId)
          .toSet();
      expect(allPlanIds.contains(archivedCustom.id), isFalse);
    });
  });
}
