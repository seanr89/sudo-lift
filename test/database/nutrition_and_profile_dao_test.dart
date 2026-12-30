import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:sudo_lift/core/database/app_database.dart';
import 'package:sudo_lift/core/database/tables.dart';
import 'package:sudo_lift/core/domain/models/enums.dart';

import 'test_database_helper.dart';

void main() {
  late AppDatabase db;

  setUp(() async {
    db = await createTestDatabase(seedExercises: false);
  });

  tearDown(() async {
    await db.close();
  });

  test('profile CRUD and weight log atomically updates user_profiles.weight_kg',
      () async {
    expect(await db.profileDao.getProfile(), isNull);

    final initialTime = DateTime(2026, 12, 1, 8, 0);
    await db.profileDao.upsertProfile(
      UserProfilesCompanion.insert(
        age: 28,
        sex: BiologicalSex.male,
        heightCm: 182,
        weightKg: 84.5,
        activityLevel: ActivityLevel.lightlyActive,
        goal: FitnessGoal.cut,
        daysPerWeek: 4,
        activeEnvironment: TrainingEnvironment.gym,
        gymEquipmentJson: encodeEquipmentTags(kDefaultGymEquipment),
        homeEquipmentJson: encodeEquipmentTags(kDefaultHomeEquipment),
        updatedAt: initialTime,
      ),
    );

    final inserted = await db.profileDao.getProfile();
    expect(inserted, isNotNull);
    expect(inserted!.id, 1);
    expect(inserted.weightKg, 84.5);
    expect(inserted.unitSystem, UnitSystem.metric);
    expect(inserted.themeMode, AppThemeMode.system);
    expect(inserted.wakelockEnabled, isTrue);

    final logTime1 = DateTime(2026, 12, 5, 7, 30);
    final logTime2 = DateTime(2026, 12, 10, 7, 15);
    final logId1 = await db.profileDao.insertWeightLog(
      weightKg: 83.2,
      recordedAt: logTime1,
      note: 'Morning weigh-in',
    );
    await db.profileDao.insertWeightLog(
      weightKg: 82.4,
      recordedAt: logTime2,
    );

    final updatedProfile = await db.profileDao.getProfile();
    expect(updatedProfile!.weightKg, 82.4);
    expect(
      updatedProfile.updatedAt.millisecondsSinceEpoch,
      logTime2.millisecondsSinceEpoch,
    );

    final logs = await db.profileDao.getWeightLogs();
    expect(logs, hasLength(2));
    expect(logs[0].weightKg, 82.4);
    expect(logs[1].weightKg, 83.2);
    expect(logs[1].note, 'Morning weigh-in');

    // Update profile fields without touching id.
    await db.profileDao.updateProfile(
      const UserProfilesCompanion(
        unitSystem: Value<UnitSystem>(UnitSystem.imperial),
        themeMode: Value<AppThemeMode>(AppThemeMode.dark),
        wakelockEnabled: Value<bool>(false),
      ),
    );
    final edited = await db.profileDao.getProfile();
    expect(edited!.unitSystem, UnitSystem.imperial);
    expect(edited.themeMode, AppThemeMode.dark);
    expect(edited.wakelockEnabled, isFalse);

    await db.profileDao.deleteWeightLog(logId1);
    expect(await db.profileDao.getWeightLogs(), hasLength(1));
  });

  test('nutrition entries CRUD, daily totals across dates, and Quick-Repeat',
      () async {
    const day1 = '2026-12-28';
    const day2 = '2026-12-29';

    final wheyId = await db.nutritionDao.addEntry(
      dateIso: day1,
      label: 'Whey Shake',
      calories: 140,
      proteinG: 28,
      createdAt: DateTime(2026, 12, 28, 7, 0),
    );
    await db.nutritionDao.addEntry(
      dateIso: day1,
      label: 'Chicken Rice Bowl',
      calories: 650,
      proteinG: 52,
      createdAt: DateTime(2026, 12, 28, 12, 30),
    );
    await db.nutritionDao.addEntry(
      dateIso: day2,
      label: 'Oats & Berries',
      calories: 420,
      proteinG: 18,
      createdAt: DateTime(2026, 12, 29, 8, 0),
    );
    // Repeat Whey Shake more recently on day2 -> should deduplicate & bubble to top.
    await db.nutritionDao.addEntry(
      dateIso: day2,
      label: 'Whey Shake',
      calories: 140,
      proteinG: 28,
      createdAt: DateTime(2026, 12, 29, 16, 0),
    );

    final day1Totals = await db.nutritionDao.getDailyTotals(day1);
    expect(day1Totals.calories, 790);
    expect(day1Totals.proteinG, 80);
    expect(day1Totals.entryCount, 2);

    final day2Totals = await db.nutritionDao.getDailyTotals(day2);
    expect(day2Totals.calories, 560);
    expect(day2Totals.proteinG, 46);
    expect(day2Totals.entryCount, 2);

    // Quick-Repeat distinct ordering: Whey Shake (day2 16:00) -> Oats (day2 08:00) -> Chicken (day1 12:30).
    final quick = await db.nutritionDao.getQuickRepeatItems(limit: 8);
    expect(quick, hasLength(3));
    expect(quick[0].label, 'Whey Shake');
    expect(quick[1].label, 'Oats & Berries');
    expect(quick[2].label, 'Chicken Rice Bowl');

    // Update & delete an entry.
    final updated = await db.nutritionDao.updateEntry(
      id: wheyId,
      label: 'Double Whey Shake',
      calories: 280,
      proteinG: 56,
    );
    expect(updated, isTrue);

    final afterUpdate = await db.nutritionDao.getDailyTotals(day1);
    expect(afterUpdate.calories, 930);
    expect(afterUpdate.proteinG, 108);

    await db.nutritionDao.deleteEntry(wheyId);
    final afterDelete = await db.nutritionDao.getDailyTotals(day1);
    expect(afterDelete.calories, 650);
    expect(afterDelete.entryCount, 1);

    // Add 7 more distinct meals and verify Quick-Repeat respects limit=8.
    for (var i = 0; i < 7; i++) {
      await db.nutritionDao.addEntry(
        dateIso: day2,
        label: 'Meal $i',
        calories: 300 + i * 10,
        proteinG: 20 + i,
        createdAt: DateTime(2026, 12, 29, 17, i),
      );
    }
    final limited = await db.nutritionDao.getQuickRepeatItems(limit: 8);
    expect(limited, hasLength(8));
    expect(limited.first.label, 'Meal 6');
  });
}
