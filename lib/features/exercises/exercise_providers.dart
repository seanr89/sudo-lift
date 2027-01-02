import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/domain/models/enums.dart';
import '../../core/domain/models/exercise_item.dart';
import '../../core/providers/core_providers.dart';

/// Streams all exercises including archived custom exercises (for library
/// management).
final allExercisesIncludingArchivedProvider =
    StreamProvider<List<ExerciseItem>>((Ref ref) {
  return ref
      .watch(exerciseDaoProvider)
      .watchAllExercises(includeArchived: true);
});

/// Streams a single exercise (including archived) by ID.
final exerciseByIdProvider =
    StreamProvider.family<ExerciseItem?, String>((Ref ref, String id) {
  return ref.watch(exerciseDaoProvider).watchExerciseById(id);
});

/// Actions for creating, updating, archiving, restoring, and deleting custom
/// exercises.
final exerciseActionsProvider = Provider<ExerciseActions>((Ref ref) {
  return ExerciseActions(ref);
});

final class ExerciseActions {
  const ExerciseActions(this._ref);

  final Ref _ref;

  static const int kDefaultCustomPriority = 50;

  /// Creates and persists a new custom exercise with `isCustom = true`.
  Future<ExerciseItem> createCustomExercise({
    required String name,
    required MovementPattern movementPattern,
    required String primaryMuscle,
    required List<EquipmentTag> requiredEquipment,
    required bool isCompound,
    required bool isBodyweight,
    required int defaultRepMin,
    required int defaultRepMax,
    required int defaultRestSeconds,
    required String cues,
    int priority = kDefaultCustomPriority,
  }) async {
    final trimmedName = name.trim();
    final trimmedMuscle = primaryMuscle.trim();
    final trimmedCues = cues.trim();
    final id = _generateCustomId(trimmedName);

    final item = ExerciseItem(
      id: id,
      name: trimmedName,
      movementPattern: movementPattern,
      primaryMuscle: trimmedMuscle,
      requiredEquipment: List<EquipmentTag>.unmodifiable(requiredEquipment),
      priority: priority,
      isCompound: isCompound,
      isBodyweight: isBodyweight,
      defaultRepMin: defaultRepMin,
      defaultRepMax: defaultRepMax,
      defaultRestSeconds: defaultRestSeconds,
      cues: trimmedCues,
      isCustom: true,
      isArchived: false,
    );

    await _ref.read(exerciseDaoProvider).insertCustomExercise(item);
    return item;
  }

  /// Updates an existing custom exercise.
  Future<void> updateCustomExercise(ExerciseItem item) async {
    await _ref.read(exerciseDaoProvider).updateCustomExercise(
          item.copyWith(isCustom: true),
        );
  }

  /// Soft-archives [id] if referenced by any plan, session, or logged set;
  /// otherwise hard-deletes it. Returns `true` if deleted, `false` if
  /// archived.
  Future<bool> deleteOrArchiveCustomExercise(String id) {
    return _ref.read(exerciseDaoProvider).deleteOrArchiveCustomExercise(id);
  }

  /// Restores an archived custom exercise so it appears in active lists and
  /// swap sheets again.
  Future<void> unarchiveCustomExercise(String id) {
    return _ref
        .read(exerciseDaoProvider)
        .setCustomExerciseArchived(id, archived: false);
  }

  static String _generateCustomId(String name) {
    final slug = name
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    final safeSlug = slug.isEmpty ? 'exercise' : slug;
    return 'custom_${safeSlug}_${DateTime.now().millisecondsSinceEpoch}';
  }
}
