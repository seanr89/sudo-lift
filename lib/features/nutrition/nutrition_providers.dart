import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/app_database.dart';
import '../../core/database/daos/nutrition_dao.dart';
import '../../core/domain/models/nutrition_targets.dart';
import '../../core/providers/core_providers.dart';
import 'calorie_calculator.dart';

/// Returns [date] truncated to local midnight (`00:00:00`).
DateTime normalizeLocalDate(DateTime date) {
  return DateTime(date.year, date.month, date.day);
}

/// Formats [date] as a local ISO calendar date string (`YYYY-MM-DD`).
String formatDateIso(DateTime date) {
  final year = date.year.toString().padLeft(4, '0');
  final month = date.month.toString().padLeft(2, '0');
  final day = date.day.toString().padLeft(2, '0');
  return '$year-$month-$day';
}

/// Parses a `YYYY-MM-DD` string into a local midnight [DateTime].
DateTime parseDateIso(String dateIso) {
  final parts = dateIso.split('-');
  if (parts.length != 3) {
    throw FormatException('Invalid ISO date string: $dateIso');
  }
  final year = int.parse(parts[0]);
  final month = int.parse(parts[1]);
  final day = int.parse(parts[2]);
  return DateTime(year, month, day);
}

/// Holds the currently selected local calendar date (normalized to midnight).
class SelectedDateNotifier extends Notifier<DateTime> {
  @override
  DateTime build() => normalizeLocalDate(DateTime.now());

  void setDate(DateTime date) {
    state = normalizeLocalDate(date);
  }

  void previousDay() {
    state = DateTime(state.year, state.month, state.day - 1);
  }

  void nextDay() {
    state = DateTime(state.year, state.month, state.day + 1);
  }

  void goToToday() {
    state = normalizeLocalDate(DateTime.now());
  }
}

final selectedDateProvider =
    NotifierProvider<SelectedDateNotifier, DateTime>(SelectedDateNotifier.new);

final selectedDateIsoProvider = Provider<String>((Ref ref) {
  return formatDateIso(ref.watch(selectedDateProvider));
});

final nutritionEntriesProvider = StreamProvider<List<CalorieEntry>>((Ref ref) {
  final dateIso = ref.watch(selectedDateIsoProvider);
  return ref.watch(nutritionDaoProvider).watchEntriesForDate(dateIso);
});

final nutritionDailyTotalsProvider =
    StreamProvider<DailyNutritionTotals>((Ref ref) {
  final dateIso = ref.watch(selectedDateIsoProvider);
  return ref.watch(nutritionDaoProvider).watchDailyTotals(dateIso);
});

final nutritionTargetsProvider = Provider<NutritionTargets?>((Ref ref) {
  final profile = ref.watch(activeProfileProvider).value;
  if (profile == null) return null;
  return CalorieCalculator.calculate(
    age: profile.age,
    sex: profile.sex,
    heightCm: profile.heightCm,
    weightKg: profile.weightKg,
    activityLevel: profile.activityLevel,
    goal: profile.goal,
  );
});

final quickRepeatEntriesProvider =
    StreamProvider<List<QuickRepeatItem>>((Ref ref) {
  return ref.watch(nutritionDaoProvider).watchQuickRepeatItems(limit: 8);
});

/// Action wrapper around [NutritionDao] for UI mutations.
final class NutritionActions {
  const NutritionActions(this._dao);

  final NutritionDao _dao;

  Future<int> addMeal({
    required DateTime date,
    required String label,
    required int calories,
    required int proteinG,
    DateTime? createdAt,
  }) {
    return _dao.addEntry(
      dateIso: formatDateIso(date),
      label: label.trim(),
      calories: calories,
      proteinG: proteinG,
      createdAt: createdAt,
    );
  }

  Future<int> addMealForIsoDate({
    required String dateIso,
    required String label,
    required int calories,
    required int proteinG,
    DateTime? createdAt,
  }) {
    return _dao.addEntry(
      dateIso: dateIso,
      label: label.trim(),
      calories: calories,
      proteinG: proteinG,
      createdAt: createdAt,
    );
  }

  Future<bool> updateMeal({
    required int id,
    DateTime? date,
    String? label,
    int? calories,
    int? proteinG,
  }) {
    return _dao.updateEntry(
      id: id,
      dateIso: date == null ? null : formatDateIso(date),
      label: label?.trim(),
      calories: calories,
      proteinG: proteinG,
    );
  }

  Future<int> deleteMeal(int id) {
    return _dao.deleteEntry(id);
  }

  /// Re-inserts a previously deleted entry (used for swipe-to-delete undo).
  Future<int> restoreMeal(CalorieEntry entry) {
    return _dao.addEntry(
      dateIso: entry.dateIso,
      label: entry.label,
      calories: entry.calories,
      proteinG: entry.proteinG,
      createdAt: entry.createdAt,
    );
  }

  Future<int> quickRepeatMeal(QuickRepeatItem entry, DateTime targetDate) {
    return _dao.addEntry(
      dateIso: formatDateIso(targetDate),
      label: entry.label,
      calories: entry.calories,
      proteinG: entry.proteinG,
    );
  }
}

final nutritionActionsProvider = Provider<NutritionActions>((Ref ref) {
  return NutritionActions(ref.watch(nutritionDaoProvider));
});
