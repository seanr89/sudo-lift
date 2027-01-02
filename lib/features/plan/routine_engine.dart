import '../../core/domain/models/enums.dart';
import '../../core/domain/models/exercise_item.dart';
import '../../core/domain/models/generated_plan.dart';

/// Deterministic movement-pattern workout split and equipment resolver.
final class RoutineEngine {
  const RoutineEngine._();

  static const int kDefaultTargetSets = 3;

  static const List<MovementPattern> _fullBodyAPatterns = <MovementPattern>[
    MovementPattern.kneeDominant,
    MovementPattern.horizontalPush,
    MovementPattern.horizontalPull,
    MovementPattern.hipHinge,
    MovementPattern.verticalPush,
    MovementPattern.core,
  ];

  static const List<MovementPattern> _fullBodyBPatterns = <MovementPattern>[
    MovementPattern.kneeDominant,
    MovementPattern.horizontalPush,
    MovementPattern.horizontalPull,
    MovementPattern.hipHinge,
    MovementPattern.verticalPull,
    MovementPattern.core,
  ];

  static const List<MovementPattern> _upperPatterns = <MovementPattern>[
    MovementPattern.horizontalPush,
    MovementPattern.horizontalPull,
    MovementPattern.verticalPush,
    MovementPattern.verticalPull,
    MovementPattern.biceps,
    MovementPattern.triceps,
  ];

  static const List<MovementPattern> _lowerPatterns = <MovementPattern>[
    MovementPattern.kneeDominant,
    MovementPattern.hipHinge,
    MovementPattern.kneeDominant,
    MovementPattern.hipHinge,
    MovementPattern.core,
  ];

  static const List<MovementPattern> _pushPatterns = <MovementPattern>[
    MovementPattern.horizontalPush,
    MovementPattern.verticalPush,
    MovementPattern.horizontalPush,
    MovementPattern.triceps,
    MovementPattern.core,
  ];

  static const List<MovementPattern> _pullPatterns = <MovementPattern>[
    MovementPattern.verticalPull,
    MovementPattern.horizontalPull,
    MovementPattern.horizontalPull,
    MovementPattern.biceps,
  ];

  static const List<MovementPattern> _legsPatterns = <MovementPattern>[
    MovementPattern.kneeDominant,
    MovementPattern.hipHinge,
    MovementPattern.kneeDominant,
    MovementPattern.hipHinge,
    MovementPattern.core,
  ];

  /// Returns [availableEquipment] with [EquipmentTag.bodyweight] always added.
  static Set<EquipmentTag> effectiveEquipment(
    Set<EquipmentTag> availableEquipment,
  ) {
    return <EquipmentTag>{...availableEquipment, EquipmentTag.bodyweight};
  }

  /// Whether [exercise] can be performed with [availableEquipment].
  static bool isCompatible(
    ExerciseItem exercise,
    Set<EquipmentTag> availableEquipment,
  ) {
    final effective = effectiveEquipment(availableEquipment);
    return exercise.requiredEquipment.every(effective.contains);
  }

  /// Generates a deterministic weekly workout plan for [daysPerWeek] (`2..6`).
  static GeneratedPlan generatePlan({
    required int daysPerWeek,
    required TrainingEnvironment environment,
    required Set<EquipmentTag> availableEquipment,
    required List<ExerciseItem> catalog,
  }) {
    if (daysPerWeek < 2 || daysPerWeek > 6) {
      throw ArgumentError.value(
        daysPerWeek,
        'daysPerWeek',
        'Must be between 2 and 6',
      );
    }

    final effective = effectiveEquipment(availableEquipment);
    final splitType = _splitTypeForDays(daysPerWeek);
    final templates = _templatesForDays(daysPerWeek);
    final usedInPlan = <String>{};
    final days = <GeneratedPlanDay>[];

    for (var dayIndex = 0; dayIndex < templates.length; dayIndex++) {
      final template = templates[dayIndex];
      final usedInDay = <String>{};
      final exercises = <GeneratedPlanExercise>[];

      for (var sortOrder = 0; sortOrder < template.patterns.length; sortOrder++) {
        final pattern = template.patterns[sortOrder];
        final picked = _pickExercise(
          pattern: pattern,
          effectiveEquipment: effective,
          catalog: catalog,
          usedInDay: usedInDay,
          usedInPlan: usedInPlan,
        );
        usedInDay.add(picked.id);
        usedInPlan.add(picked.id);

        exercises.add(
          GeneratedPlanExercise(
            sortOrder: sortOrder,
            movementPattern: pattern,
            exerciseId: picked.id,
            exerciseName: picked.name,
            targetSets: kDefaultTargetSets,
            repMin: picked.defaultRepMin,
            repMax: picked.defaultRepMax,
            restSeconds: picked.defaultRestSeconds,
          ),
        );
      }

      days.add(
        GeneratedPlanDay(
          dayIndex: dayIndex,
          label: template.label,
          exercises: List<GeneratedPlanExercise>.unmodifiable(exercises),
        ),
      );
    }

    return GeneratedPlan(
      name: '${splitType.label} (${environment.label})',
      splitType: splitType,
      environment: environment,
      daysPerWeek: daysPerWeek,
      days: List<GeneratedPlanDay>.unmodifiable(days),
    );
  }

  /// Resolves a [planDay] against [availableEquipment] for a one-session
  /// override without mutating the saved plan.
  ///
  /// Compatible exercises are kept in place (and reserved first so earlier
  /// substitutions do not steal them). Incompatible exercises are replaced by
  /// the highest-priority compatible exercise sharing the same
  /// [MovementPattern], avoiding duplicates within the day when possible.
  static List<ResolvedExerciseSlot> resolveDayForEquipment({
    required GeneratedPlanDay planDay,
    required Set<EquipmentTag> availableEquipment,
    required List<ExerciseItem> catalog,
  }) {
    final effective = effectiveEquipment(availableEquipment);
    final byId = <String, ExerciseItem>{
      for (final exercise in catalog) exercise.id: exercise,
    };

    final keptByOrder = <int, ExerciseItem>{};
    final usedInDay = <String>{};

    // Reserve kept compatible exercises first so substitutions cannot collide
    // with an exercise that a later slot in the same day legitimately keeps.
    for (final slot in planDay.exercises) {
      final original = byId[slot.exerciseId];
      if (original != null && _isCompatibleWithEffective(original, effective)) {
        keptByOrder[slot.sortOrder] = original;
        usedInDay.add(original.id);
      }
    }

    final resolved = <ResolvedExerciseSlot>[];
    for (final slot in planDay.exercises) {
      final kept = keptByOrder[slot.sortOrder];
      if (kept != null) {
        resolved.add(
          ResolvedExerciseSlot(
            sortOrder: slot.sortOrder,
            movementPattern: slot.movementPattern,
            originalExerciseId: slot.exerciseId,
            resolvedExercise: kept,
            wasSubstituted: false,
          ),
        );
        continue;
      }

      final replacement = _pickExercise(
        pattern: slot.movementPattern,
        effectiveEquipment: effective,
        catalog: catalog,
        usedInDay: usedInDay,
        usedInPlan: const <String>{},
      );
      usedInDay.add(replacement.id);
      resolved.add(
        ResolvedExerciseSlot(
          sortOrder: slot.sortOrder,
          movementPattern: slot.movementPattern,
          originalExerciseId: slot.exerciseId,
          resolvedExercise: replacement,
          wasSubstituted: replacement.id != slot.exerciseId,
        ),
      );
    }

    return List<ResolvedExerciseSlot>.unmodifiable(resolved);
  }

  /// Lists compatible swap alternatives for [movementPattern], excluding
  /// [currentExerciseId], sorted by descending priority then ascending id.
  static List<ExerciseItem> listSwapCandidates({
    required MovementPattern movementPattern,
    required String currentExerciseId,
    required Set<EquipmentTag> availableEquipment,
    required List<ExerciseItem> catalog,
  }) {
    final effective = effectiveEquipment(availableEquipment);
    final candidates = catalog
        .where(
          (exercise) =>
              !exercise.isArchived &&
              exercise.movementPattern == movementPattern &&
              exercise.id != currentExerciseId &&
              _isCompatibleWithEffective(exercise, effective),
        )
        .toList()
      ..sort(_comparePriorityThenId);
    return List<ExerciseItem>.unmodifiable(candidates);
  }

  static SplitType _splitTypeForDays(int daysPerWeek) {
    if (daysPerWeek <= 3) return SplitType.fullBody;
    if (daysPerWeek == 4) return SplitType.upperLower;
    return SplitType.ppl;
  }

  static List<_DayTemplate> _templatesForDays(int daysPerWeek) {
    return switch (daysPerWeek) {
      2 => const <_DayTemplate>[
          _DayTemplate(label: 'Full Body A', patterns: _fullBodyAPatterns),
          _DayTemplate(label: 'Full Body B', patterns: _fullBodyBPatterns),
        ],
      3 => const <_DayTemplate>[
          _DayTemplate(label: 'Full Body A', patterns: _fullBodyAPatterns),
          _DayTemplate(label: 'Full Body B', patterns: _fullBodyBPatterns),
          _DayTemplate(label: 'Full Body C', patterns: _fullBodyAPatterns),
        ],
      4 => const <_DayTemplate>[
          _DayTemplate(label: 'Upper A', patterns: _upperPatterns),
          _DayTemplate(label: 'Lower A', patterns: _lowerPatterns),
          _DayTemplate(label: 'Upper B', patterns: _upperPatterns),
          _DayTemplate(label: 'Lower B', patterns: _lowerPatterns),
        ],
      5 || 6 => const <_DayTemplate>[
          _DayTemplate(label: 'Push', patterns: _pushPatterns),
          _DayTemplate(label: 'Pull', patterns: _pullPatterns),
          _DayTemplate(label: 'Legs', patterns: _legsPatterns),
        ],
      _ => throw ArgumentError.value(
          daysPerWeek,
          'daysPerWeek',
          'Must be between 2 and 6',
        ),
    };
  }

  static ExerciseItem _pickExercise({
    required MovementPattern pattern,
    required Set<EquipmentTag> effectiveEquipment,
    required List<ExerciseItem> catalog,
    required Set<String> usedInDay,
    required Set<String> usedInPlan,
  }) {
    final compatible = catalog
        .where(
          (exercise) =>
              !exercise.isArchived &&
              exercise.movementPattern == pattern &&
              _isCompatibleWithEffective(exercise, effectiveEquipment),
        )
        .toList();

    if (compatible.isEmpty) {
      throw StateError(
        'No compatible exercise found for pattern "${pattern.dbValue}"',
      );
    }

    compatible.sort((ExerciseItem a, ExerciseItem b) {
      final aUsedDay = usedInDay.contains(a.id) ? 1 : 0;
      final bUsedDay = usedInDay.contains(b.id) ? 1 : 0;
      if (aUsedDay != bUsedDay) return aUsedDay.compareTo(bUsedDay);

      final aUsedPlan = usedInPlan.contains(a.id) ? 1 : 0;
      final bUsedPlan = usedInPlan.contains(b.id) ? 1 : 0;
      if (aUsedPlan != bUsedPlan) return aUsedPlan.compareTo(bUsedPlan);

      return _comparePriorityThenId(a, b);
    });

    return compatible.first;
  }

  static bool _isCompatibleWithEffective(
    ExerciseItem exercise,
    Set<EquipmentTag> effectiveEquipment,
  ) {
    return exercise.requiredEquipment.every(effectiveEquipment.contains);
  }

  static int _comparePriorityThenId(ExerciseItem a, ExerciseItem b) {
    final byPriority = b.priority.compareTo(a.priority);
    if (byPriority != 0) return byPriority;
    return a.id.compareTo(b.id);
  }
}

final class _DayTemplate {
  const _DayTemplate({required this.label, required this.patterns});

  final String label;
  final List<MovementPattern> patterns;
}
