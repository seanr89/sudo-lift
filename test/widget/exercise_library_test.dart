import 'dart:io';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sudo_lift/core/database/app_database.dart';
import 'package:sudo_lift/core/database/exercise_seeder.dart';
import 'package:sudo_lift/core/database/tables.dart';
import 'package:sudo_lift/core/domain/models/enums.dart';
import 'package:sudo_lift/core/domain/models/exercise_item.dart';
import 'package:sudo_lift/core/domain/models/generated_plan.dart';
import 'package:sudo_lift/core/providers/core_providers.dart';
import 'package:sudo_lift/core/router/app_router.dart';
import 'package:sudo_lift/core/theme/app_theme.dart';
import 'package:sudo_lift/features/analytics/exercise_progress_screen.dart';
import 'package:sudo_lift/features/exercises/custom_exercise_form_sheet.dart';
import 'package:sudo_lift/features/exercises/exercise_detail_screen.dart';
import 'package:sudo_lift/features/exercises/exercise_library_screen.dart';
import 'package:sudo_lift/features/plan/exercise_swap_sheet.dart';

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

Future<void> _unmountAndFlush(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(Duration.zero);
}

Future<void> _seedProfile(AppDatabase db) async {
  await db.profileDao.upsertProfile(
    UserProfilesCompanion.insert(
      age: 30,
      sex: BiologicalSex.male,
      heightCm: 180.0,
      weightKg: 80.0,
      activityLevel: ActivityLevel.moderatelyActive,
      goal: FitnessGoal.maintain,
      daysPerWeek: 4,
      activeEnvironment: TrainingEnvironment.gym,
      gymEquipmentJson: encodeEquipmentTags(kDefaultGymEquipment),
      homeEquipmentJson: encodeEquipmentTags(kDefaultHomeEquipment),
      unitSystem: const Value<UnitSystem>(UnitSystem.metric),
      catalogVersion: const Value<int>(1),
      updatedAt: DateTime(2026, 12, 30, 8, 0),
    ),
  );
}

Widget _wrapWithRouter(AppDatabase db, {String initialLocation = AppRoutes.exercises}) {
  final router = GoRouter(
    initialLocation: initialLocation,
    routes: <RouteBase>[
      GoRoute(
        path: AppRoutes.exercises,
        builder: (BuildContext context, GoRouterState state) =>
            const ExerciseLibraryScreen(),
      ),
      GoRoute(
        path: '/exercises/:exerciseId',
        builder: (BuildContext context, GoRouterState state) =>
            ExerciseDetailScreen(
          exerciseId: state.pathParameters['exerciseId'] ?? '',
        ),
      ),
      GoRoute(
        path: '/exercise/:exerciseId',
        builder: (BuildContext context, GoRouterState state) =>
            ExerciseProgressScreen(
          exerciseId: state.pathParameters['exerciseId'] ?? '',
        ),
      ),
    ],
  );

  return ProviderScope(
    overrides: [
      appDatabaseProvider.overrideWithValue(db),
      catalogSyncProvider.overrideWith((Ref ref) async {}),
    ],
    child: MaterialApp.router(
      theme: AppTheme.light(),
      routerConfig: router,
    ),
  );
}

void main() {
  late AppDatabase db;

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    final rawJson = File('assets/data/exercises.json').readAsStringSync();
    await ExerciseSeeder.seedFromJsonString(db, rawJson);
    await _seedProfile(db);
  });

  tearDown(() async {
    await db.close();
  });

  testWidgets('searches and filters exercises by pattern, muscle, and equipment',
      (WidgetTester tester) async {
    await tester.pumpWidget(_wrapWithRouter(db));
    await _pumpUntilFound(
      tester,
      find.byKey(const Key('exercise_library_card_barbell_bench_press')),
    );

    expect(find.text('55 exercises'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('exercise_library_search_field')),
      'goblet',
    );
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('1 exercise'), findsOneWidget);
    expect(
      find.byKey(const Key('exercise_library_card_db_goblet_squat')),
      findsOneWidget,
    );

    // Clear and filter by movement pattern.
    await tester.tap(find.byKey(const Key('exercise_library_clear_filters')));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('55 exercises'), findsOneWidget);

    await tester.ensureVisible(
      find.byKey(const Key('filter_pattern_vertical_pull')),
    );
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.byKey(const Key('filter_pattern_vertical_pull')));
    await tester.pump(const Duration(milliseconds: 100));
    expect(
      find.byKey(const Key('exercise_library_card_barbell_bench_press')),
      findsNothing,
    );

    await _unmountAndFlush(tester);
  });

  testWidgets('creates, edits, views progress, and deletes a custom exercise',
      (WidgetTester tester) async {
    await tester.pumpWidget(_wrapWithRouter(db));
    await _pumpUntilFound(
      tester,
      find.byKey(const Key('exercise_library_add_button')),
    );

    // Create custom exercise.
    await tester.tap(find.byKey(const Key('exercise_library_add_button')));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('custom_exercise_name_field')),
      'Cable Chest Fly',
    );
    await tester.enterText(
      find.byKey(const Key('custom_exercise_muscle_field')),
      'Chest',
    );
    final formScrollable = find.descendant(
      of: find.byType(CustomExerciseFormSheet),
      matching: find.byWidgetPredicate(
        (Widget w) => w is Scrollable && w.axisDirection == AxisDirection.down,
      ),
    );
    await tester.scrollUntilVisible(
      find.byKey(const Key('custom_exercise_equipment_cables')),
      200,
      scrollable: formScrollable,
    );
    await tester.tap(find.byKey(const Key('custom_exercise_equipment_cables')));
    await tester.pump(const Duration(milliseconds: 50));

    await tester.tap(find.byKey(const Key('custom_exercise_save_button')));
    await _pumpUntilFound(tester, find.text('Cable Chest Fly'));

    // Filter to Custom only.
    await tester.tap(find.byKey(const Key('filter_custom_only')));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('1 exercise'), findsOneWidget);
    expect(find.text('Cable Chest Fly'), findsOneWidget);

    // Open detail view.
    await tester.tap(find.text('Cable Chest Fly'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(ExerciseDetailScreen),
        matching: find.text('Custom'),
      ),
      findsOneWidget,
    );

    // Edit custom exercise name.
    await tester.tap(find.byKey(const Key('exercise_detail_edit_button')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('custom_exercise_name_field')),
      'Low-to-High Cable Fly',
    );
    await tester.tap(find.byKey(const Key('custom_exercise_save_button')));
    await tester.pumpAndSettle();
    expect(find.text('Low-to-High Cable Fly'), findsOneWidget);

    // Navigate to ExerciseProgressScreen.
    await tester.ensureVisible(
      find.byKey(const Key('exercise_detail_progress_button')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('exercise_detail_progress_button')));
    await tester.pumpAndSettle();
    expect(find.byType(ExerciseProgressScreen), findsOneWidget);

    // Pop back to ExerciseDetailScreen and delete the unreferenced exercise.
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(ExerciseDetailScreen), findsOneWidget);

    ScaffoldMessenger.of(
      tester.element(find.byType(ExerciseDetailScreen)),
    ).clearSnackBars();
    await tester.pumpAndSettle();

    await tester.ensureVisible(
      find.byKey(const Key('exercise_detail_delete_button')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('exercise_detail_delete_button')));
    await tester.pumpAndSettle();

    await tester.tap(
      find.byKey(const Key('exercise_detail_confirm_delete_button')),
    );
    await tester.pumpAndSettle();

    expect(find.byType(ExerciseLibraryScreen), findsOneWidget);
    expect(find.text('Low-to-High Cable Fly'), findsNothing);
    expect(await db.exerciseDao.getCustomExercises(), isEmpty);

    await _unmountAndFlush(tester);
  });

  testWidgets('archives referenced custom exercise and allows restoring via Show Archived',
      (WidgetTester tester) async {
    const customRef = ExerciseItem(
      id: 'custom_belt_squat_ui',
      name: 'Custom Belt Squat',
      movementPattern: MovementPattern.kneeDominant,
      primaryMuscle: 'Quads',
      requiredEquipment: <EquipmentTag>[EquipmentTag.machines],
      priority: 50,
      isCompound: true,
      isBodyweight: false,
      defaultRepMin: 8,
      defaultRepMax: 12,
      defaultRestSeconds: 120,
      cues: 'Stay upright.',
      isCustom: true,
    );
    await db.exerciseDao.insertCustomExercise(customRef);
    await db.planDao.saveGeneratedPlan(
      const GeneratedPlan(
        name: 'Belt Squat Plan',
        splitType: SplitType.fullBody,
        environment: TrainingEnvironment.gym,
        daysPerWeek: 3,
        days: <GeneratedPlanDay>[
          GeneratedPlanDay(
            dayIndex: 0,
            label: 'Day A',
            exercises: <GeneratedPlanExercise>[
              GeneratedPlanExercise(
                sortOrder: 0,
                movementPattern: MovementPattern.kneeDominant,
                exerciseId: 'custom_belt_squat_ui',
                exerciseName: 'Custom Belt Squat',
                targetSets: 3,
                repMin: 8,
                repMax: 12,
                restSeconds: 120,
              ),
            ],
          ),
        ],
      ),
    );

    await tester.pumpWidget(_wrapWithRouter(db));
    await _pumpUntilFound(
      tester,
      find.byKey(const Key('filter_custom_only')),
    );

    // Filter to Custom only and open detail screen.
    await tester.tap(find.byKey(const Key('filter_custom_only')));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('Custom Belt Squat'));
    await tester.pumpAndSettle();

    // Archive the referenced exercise via the delete/archive confirmation dialog.
    ScaffoldMessenger.of(
      tester.element(find.byType(ExerciseDetailScreen)),
    ).clearSnackBars();
    await tester.pumpAndSettle();

    await tester.ensureVisible(
      find.byKey(const Key('exercise_detail_delete_button')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('exercise_detail_delete_button')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const Key('exercise_detail_confirm_delete_button')),
    );
    await tester.pumpAndSettle();

    // Stays on detail screen with Archived badge and Restore button.
    expect(find.byType(ExerciseDetailScreen), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(ExerciseDetailScreen),
        matching: find.text('Archived'),
      ),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('exercise_detail_restore_button')),
      findsOneWidget,
    );

    // Navigate back to library: hidden by default.
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Custom Belt Squat'), findsNothing);

    // Show Archived reveals it again.
    await tester.tap(find.byKey(const Key('filter_show_archived')));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Custom Belt Squat'), findsOneWidget);

    // Open and restore it.
    await tester.tap(find.text('Custom Belt Squat'));
    await tester.pumpAndSettle();
    ScaffoldMessenger.of(
      tester.element(find.byType(ExerciseDetailScreen)),
    ).clearSnackBars();
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const Key('exercise_detail_restore_button')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('exercise_detail_restore_button')));
    await tester.pumpAndSettle();

    final restored =
        await db.exerciseDao.getExerciseById('custom_belt_squat_ui');
    expect(restored, isNotNull);
    expect(restored!.isArchived, isFalse);
    expect(
      find.descendant(
        of: find.byType(ExerciseDetailScreen),
        matching: find.text('Archived'),
      ),
      findsNothing,
    );

    await _unmountAndFlush(tester);
  });

  testWidgets('custom exercise appears in ExerciseSwapSheet with Custom badge',
      (WidgetTester tester) async {
    const customPress = ExerciseItem(
      id: 'custom_incline_machine',
      name: 'Incline Machine Press',
      movementPattern: MovementPattern.horizontalPush,
      primaryMuscle: 'Chest',
      requiredEquipment: <EquipmentTag>[EquipmentTag.machines],
      priority: 65,
      isCompound: true,
      isBodyweight: false,
      defaultRepMin: 8,
      defaultRepMax: 12,
      defaultRestSeconds: 90,
      cues: 'Control the eccentric.',
      isCustom: true,
    );
    await db.exerciseDao.insertCustomExercise(customPress);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          catalogSyncProvider.overrideWith((Ref ref) async {}),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: ExerciseSwapSheet(
              movementPattern: MovementPattern.horizontalPush,
              currentExerciseId: 'barbell_bench_press',
              availableEquipment: kDefaultGymEquipment.toSet(),
            ),
          ),
        ),
      ),
    );

    await _pumpUntilFound(
      tester,
      find.byKey(const Key('swap_candidate_custom_incline_machine')),
    );

    expect(find.text('Incline Machine Press'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('swap_candidate_custom_incline_machine')),
        matching: find.text('Custom'),
      ),
      findsOneWidget,
    );

    await _unmountAndFlush(tester);
  });
}
