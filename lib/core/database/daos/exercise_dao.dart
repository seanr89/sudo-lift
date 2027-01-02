import 'package:drift/drift.dart';

import '../../domain/models/enums.dart';
import '../../domain/models/exercise_item.dart';
import '../app_database.dart';
import '../tables.dart';

part 'exercise_dao.g.dart';

@DriftAccessor(
  tables: <Type>[
    Exercises,
    PlanExercises,
    SessionExercises,
    LoggedSets,
  ],
)
class ExerciseDao extends DatabaseAccessor<AppDatabase>
    with _$ExerciseDaoMixin {
  ExerciseDao(super.db);

  static ExerciseItem rowToItem(Exercise row) {
    return ExerciseItem(
      id: row.id,
      name: row.name,
      movementPattern: row.movementPattern,
      primaryMuscle: row.primaryMuscle,
      requiredEquipment: List<EquipmentTag>.unmodifiable(
        decodeEquipmentTags(row.requiredEquipmentJson),
      ),
      priority: row.priority,
      isCompound: row.isCompound,
      isBodyweight: row.isBodyweight,
      defaultRepMin: row.defaultRepMin,
      defaultRepMax: row.defaultRepMax,
      defaultRestSeconds: row.defaultRestSeconds,
      cues: row.cues,
      isCustom: row.isCustom,
      isArchived: row.isArchived,
    );
  }

  static ExercisesCompanion itemToCompanion(ExerciseItem item) {
    return ExercisesCompanion.insert(
      id: item.id,
      name: item.name,
      movementPattern: item.movementPattern,
      primaryMuscle: item.primaryMuscle,
      requiredEquipmentJson: encodeEquipmentTags(item.requiredEquipment),
      priority: item.priority,
      isCompound: item.isCompound,
      isBodyweight: item.isBodyweight,
      defaultRepMin: item.defaultRepMin,
      defaultRepMax: item.defaultRepMax,
      defaultRestSeconds: item.defaultRestSeconds,
      cues: item.cues,
      isCustom: Value<bool>(item.isCustom),
      isArchived: Value<bool>(item.isArchived),
    );
  }

  Stream<List<ExerciseItem>> watchAllExercises({bool includeArchived = false}) {
    final query = select(exercises)
      ..orderBy(<OrderingTerm Function($ExercisesTable)>[
        ($ExercisesTable t) => OrderingTerm.desc(t.priority),
        ($ExercisesTable t) => OrderingTerm.asc(t.name),
      ]);
    if (!includeArchived) {
      query.where(($ExercisesTable t) => t.isArchived.equals(false));
    }
    return query.watch().map(
          (List<Exercise> rows) => rows.map(rowToItem).toList(growable: false),
        );
  }

  Future<List<ExerciseItem>> getAllExercises({
    bool includeArchived = false,
  }) async {
    final query = select(exercises)
      ..orderBy(<OrderingTerm Function($ExercisesTable)>[
        ($ExercisesTable t) => OrderingTerm.desc(t.priority),
        ($ExercisesTable t) => OrderingTerm.asc(t.name),
      ]);
    if (!includeArchived) {
      query.where(($ExercisesTable t) => t.isArchived.equals(false));
    }
    final rows = await query.get();
    return rows.map(rowToItem).toList(growable: false);
  }

  Future<ExerciseItem?> getExerciseById(String id) async {
    final row = await (select(exercises)
          ..where(($ExercisesTable t) => t.id.equals(id)))
        .getSingleOrNull();
    return row == null ? null : rowToItem(row);
  }

  Stream<ExerciseItem?> watchExerciseById(String id) {
    final query = select(exercises)
      ..where(($ExercisesTable t) => t.id.equals(id));
    return query.watchSingleOrNull().map(
          (Exercise? row) => row == null ? null : rowToItem(row),
        );
  }

  Future<List<ExerciseItem>> getExercisesByPattern(
    MovementPattern pattern, {
    bool includeArchived = false,
  }) async {
    final query = select(exercises)
      ..where(($ExercisesTable t) {
        final matchesPattern = t.movementPattern.equalsValue(pattern);
        if (includeArchived) return matchesPattern;
        return matchesPattern & t.isArchived.equals(false);
      })
      ..orderBy(<OrderingTerm Function($ExercisesTable)>[
        ($ExercisesTable t) => OrderingTerm.desc(t.priority),
        ($ExercisesTable t) => OrderingTerm.asc(t.name),
      ]);
    final rows = await query.get();
    return rows.map(rowToItem).toList(growable: false);
  }

  Stream<List<ExerciseItem>> watchExercisesByPattern(
    MovementPattern pattern, {
    bool includeArchived = false,
  }) {
    final query = select(exercises)
      ..where(($ExercisesTable t) {
        final matchesPattern = t.movementPattern.equalsValue(pattern);
        if (includeArchived) return matchesPattern;
        return matchesPattern & t.isArchived.equals(false);
      })
      ..orderBy(<OrderingTerm Function($ExercisesTable)>[
        ($ExercisesTable t) => OrderingTerm.desc(t.priority),
        ($ExercisesTable t) => OrderingTerm.asc(t.name),
      ]);
    return query.watch().map(
          (List<Exercise> rows) => rows.map(rowToItem).toList(growable: false),
        );
  }

  Future<List<ExerciseItem>> getCustomExercises({
    bool includeArchived = true,
  }) async {
    final query = select(exercises)
      ..where(($ExercisesTable t) {
        final customOnly = t.isCustom.equals(true);
        if (includeArchived) return customOnly;
        return customOnly & t.isArchived.equals(false);
      })
      ..orderBy(<OrderingTerm Function($ExercisesTable)>[
        ($ExercisesTable t) => OrderingTerm.asc(t.id),
      ]);
    final rows = await query.get();
    return rows.map(rowToItem).toList(growable: false);
  }

  Future<Set<String>> getCustomExerciseIds() async {
    final query = selectOnly(exercises)
      ..addColumns(<Expression<Object>>[exercises.id])
      ..where(exercises.isCustom.equals(true));
    final rows = await query.get();
    return rows.map((TypedResult r) => r.read(exercises.id)!).toSet();
  }

  Future<void> insertCustomExercise(ExerciseItem item) async {
    await into(exercises).insert(
      itemToCompanion(item.copyWith(isCustom: true)),
    );
  }

  Future<void> updateCustomExercise(ExerciseItem item) async {
    await (update(exercises)
          ..where(
            ($ExercisesTable t) =>
                t.id.equals(item.id) & t.isCustom.equals(true),
          ))
        .write(
      ExercisesCompanion(
        name: Value<String>(item.name),
        movementPattern: Value<MovementPattern>(item.movementPattern),
        primaryMuscle: Value<String>(item.primaryMuscle),
        requiredEquipmentJson: Value<String>(
          encodeEquipmentTags(item.requiredEquipment),
        ),
        priority: Value<int>(item.priority),
        isCompound: Value<bool>(item.isCompound),
        isBodyweight: Value<bool>(item.isBodyweight),
        defaultRepMin: Value<int>(item.defaultRepMin),
        defaultRepMax: Value<int>(item.defaultRepMax),
        defaultRestSeconds: Value<int>(item.defaultRestSeconds),
        cues: Value<String>(item.cues),
        isArchived: Value<bool>(item.isArchived),
      ),
    );
  }

  Future<bool> isExerciseReferenced(String id) async {
    final inPlan = await (select(planExercises)
          ..where(($PlanExercisesTable t) => t.exerciseId.equals(id))
          ..limit(1))
        .getSingleOrNull();
    if (inPlan != null) return true;

    final inSession = await (select(sessionExercises)
          ..where(($SessionExercisesTable t) => t.exerciseId.equals(id))
          ..limit(1))
        .getSingleOrNull();
    if (inSession != null) return true;

    final inSets = await (select(loggedSets)
          ..where(($LoggedSetsTable t) => t.exerciseId.equals(id))
          ..limit(1))
        .getSingleOrNull();
    return inSets != null;
  }

  Future<void> setCustomExerciseArchived(
    String id, {
    required bool archived,
  }) async {
    await (update(exercises)
          ..where(
            ($ExercisesTable t) => t.id.equals(id) & t.isCustom.equals(true),
          ))
        .write(ExercisesCompanion(isArchived: Value<bool>(archived)));
  }

  /// Soft-archives [id] if referenced by any plan, session, or logged set;
  /// otherwise hard-deletes it. Returns `true` if hard-deleted, `false` if
  /// archived.
  Future<bool> deleteOrArchiveCustomExercise(String id) {
    return transaction(() async {
      final referenced = await isExerciseReferenced(id);
      if (referenced) {
        await setCustomExerciseArchived(id, archived: true);
        return false;
      }
      await (delete(exercises)
            ..where(
              ($ExercisesTable t) => t.id.equals(id) & t.isCustom.equals(true),
            ))
          .go();
      return true;
    });
  }

  Future<Set<String>> getKnownExerciseIds() async {
    final query = selectOnly(exercises)
      ..addColumns(<Expression<Object>>[exercises.id]);
    final rows = await query.get();
    return rows.map((TypedResult r) => r.read(exercises.id)!).toSet();
  }

  Future<void> upsertCatalogBatch(List<ExerciseItem> items) async {
    if (items.isEmpty) return;
    await transaction(() async {
      final customIds = await getCustomExerciseIds();
      final catalogItems = items
          .where((ExerciseItem item) => !customIds.contains(item.id))
          .map(
            (ExerciseItem item) => itemToCompanion(
              item.copyWith(isCustom: false, isArchived: false),
            ),
          )
          .toList(growable: false);
      if (catalogItems.isEmpty) return;
      await batch((Batch b) {
        b.insertAllOnConflictUpdate(exercises, catalogItems);
      });
    });
  }
}
