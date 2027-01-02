import 'package:drift/drift.dart';

import '../app_database.dart';
import '../tables.dart';

part 'nutrition_dao.g.dart';

final class DailyNutritionTotals {
  const DailyNutritionTotals({
    required this.calories,
    required this.proteinG,
    required this.entryCount,
  });

  static const DailyNutritionTotals zero = DailyNutritionTotals(
    calories: 0,
    proteinG: 0,
    entryCount: 0,
  );

  final int calories;
  final int proteinG;
  final int entryCount;
}

final class QuickRepeatItem {
  const QuickRepeatItem({
    required this.label,
    required this.calories,
    required this.proteinG,
    required this.lastUsedAt,
  });

  final String label;
  final int calories;
  final int proteinG;
  final DateTime lastUsedAt;
}

@DriftAccessor(tables: <Type>[CalorieEntries])
class NutritionDao extends DatabaseAccessor<AppDatabase>
    with _$NutritionDaoMixin {
  NutritionDao(super.db);

  Stream<List<CalorieEntry>> watchEntriesForDate(String dateIso) {
    return (select(calorieEntries)
          ..where(($CalorieEntriesTable t) => t.dateIso.equals(dateIso))
          ..orderBy(<OrderingTerm Function($CalorieEntriesTable)>[
            ($CalorieEntriesTable t) => OrderingTerm.desc(t.createdAt),
            ($CalorieEntriesTable t) => OrderingTerm.desc(t.id),
          ]))
        .watch();
  }

  Future<List<CalorieEntry>> getEntriesForDate(String dateIso) {
    return (select(calorieEntries)
          ..where(($CalorieEntriesTable t) => t.dateIso.equals(dateIso))
          ..orderBy(<OrderingTerm Function($CalorieEntriesTable)>[
            ($CalorieEntriesTable t) => OrderingTerm.desc(t.createdAt),
            ($CalorieEntriesTable t) => OrderingTerm.desc(t.id),
          ]))
        .get();
  }

  Stream<DailyNutritionTotals> watchDailyTotals(String dateIso) {
    return watchEntriesForDate(dateIso).map(_sumEntries);
  }

  Future<DailyNutritionTotals> getDailyTotals(String dateIso) async {
    final entries = await getEntriesForDate(dateIso);
    return _sumEntries(entries);
  }

  Future<int> addEntry({
    required String dateIso,
    required String label,
    required int calories,
    required int proteinG,
    DateTime? createdAt,
  }) {
    return into(calorieEntries).insert(
      CalorieEntriesCompanion.insert(
        dateIso: dateIso,
        label: label,
        calories: calories,
        proteinG: proteinG,
        createdAt: createdAt ?? DateTime.now(),
      ),
    );
  }

  Future<bool> updateEntry({
    required int id,
    String? dateIso,
    String? label,
    int? calories,
    int? proteinG,
  }) async {
    final affected = await (update(calorieEntries)
          ..where(($CalorieEntriesTable t) => t.id.equals(id)))
        .write(
      CalorieEntriesCompanion(
        dateIso: dateIso == null
            ? const Value<String>.absent()
            : Value<String>(dateIso),
        label:
            label == null ? const Value<String>.absent() : Value<String>(label),
        calories: calories == null
            ? const Value<int>.absent()
            : Value<int>(calories),
        proteinG: proteinG == null
            ? const Value<int>.absent()
            : Value<int>(proteinG),
      ),
    );
    return affected > 0;
  }

  Future<int> deleteEntry(int id) {
    return (delete(calorieEntries)
          ..where(($CalorieEntriesTable t) => t.id.equals(id)))
        .go();
  }

  Future<int> deleteEntriesForDate(String dateIso) {
    return (delete(calorieEntries)
          ..where(($CalorieEntriesTable t) => t.dateIso.equals(dateIso)))
        .go();
  }

  Stream<List<CalorieEntry>> watchAllEntries() {
    return (select(calorieEntries)
          ..orderBy(<OrderingTerm Function($CalorieEntriesTable)>[
            ($CalorieEntriesTable t) => OrderingTerm.desc(t.dateIso),
            ($CalorieEntriesTable t) => OrderingTerm.desc(t.createdAt),
            ($CalorieEntriesTable t) => OrderingTerm.desc(t.id),
          ]))
        .watch();
  }

  Stream<List<QuickRepeatItem>> watchQuickRepeatItems({int limit = 8}) {
    return customSelect(
      'SELECT label, calories, protein_g, '
      'MAX(created_at) AS last_used_at, MAX(id) AS last_id '
      'FROM calorie_entries '
      'GROUP BY label, calories, protein_g '
      'ORDER BY last_used_at DESC, last_id DESC '
      'LIMIT ?',
      variables: <Variable<Object>>[Variable.withInt(limit)],
      readsFrom: <ResultSetImplementation<Table, dynamic>>{calorieEntries},
    ).watch().map(_mapQuickRepeatRows);
  }

  Future<List<QuickRepeatItem>> getQuickRepeatItems({int limit = 8}) async {
    final rows = await customSelect(
      'SELECT label, calories, protein_g, '
      'MAX(created_at) AS last_used_at, MAX(id) AS last_id '
      'FROM calorie_entries '
      'GROUP BY label, calories, protein_g '
      'ORDER BY last_used_at DESC, last_id DESC '
      'LIMIT ?',
      variables: <Variable<Object>>[Variable.withInt(limit)],
      readsFrom: <ResultSetImplementation<Table, dynamic>>{calorieEntries},
    ).get();
    return _mapQuickRepeatRows(rows);
  }

  static List<QuickRepeatItem> _mapQuickRepeatRows(List<QueryRow> rows) {
    return rows
        .map(
          (QueryRow row) => QuickRepeatItem(
            label: row.read<String>('label'),
            calories: row.read<int>('calories'),
            proteinG: row.read<int>('protein_g'),
            lastUsedAt: DateTime.fromMillisecondsSinceEpoch(
              row.read<int>('last_used_at'),
            ),
          ),
        )
        .toList(growable: false);
  }

  static DailyNutritionTotals _sumEntries(List<CalorieEntry> entries) {
    if (entries.isEmpty) return DailyNutritionTotals.zero;
    var calories = 0;
    var protein = 0;
    for (final entry in entries) {
      calories += entry.calories;
      protein += entry.proteinG;
    }
    return DailyNutritionTotals(
      calories: calories,
      proteinG: protein,
      entryCount: entries.length,
    );
  }
}
