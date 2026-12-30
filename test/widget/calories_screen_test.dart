import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sudo_lift/core/database/app_database.dart';
import 'package:sudo_lift/core/domain/models/enums.dart';
import 'package:sudo_lift/core/providers/core_providers.dart';
import 'package:sudo_lift/core/theme/app_theme.dart';
import 'package:sudo_lift/features/nutrition/calorie_calculator.dart';
import 'package:sudo_lift/features/nutrition/meal_entry_sheet.dart';
import 'package:sudo_lift/features/nutrition/nutrition_providers.dart';
import 'package:sudo_lift/features/nutrition/nutrition_screen.dart';

Future<void> _pumpUntilFound(
  WidgetTester tester,
  Finder finder, {
  int maxPumps = 40,
}) async {
  for (var i = 0; i < maxPumps; i++) {
    await tester.pump(const Duration(milliseconds: 50));
    if (finder.evaluate().isNotEmpty) return;
  }
}

Future<void> _unmountScope(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(Duration.zero);
}

void main() {
  late AppDatabase db;
  late DateTime today;
  late DateTime yesterday;
  late String todayIso;
  late String yesterdayIso;

  final expectedTargets = CalorieCalculator.calculate(
    age: 30,
    sex: BiologicalSex.male,
    heightCm: 180,
    weightKg: 80,
    activityLevel: ActivityLevel.moderatelyActive,
    goal: FitnessGoal.maintain,
  );

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    final now = DateTime.now();
    today = normalizeLocalDate(now);
    yesterday = DateTime(today.year, today.month, today.day - 1);
    todayIso = formatDateIso(today);
    yesterdayIso = formatDateIso(yesterday);

    await db.profileDao.upsertProfile(
      UserProfilesCompanion.insert(
        age: 30,
        sex: BiologicalSex.male,
        heightCm: 180,
        weightKg: 80,
        activityLevel: ActivityLevel.moderatelyActive,
        goal: FitnessGoal.maintain,
        daysPerWeek: 4,
        activeEnvironment: TrainingEnvironment.gym,
        gymEquipmentJson: '["barbell","dumbbells","bench"]',
        homeEquipmentJson: '["bodyweight"]',
        unitSystem: const Value<UnitSystem>(UnitSystem.metric),
        themeMode: const Value<AppThemeMode>(AppThemeMode.system),
        wakelockEnabled: const Value<bool>(true),
        catalogVersion: const Value<int>(1),
        updatedAt: now,
      ),
    );
  });

  tearDown(() async {
    await db.close();
  });

  Future<void> pumpNutritionScreen(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const NutritionScreen(),
        ),
      ),
    );
    await _pumpUntilFound(
      tester,
      find.byKey(const Key('nutrition_calories_progress')),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'displays targets and reference pills, validates form, adds, edits, '
    'and deletes a meal entry',
    (WidgetTester tester) async {
      await pumpNutritionScreen(tester);

      // Initial targets & reference pills rendered with zero intake.
      expect(
        find.text('0 / ${expectedTargets.targetCalories} kcal'),
        findsOneWidget,
      );
      expect(find.text('0 / ${expectedTargets.proteinG} g'), findsOneWidget);
      expect(find.text('Fat ${expectedTargets.fatG}g'), findsOneWidget);
      expect(find.text('Carbs ${expectedTargets.carbsG}g'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('nutrition_date_picker_button')),
          matching: find.textContaining('Today,'),
        ),
        findsOneWidget,
      );
      expect(find.textContaining('No meals logged'), findsOneWidget);

      // Open Add sheet via FAB.
      await tester.tap(find.byKey(const Key('nutrition_add_fab')));
      await tester.pumpAndSettle();
      expect(find.text('Log Meal'), findsWidgets);

      // Empty submit shows inline validation errors and keeps sheet open.
      await tester.tap(find.byKey(const Key('meal_sheet_save_button')));
      await tester.pumpAndSettle();
      expect(find.text('Enter a meal name.'), findsOneWidget);
      expect(find.text('Enter calories.'), findsOneWidget);

      // Enter valid meal and save.
      await tester.enterText(
        find.byKey(const Key('meal_sheet_label_field')),
        'Chicken & rice',
      );
      await tester.enterText(
        find.byKey(const Key('meal_sheet_calories_field')),
        '650',
      );
      await tester.enterText(
        find.byKey(const Key('meal_sheet_protein_field')),
        '55',
      );
      await tester.tap(find.byKey(const Key('meal_sheet_save_button')));
      await tester.pumpAndSettle();

      // Sheet closed and totals/progress bars updated.
      expect(find.byKey(const Key('meal_sheet_save_button')), findsNothing);
      expect(find.text('Chicken & rice'), findsOneWidget);
      expect(
        find.text('650 / ${expectedTargets.targetCalories} kcal'),
        findsOneWidget,
      );
      expect(
        find.text('55 / ${expectedTargets.proteinG} g'),
        findsOneWidget,
      );
      final calProgress = tester.widget<LinearProgressIndicator>(
        find.byKey(const Key('nutrition_calories_progress')),
      );
      final proProgress = tester.widget<LinearProgressIndicator>(
        find.byKey(const Key('nutrition_protein_progress')),
      );
      expect(
        calProgress.value,
        closeTo(650 / expectedTargets.targetCalories, 0.001),
      );
      expect(
        proProgress.value,
        closeTo(55 / expectedTargets.proteinG, 0.001),
      );

      // Tap entry to edit via sheet.
      await tester.tap(find.text('Chicken & rice'));
      await tester.pumpAndSettle();
      expect(find.text('Edit Meal'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('meal_sheet_label_field')),
        'Double chicken bowl',
      );
      await tester.enterText(
        find.byKey(const Key('meal_sheet_calories_field')),
        '900',
      );
      await tester.enterText(
        find.byKey(const Key('meal_sheet_protein_field')),
        '80',
      );
      await tester.tap(find.byKey(const Key('meal_sheet_save_button')));
      await tester.pumpAndSettle();

      expect(find.text('Chicken & rice'), findsNothing);
      expect(find.text('Double chicken bowl'), findsOneWidget);
      expect(
        find.text('900 / ${expectedTargets.targetCalories} kcal'),
        findsOneWidget,
      );
      expect(
        find.text('80 / ${expectedTargets.proteinG} g'),
        findsOneWidget,
      );

      // Delete from edit sheet and verify Undo restores it.
      await tester.tap(find.text('Double chicken bowl'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('meal_sheet_delete_button')));
      await tester.pumpAndSettle();

      expect(find.text('Double chicken bowl'), findsNothing);
      expect(
        find.text('0 / ${expectedTargets.targetCalories} kcal'),
        findsOneWidget,
      );
      expect(find.text('Deleted "Double chicken bowl"'), findsOneWidget);

      // Undo deletion.
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(find.text('Double chicken bowl'), findsOneWidget);
      expect(
        find.text('900 / ${expectedTargets.targetCalories} kcal'),
        findsOneWidget,
      );

      // Swipe-to-delete removes entry.
      await tester.drag(
        find.text('Double chicken bowl'),
        const Offset(-500, 0),
      );
      await tester.pumpAndSettle();
      expect(find.text('Double chicken bowl'), findsNothing);
      expect(
        find.text('0 / ${expectedTargets.targetCalories} kcal'),
        findsOneWidget,
      );

      final remaining = await db.nutritionDao.getEntriesForDate(todayIso);
      expect(remaining, isEmpty);

      await _unmountScope(tester);
    },
  );

  testWidgets(
    'switching to yesterday and back shows each date entries and totals',
    (WidgetTester tester) async {
      await db.nutritionDao.addEntry(
        dateIso: todayIso,
        label: 'Greek yogurt',
        calories: 320,
        proteinG: 30,
        createdAt: DateTime(today.year, today.month, today.day, 8, 30),
      );
      await db.nutritionDao.addEntry(
        dateIso: yesterdayIso,
        label: 'Salmon & potatoes',
        calories: 780,
        proteinG: 48,
        createdAt: DateTime(
          yesterday.year,
          yesterday.month,
          yesterday.day,
          19,
          0,
        ),
      );

      await pumpNutritionScreen(tester);

      // Today shows only today's meal and total.
      expect(
        find.descendant(
          of: find.byKey(const Key('nutrition_date_picker_button')),
          matching: find.textContaining('Today,'),
        ),
        findsOneWidget,
      );
      expect(find.text('Greek yogurt'), findsOneWidget);
      expect(find.text('Salmon & potatoes'), findsNothing);
      expect(
        find.text('320 / ${expectedTargets.targetCalories} kcal'),
        findsOneWidget,
      );
      expect(find.text('30 / ${expectedTargets.proteinG} g'), findsOneWidget);

      // Go to yesterday.
      await tester.tap(find.byKey(const Key('nutrition_prev_day_button')));
      await tester.pumpAndSettle();

      expect(find.textContaining('Yesterday,'), findsOneWidget);
      expect(find.text('Salmon & potatoes'), findsOneWidget);
      expect(find.text('Greek yogurt'), findsNothing);
      expect(
        find.text('780 / ${expectedTargets.targetCalories} kcal'),
        findsOneWidget,
      );
      expect(find.text('48 / ${expectedTargets.proteinG} g'), findsOneWidget);

      // Return to today.
      await tester.tap(find.byKey(const Key('nutrition_next_day_button')));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byKey(const Key('nutrition_date_picker_button')),
          matching: find.textContaining('Today,'),
        ),
        findsOneWidget,
      );
      expect(find.text('Greek yogurt'), findsOneWidget);
      expect(find.text('Salmon & potatoes'), findsNothing);
      expect(
        find.text('320 / ${expectedTargets.targetCalories} kcal'),
        findsOneWidget,
      );

      await _unmountScope(tester);
    },
  );

  testWidgets(
    '1-tap Quick-Repeat chip logs meal onto selected date and updates '
    'progress bars immediately',
    (WidgetTester tester) async {
      // Seed an older distinct meal on yesterday (nothing on today yet).
      await db.nutritionDao.addEntry(
        dateIso: yesterdayIso,
        label: 'Whey shake',
        calories: 240,
        proteinG: 40,
        createdAt: DateTime(
          yesterday.year,
          yesterday.month,
          yesterday.day,
          17,
          0,
        ),
      );
      await db.nutritionDao.addEntry(
        dateIso: yesterdayIso,
        label: 'Oats & berries',
        calories: 450,
        proteinG: 20,
        createdAt: DateTime(
          yesterday.year,
          yesterday.month,
          yesterday.day,
          9,
          0,
        ),
      );

      await pumpNutritionScreen(tester);

      // Today starts empty, with Quick Repeat chips populated from history.
      expect(
        find.text('0 / ${expectedTargets.targetCalories} kcal'),
        findsOneWidget,
      );
      expect(find.text('Quick Repeat'), findsOneWidget);
      final chip0 = find.byKey(const Key('quick_repeat_chip_0'));
      expect(chip0, findsOneWidget);
      expect(
        find.descendant(
          of: chip0,
          matching: find.textContaining('Whey shake'),
        ),
        findsOneWidget,
      );

      // 1 tap logs Whey shake onto today and updates bars + snackbar.
      await tester.tap(chip0);
      await tester.pumpAndSettle();

      expect(find.text('Added "Whey shake" (240 kcal)'), findsOneWidget);
      expect(find.text('Whey shake'), findsOneWidget);
      expect(
        find.text('240 / ${expectedTargets.targetCalories} kcal'),
        findsOneWidget,
      );
      expect(find.text('40 / ${expectedTargets.proteinG} g'), findsOneWidget);

      final calProgress = tester.widget<LinearProgressIndicator>(
        find.byKey(const Key('nutrition_calories_progress')),
      );
      final proProgress = tester.widget<LinearProgressIndicator>(
        find.byKey(const Key('nutrition_protein_progress')),
      );
      expect(
        calProgress.value,
        closeTo(240 / expectedTargets.targetCalories, 0.001),
      );
      expect(
        proProgress.value,
        closeTo(40 / expectedTargets.proteinG, 0.001),
      );

      final todayEntries = await db.nutritionDao.getEntriesForDate(todayIso);
      expect(todayEntries, hasLength(1));
      expect(todayEntries.first.label, 'Whey shake');
      expect(todayEntries.first.calories, 240);
      expect(todayEntries.first.proteinG, 40);

      await _unmountScope(tester);
    },
  );

  testWidgets(
    'showMealEntrySheet contract works when invoked directly with initialDate',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(
              body: Builder(
                builder: (BuildContext context) {
                  return ElevatedButton(
                    onPressed: () => showMealEntrySheet(
                      context,
                      initialDate: yesterday,
                    ),
                    child: const Text('Quick Log'),
                  );
                },
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Quick Log'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('meal_sheet_label_field')),
        'Steak & eggs',
      );
      await tester.enterText(
        find.byKey(const Key('meal_sheet_calories_field')),
        '700',
      );
      // Leave protein blank -> defaults to 0.
      await tester.tap(find.byKey(const Key('meal_sheet_save_button')));
      await tester.pumpAndSettle();

      final savedYesterday =
          await db.nutritionDao.getEntriesForDate(yesterdayIso);
      expect(savedYesterday, hasLength(1));
      expect(savedYesterday.first.label, 'Steak & eggs');
      expect(savedYesterday.first.calories, 700);
      expect(savedYesterday.first.proteinG, 0);

      await _unmountScope(tester);
    },
  );
}
