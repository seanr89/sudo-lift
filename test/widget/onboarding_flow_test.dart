import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sudo_lift/app.dart';
import 'package:sudo_lift/core/database/app_database.dart';
import 'package:sudo_lift/core/database/exercise_seeder.dart';
import 'package:sudo_lift/core/database/tables.dart';
import 'package:sudo_lift/core/domain/models/enums.dart';
import 'package:sudo_lift/core/platform/rest_notification_service.dart';
import 'package:sudo_lift/core/platform/wakelock_service.dart';
import 'package:sudo_lift/core/providers/core_providers.dart';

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

void main() {
  late AppDatabase db;

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    final rawCatalog = await File('assets/data/exercises.json').readAsString();
    await ExerciseSeeder.seedFromJsonString(db, rawCatalog);
  });

  tearDown(() async {
    await db.close();
  });

  testWidgets(
    'redirects to onboarding, validates inputs, completes all 3 steps, '
    'lands on /today, and persists profile, weight log, and plan',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            catalogSyncProvider.overrideWith((Ref ref) async {}),
            restNotificationServiceProvider.overrideWithValue(
              const NoOpRestNotificationService(),
            ),
            wakelockServiceProvider.overrideWithValue(
              const NoOpWakelockService(),
            ),
          ],
          child: const SudoLiftApp(),
        ),
      );

      // Wait for initial redirect to /onboarding.
      await _pumpUntilFound(tester, find.text('Setup Sudo Lift'));
      expect(find.text('Step 1 of 3'), findsOneWidget);
      expect(find.text('Your Biometrics'), findsOneWidget);
      expect(
        find.text('Used only for the Mifflin–St Jeor BMR formula.'),
        findsOneWidget,
      );

      // Empty submission shows inline validation errors and stays on Step 1.
      await tester.tap(find.byKey(const Key('onboarding_next_button')));
      await tester.pumpAndSettle();
      expect(find.text('Step 1 of 3'), findsOneWidget);
      expect(find.text('Enter an age between 14 and 100.'), findsOneWidget);

      // Fill valid metric biometrics.
      await tester.enterText(
        find.byKey(const Key('onboarding_age_field')),
        '28',
      );
      await tester.enterText(
        find.byKey(const Key('onboarding_height_cm_field')),
        '180',
      );
      await tester.enterText(
        find.byKey(const Key('onboarding_weight_field')),
        '80',
      );
      await tester.pumpAndSettle();

      // Toggle Metric -> Imperial and verify height/weight fields convert.
      await tester.tap(find.text('Imperial (lbs, ft/in)'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('onboarding_height_ft_field')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('onboarding_height_in_field')),
        findsOneWidget,
      );
      final ftField = tester.widget<TextFormField>(
        find.byKey(const Key('onboarding_height_ft_field')),
      );
      final inField = tester.widget<TextFormField>(
        find.byKey(const Key('onboarding_height_in_field')),
      );
      final weightField = tester.widget<TextFormField>(
        find.byKey(const Key('onboarding_weight_field')),
      );
      expect(ftField.controller?.text, '5');
      expect(inField.controller?.text, '11');
      expect(weightField.controller?.text, '176.5');

      // Advance to Step 2.
      await tester.tap(find.byKey(const Key('onboarding_next_button')));
      await tester.pumpAndSettle();
      expect(find.text('Step 2 of 3'), findsOneWidget);
      expect(find.text('Activity & Goal'), findsOneWidget);

      // Select Lightly Active, Cut, and 5 days/week (PPL).
      final lightlyActive =
          find.byKey(const Key('onboarding_activity_lightly_active'));
      await tester.ensureVisible(lightlyActive);
      await tester.tap(lightlyActive);

      final cutGoal = find.byKey(const Key('onboarding_goal_cut'));
      await tester.ensureVisible(cutGoal);
      await tester.tap(cutGoal);

      final days5 = find.descendant(
        of: find.byKey(const Key('onboarding_days_toggle')),
        matching: find.text('5'),
      );
      await tester.ensureVisible(days5);
      await tester.tap(days5);
      await tester.pumpAndSettle();

      expect(find.text('Push / Pull / Legs'), findsOneWidget);

      // Advance to Step 3.
      await tester.tap(find.byKey(const Key('onboarding_next_button')));
      await tester.pumpAndSettle();
      expect(find.text('Step 3 of 3'), findsOneWidget);
      expect(find.text('Training Location'), findsOneWidget);

      // Switch to Home and toggle Bench ON.
      await tester.tap(find.text('Home'));
      await tester.pumpAndSettle();

      final benchTile = find.byKey(const Key('onboarding_equipment_bench'));
      await tester.ensureVisible(benchTile);
      await tester.tap(benchTile);
      await tester.pumpAndSettle();

      // Verify live preview card renders split and nutrition targets.
      final livePreview = find.text('Live Preview');
      await tester.ensureVisible(livePreview);
      expect(livePreview, findsOneWidget);
      expect(find.text('Push / Pull / Legs (Home)'), findsOneWidget);
      expect(find.textContaining('kcal'), findsOneWidget);

      // Tap Finish and wait for redirect to /today.
      await tester.tap(find.byKey(const Key('onboarding_finish_button')));
      await _pumpUntilFound(tester, find.byType(NavigationBar));
      await tester.pumpAndSettle();

      final navBar = find.byType(NavigationBar);
      expect(navBar, findsOneWidget);
      expect(find.text('Today'), findsWidgets);
      expect(
        find.descendant(of: navBar, matching: find.text('Today')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: navBar, matching: find.text('Plan')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: navBar, matching: find.text('Calories')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: navBar, matching: find.text('Profile')),
        findsOneWidget,
      );

      // Assert persisted Drift rows.
      final profile = await db.profileDao.getProfile();
      expect(profile, isNotNull);
      expect(profile!.age, 28);
      expect(profile.sex, BiologicalSex.male);
      expect(profile.unitSystem, UnitSystem.imperial);
      expect(profile.activityLevel, ActivityLevel.lightlyActive);
      expect(profile.goal, FitnessGoal.cut);
      expect(profile.daysPerWeek, 5);
      expect(profile.activeEnvironment, TrainingEnvironment.home);
      expect(profile.catalogVersion, 1);
      expect(profile.heightCm, closeTo(180.0, 0.5));
      expect(profile.weightKg, closeTo(80.0, 0.5));

      final homeEquipment = decodeEquipmentTags(profile.homeEquipmentJson);
      expect(homeEquipment, contains(EquipmentTag.bodyweight));
      expect(homeEquipment, contains(EquipmentTag.bench));
      expect(homeEquipment, contains(EquipmentTag.dumbbells));

      final weightLogs = await db.profileDao.getWeightLogs();
      expect(weightLogs, hasLength(1));
      expect(weightLogs.first.weightKg, closeTo(80.0, 0.5));

      final activePlan = await db.planDao.getActivePlan();
      expect(activePlan, isNotNull);
      expect(activePlan!.plan.splitType, SplitType.ppl);
      expect(activePlan.plan.environment, TrainingEnvironment.home);
      expect(activePlan.plan.daysPerWeek, 5);
      expect(activePlan.plan.isActive, isTrue);
      expect(activePlan.plan.nextDayIndex, 0);
      expect(activePlan.days, hasLength(3));
      expect(
        activePlan.days.map((d) => d.day.label).toList(),
        <String>['Push', 'Pull', 'Legs'],
      );
      for (final day in activePlan.days) {
        expect(day.exercises, isNotEmpty);
        for (final slot in day.exercises) {
          expect(
            slot.exercise.requiredEquipment.every(
              (tag) => tag == EquipmentTag.bodyweight || homeEquipment.contains(tag),
            ),
            isTrue,
          );
        }
      }

      // Unmount ProviderScope and flush Drift's zero-duration stream close timer.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    },
  );
}
