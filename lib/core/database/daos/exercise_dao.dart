import 'package:drift/drift.dart';

import '../../domain/models/enums.dart';
import '../../domain/models/exercise_item.dart';
import '../app_database.dart';
import '../tables.dart';

part 'exercise_dao.g.dart';

@DriftAccessor(tables: <Type>[Exercises])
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
    );
  }

  Stream<List<ExerciseItem>> watchAllExercises() {
    final query = select(exercises)
      ..orderBy(<OrderingTerm Function($ExercisesTable)>[
        ($ExercisesTable t) => OrderingTerm.desc(t.priority),
        ($ExercisesTable t) => OrderingTerm.asc(t.name),
      ]);
    return query.watch().map(
          (List<Exercise> rows) => rows.map(rowToItem).toList(growable: false),
        );
  }

  Future<List<ExerciseItem>> getAllExercises() async {
    final query = select(exercises)
      ..orderBy(<OrderingTerm Function($ExercisesTable)>[
        ($ExercisesTable t) => OrderingTerm.desc(t.priority),
        ($ExercisesTable t) => OrderingTerm.asc(t.name),
      ]);
    final rows = await query.get();
    return rows.map(rowToItem).toList(growable: false);
  }

  Future<ExerciseItem?> getExerciseById(String id) async {
    final row = await (select(exercises)
          ..where(($ExercisesTable t) => t.id.equals(id)))
        .getSingleOrNull();
    return row == null ? null : rowToItem(row);
  }

  Future<List<ExerciseItem>> getExercisesByPattern(
    MovementPattern pattern,
  ) async {
    final query = select(exercises)
      ..where(($ExercisesTable t) => t.movementPattern.equalsValue(pattern))
      ..orderBy(<OrderingTerm Function($ExercisesTable)>[
        ($ExercisesTable t) => OrderingTerm.desc(t.priority),
        ($ExercisesTable t) => OrderingTerm.asc(t.name),
      ]);
    final rows = await query.get();
    return rows.map(rowToItem).toList(growable: false);
  }

  Stream<List<ExerciseItem>> watchExercisesByPattern(MovementPattern pattern) {
    final query = select(exercises)
      ..where(($ExercisesTable t) => t.movementPattern.equalsValue(pattern))
      ..orderBy(<OrderingTerm Function($ExercisesTable)>[
        ($ExercisesTable t) => OrderingTerm.desc(t.priority),
        ($ExercisesTable t) => OrderingTerm.asc(t.name),
      ]);
    return query.watch().map(
          (List<Exercise> rows) => rows.map(rowToItem).toList(growable: false),
        );
  }

  Future<Set<String>> getKnownExerciseIds() async {
    final query = selectOnly(exercises)..addColumns(<Expression<Object>>[exercises.id]);
    final rows = await query.get();
    return rows.map((TypedResult r) => r.read(exercises.id)!).toSet();
  }

  Future<void> upsertCatalogBatch(List<ExerciseItem> items) async {
    if (items.isEmpty) return;
    await transaction(() async {
      await batch((Batch b) {
        b.insertAllOnConflictUpdate(
          exercises,
          items.map(itemToCompanion).toList(growable: false),
        );
      });
    });
  }
}
