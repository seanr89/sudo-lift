import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sudo_lift/core/database/app_database.dart';
import 'package:sudo_lift/core/database/exercise_seeder.dart';
import 'package:sudo_lift/core/database/tables.dart';
import 'package:sudo_lift/core/domain/models/enums.dart';
import 'package:sudo_lift/core/domain/models/progression_hint.dart';
import 'package:sudo_lift/core/platform/backup_file_service.dart';
import 'package:sudo_lift/core/providers/core_providers.dart';
import 'package:sudo_lift/core/theme/app_theme.dart';
import 'package:sudo_lift/features/nutrition/calorie_calculator.dart';
import 'package:sudo_lift/features/profile/profile_providers.dart';
import 'package:sudo_lift/features/profile/profile_screen.dart';
import 'package:sudo_lift/features/workouts/progression_engine.dart';

final class _FakeBackupFileService implements BackupFileService {
  String? savedFileName;
  Uint8List? savedBytes;
  Uint8List? nextPickBytes;
  String? saveReturnValue = 'fake/sudo-lift-backup.json';

  @override
  Future<String?> saveJson({
    required String fileName,
    required Uint8List bytes,
  }) async {
    savedFileName = fileName;
    savedBytes = bytes;
    return saveReturnValue;
  }

  @override
  Future<Uint8List?> pickJson() async => nextPickBytes;
}

Future<void> _seedInitialProfile(
  AppDatabase db, {
  double weightKg = 80.0,
  double heightCm = 180.0,
  int age = 28,
  BiologicalSex sex = BiologicalSex.male,
  ActivityLevel activityLevel = ActivityLevel.moderatelyActive,
  FitnessGoal goal = FitnessGoal.maintain,
  int daysPerWeek = 4,
  UnitSystem unitSystem = UnitSystem.metric,
  AppThemeMode themeMode = AppThemeMode.system,
}) async {
  final now = DateTime.now();
  await db.profileDao.upsertProfile(
    UserProfilesCompanion.insert(
      age: age,
      sex: sex,
      heightCm: heightCm,
      weightKg: weightKg,
      activityLevel: activityLevel,
      goal: goal,
      daysPerWeek: daysPerWeek,
      activeEnvironment: TrainingEnvironment.gym,
      gymEquipmentJson: encodeEquipmentTags(kDefaultGymEquipment),
      homeEquipmentJson: encodeEquipmentTags(kDefaultHomeEquipment),
      unitSystem: Value<UnitSystem>(unitSystem),
      themeMode: Value<AppThemeMode>(themeMode),
      updatedAt: now,
    ),
  );
  await db.profileDao.insertWeightLog(
    weightKg: weightKg,
    recordedAt: now,
    note: 'Initial weight',
  );
}

Future<void> _scrollToAndTap(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    250,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _pumpProfileScreen(
  WidgetTester tester, {
  required AppDatabase db,
  required _FakeBackupFileService fakeBackup,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        backupFileServiceProvider.overrideWithValue(fakeBackup),
      ],
      child: MaterialApp(
        theme: AppTheme.light(),
        home: const ProfileScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _unmount(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(Duration.zero);
}

void main() {
  late AppDatabase db;
  late _FakeBackupFileService fakeBackup;

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    fakeBackup = _FakeBackupFileService();
    final rawCatalog = await File('assets/data/exercises.json').readAsString();
    await ExerciseSeeder.seedFromJsonString(db, rawCatalog);
  });

  tearDown(() async {
    await db.close();
  });

  testWidgets(
    'logging a new body weight updates user_profiles.weight_kg and '
    'reactively updates displayed calorie and protein targets',
    (WidgetTester tester) async {
      await _seedInitialProfile(db, weightKg: 80.0);
      await _pumpProfileScreen(tester, db: db, fakeBackup: fakeBackup);

      final initialTargets = CalorieCalculator.calculate(
        age: 28,
        sex: BiologicalSex.male,
        heightCm: 180.0,
        weightKg: 80.0,
        activityLevel: ActivityLevel.moderatelyActive,
        goal: FitnessGoal.maintain,
      );
      expect(
        find.text('${initialTargets.targetCalories} kcal'),
        findsOneWidget,
      );
      expect(find.text('${initialTargets.proteinG}g'), findsOneWidget);

      final weightField = find.byKey(const Key('weight_log_value_field'));
      await tester.scrollUntilVisible(
        weightField,
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.enterText(weightField, '95');

      final noteField = find.byKey(const Key('weight_log_note_field'));
      await tester.enterText(noteField, 'Post-holiday weigh-in');

      await _scrollToAndTap(
        tester,
        find.byKey(const Key('weight_log_submit_button')),
      );

      final updatedProfile = await db.profileDao.getProfile();
      expect(updatedProfile, isNotNull);
      expect(updatedProfile!.weightKg, closeTo(95.0, 0.01));

      final logs = await db.profileDao.getWeightLogs();
      expect(logs, hasLength(2));
      expect(logs.first.note, 'Post-holiday weigh-in');

      final updatedTargets = CalorieCalculator.calculate(
        age: 28,
        sex: BiologicalSex.male,
        heightCm: 180.0,
        weightKg: 95.0,
        activityLevel: ActivityLevel.moderatelyActive,
        goal: FitnessGoal.maintain,
      );
      expect(updatedTargets.targetCalories, greaterThan(initialTargets.targetCalories));
      expect(updatedTargets.proteinG, greaterThan(initialTargets.proteinG));

      // Scroll back to top to inspect updated target card.
      await tester.drag(find.byType(ListView).first, const Offset(0, 800));
      await tester.pumpAndSettle();

      expect(
        find.text('${updatedTargets.targetCalories} kcal'),
        findsOneWidget,
      );
      expect(find.text('${updatedTargets.proteinG}g'), findsOneWidget);

      await _unmount(tester);
    },
  );

  testWidgets(
    'unit system, theme mode, and wakelock toggles persist in Drift',
    (WidgetTester tester) async {
      await _seedInitialProfile(db);
      await _pumpProfileScreen(tester, db: db, fakeBackup: fakeBackup);

      final imperialSegment = find.descendant(
        of: find.byKey(const Key('profile_unit_system_segmented')),
        matching: find.text('Imperial'),
      );
      await _scrollToAndTap(tester, imperialSegment);

      final darkSegment = find.descendant(
        of: find.byKey(const Key('profile_theme_mode_segmented')),
        matching: find.text('Dark'),
      );
      await _scrollToAndTap(tester, darkSegment);

      await _scrollToAndTap(
        tester,
        find.byKey(const Key('profile_wakelock_switch')),
      );

      final profile = await db.profileDao.getProfile();
      expect(profile, isNotNull);
      expect(profile!.unitSystem, UnitSystem.imperial);
      expect(profile.themeMode, AppThemeMode.dark);
      expect(profile.wakelockEnabled, isFalse);

      await _unmount(tester);
    },
  );

  testWidgets(
    'equipment editor keeps bodyweight locked and persists updated selection',
    (WidgetTester tester) async {
      await _seedInitialProfile(db);
      await _pumpProfileScreen(tester, db: db, fakeBackup: fakeBackup);

      await _scrollToAndTap(
        tester,
        find.byKey(const Key('profile_edit_home_equipment_button')),
      );

      final bodyweightTile = tester.widget<CheckboxListTile>(
        find.byKey(const Key('equipment_sheet_tile_bodyweight')),
      );
      expect(bodyweightTile.value, isTrue);
      expect(bodyweightTile.onChanged, isNull);

      final benchTile = find.byKey(const Key('equipment_sheet_tile_bench'));
      await tester.ensureVisible(benchTile);
      await tester.pumpAndSettle();
      await tester.tap(benchTile);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('equipment_sheet_save_button')));
      await tester.pumpAndSettle();

      final profile = await db.profileDao.getProfile();
      final homeTags = decodeEquipmentTags(profile!.homeEquipmentJson);
      expect(homeTags, contains(EquipmentTag.bodyweight));
      expect(homeTags, contains(EquipmentTag.bench));

      await _unmount(tester);
    },
  );

  testWidgets(
    'changing days per week offers regenerating active plan',
    (WidgetTester tester) async {
      await _seedInitialProfile(db, daysPerWeek: 4);
      await _pumpProfileScreen(tester, db: db, fakeBackup: fakeBackup);

      final days5 = find.descendant(
        of: find.byKey(const Key('profile_days_segmented')),
        matching: find.text('5'),
      );
      await _scrollToAndTap(tester, days5);
      await _scrollToAndTap(tester, find.byKey(const Key('profile_save_button')));

      expect(find.text('Regenerate Workout Plan?'), findsOneWidget);
      await tester.tap(
        find.byKey(const Key('profile_regenerate_plan_confirm_button')),
      );
      await tester.pumpAndSettle();

      final profile = await db.profileDao.getProfile();
      expect(profile!.daysPerWeek, 5);

      final activePlan = await db.planDao.getActivePlan();
      expect(activePlan, isNotNull);
      expect(activePlan!.plan.daysPerWeek, 5);
      expect(activePlan.plan.splitType, SplitType.ppl);

      await _unmount(tester);
    },
  );

  testWidgets(
    'seedDemoData populates full history with progression trigger and '
    'resetDatabase wipes all 9 user tables leaving exercises intact',
    (WidgetTester tester) async {
      final initialExercises = await db.exerciseDao.getAllExercises();
      expect(initialExercises, isNotEmpty);

      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          backupFileServiceProvider.overrideWithValue(fakeBackup),
        ],
      );
      addTearDown(container.dispose);

      await container.read(profileControllerProvider.notifier).seedDemoData();

      final profile = await db.profileDao.getProfile();
      expect(profile, isNotNull);

      final plan = await db.planDao.getActivePlan();
      expect(plan, isNotNull);
      expect(plan!.plan.splitType, SplitType.upperLower);
      expect(plan.days, hasLength(4));
      expect(plan.plan.nextDayIndex, 0);

      final sessions = await db.workoutDao.getRecentCompletedSessions(limit: 10);
      expect(sessions, hasLength(4));

      final weightLogs = await db.profileDao.getWeightLogs();
      expect(weightLogs, hasLength(7));
      expect(profile!.weightKg, closeTo(weightLogs.first.weightKg, 0.01));

      final calorieTotals = await db.nutritionDao.getQuickRepeatItems(limit: 10);
      expect(calorieTotals, isNotEmpty);

      // Verify at least one exercise in the seeded history triggers a
      // progression hint (rep_max hit on all working sets).
      var foundProgressionHint = false;
      for (final day in plan.days) {
        for (final slot in day.exercises) {
          final lastSets = await db.workoutDao.getLastCompletedSets(
            slot.exercise.id,
          );
          if (lastSets.isEmpty) continue;
          final hint = ProgressionEngine.calculate(
            exercise: slot.exercise,
            targetSets: slot.planExercise.targetSets,
            repMin: slot.planExercise.repMin,
            repMax: slot.planExercise.repMax,
            lastCompletedSets: lastSets,
            unitSystem: UnitSystem.metric,
          );
          if (hint.action == ProgressionAction.increaseWeight ||
              hint.action == ProgressionAction.increaseReps) {
            foundProgressionHint = true;
            break;
          }
        }
        if (foundProgressionHint) break;
      }
      expect(foundProgressionHint, isTrue);

      // Reset via debug dialog in UI and confirm all 9 user tables are empty.
      await _pumpProfileScreen(tester, db: db, fakeBackup: fakeBackup);
      await _scrollToAndTap(tester, find.byKey(const Key('debug_reset_db_button')));
      expect(find.text('Reset Database?'), findsOneWidget);
      await tester.tap(find.byKey(const Key('debug_reset_confirm_button')));
      await tester.pumpAndSettle();

      expect(await db.profileDao.getProfile(), isNull);
      expect(await db.profileDao.getWeightLogs(), isEmpty);
      expect(await db.planDao.getAllPlans(), isEmpty);
      expect(await db.workoutDao.getRecentCompletedSessions(limit: 20), isEmpty);
      expect(await db.nutritionDao.getQuickRepeatItems(limit: 20), isEmpty);

      final exportedAfterReset = await db.backupDao.readAllUserData();
      expect(exportedAfterReset.data.userProfile, isNull);
      expect(exportedAfterReset.data.weightLogs, isEmpty);
      expect(exportedAfterReset.data.workoutPlans, isEmpty);
      expect(exportedAfterReset.data.planDays, isEmpty);
      expect(exportedAfterReset.data.planExercises, isEmpty);
      expect(exportedAfterReset.data.workoutSessions, isEmpty);
      expect(exportedAfterReset.data.sessionExercises, isEmpty);
      expect(exportedAfterReset.data.loggedSets, isEmpty);
      expect(exportedAfterReset.data.calorieEntries, isEmpty);

      // Static exercises catalog remains intact.
      final exercisesAfterReset = await db.exerciseDao.getAllExercises();
      expect(exercisesAfterReset.length, initialExercises.length);

      await _unmount(tester);
    },
  );

  testWidgets(
    'JSON export and import confirmation flow works with fake BackupFileService '
    'and rejects invalid files',
    (WidgetTester tester) async {
      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          backupFileServiceProvider.overrideWithValue(fakeBackup),
        ],
      );
      addTearDown(container.dispose);

      // Seed rich demo dataset first so exported backup has sessions, calories,
      // weight logs, and profile.
      await container.read(profileControllerProvider.notifier).seedDemoData();
      await _pumpProfileScreen(tester, db: db, fakeBackup: fakeBackup);

      // Export backup via UI button.
      await _scrollToAndTap(
        tester,
        find.byKey(const Key('profile_export_backup_button')),
      );

      expect(fakeBackup.savedFileName, isNotNull);
      expect(
        fakeBackup.savedFileName,
        matches(RegExp(r'^sudo-lift-backup-\d{4}-\d{2}-\d{2}\.json$')),
      );
      expect(fakeBackup.savedBytes, isNotNull);
      final exportedBytes = fakeBackup.savedBytes!;

      // Invalid JSON shows validation error dialog and leaves DB untouched.
      fakeBackup.nextPickBytes = Uint8List.fromList(utf8.encode('{bad json'));
      await _scrollToAndTap(
        tester,
        find.byKey(const Key('profile_import_backup_button')),
      );
      expect(
        find.byKey(const Key('backup_validation_error_dialog')),
        findsOneWidget,
      );
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(await db.workoutDao.getRecentCompletedSessions(limit: 10), hasLength(4));

      // Mutate current data (delete profile's weight logs & update age/goal)
      // to verify restore replaces current data with the backup snapshot.
      await db.profileDao.updateProfile(
        const UserProfilesCompanion(
          goal: Value<FitnessGoal>(FitnessGoal.cut),
          age: Value<int>(45),
        ),
      );
      await tester.pumpAndSettle();

      // Import the valid backup bytes and verify summary confirmation dialog.
      fakeBackup.nextPickBytes = exportedBytes;
      await _scrollToAndTap(
        tester,
        find.byKey(const Key('profile_import_backup_button')),
      );
      expect(
        find.byKey(const Key('backup_restore_confirm_dialog')),
        findsOneWidget,
      );
      expect(find.text('Workout sessions'), findsOneWidget);
      expect(find.text('Calorie entries'), findsOneWidget);
      expect(find.text('Weight logs'), findsOneWidget);
      expect(
        find.textContaining('Current local data will be completely replaced'),
        findsOneWidget,
      );
      expect(find.text('Lean Bulk'), findsWidgets);

      // Confirm restore.
      await tester.tap(find.byKey(const Key('backup_restore_confirm_button')));
      await tester.pumpAndSettle();

      final restoredProfile = await db.profileDao.getProfile();
      expect(restoredProfile, isNotNull);
      expect(restoredProfile!.age, 29);
      expect(restoredProfile.goal, FitnessGoal.leanBulk);
      expect(await db.profileDao.getWeightLogs(), hasLength(7));
      expect(await db.workoutDao.getRecentCompletedSessions(limit: 10), hasLength(4));

      await _unmount(tester);
    },
  );
}
