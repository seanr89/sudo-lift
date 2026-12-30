import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import '../domain/models/enums.dart';
import 'daos/backup_dao.dart';
import 'daos/exercise_dao.dart';
import 'daos/nutrition_dao.dart';
import 'daos/plan_dao.dart';
import 'daos/profile_dao.dart';
import 'daos/workout_dao.dart';
import 'tables.dart';

part 'app_database.g.dart';

@DriftDatabase(
  tables: <Type>[
    UserProfiles,
    WeightLogs,
    Exercises,
    WorkoutPlans,
    PlanDays,
    PlanExercises,
    WorkoutSessions,
    SessionExercises,
    LoggedSets,
    CalorieEntries,
  ],
  daos: <Type>[
    ProfileDao,
    ExerciseDao,
    PlanDao,
    WorkoutDao,
    NutritionDao,
    BackupDao,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());

  AppDatabase.forTesting(super.executor);

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (Migrator m) async {
          await m.createAll();
          await _createIndexes();
        },
        beforeOpen: (OpeningDetails details) async {
          await customStatement('PRAGMA foreign_keys = ON;');
        },
      );

  Future<void> _createIndexes() async {
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_logged_sets_exercise_completed '
      'ON logged_sets(exercise_id, completed_at DESC);',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_workout_sessions_status_started '
      'ON workout_sessions(status, started_at DESC);',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_calorie_entries_date '
      'ON calorie_entries(date_iso, created_at DESC);',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_weight_logs_recorded '
      'ON weight_logs(recorded_at DESC);',
    );
  }

  static QueryExecutor _openConnection() {
    return driftDatabase(
      name: 'sudo_lift_db',
      web: DriftWebOptions(
        sqlite3Wasm: Uri.parse('sqlite3.wasm'),
        driftWorker: Uri.parse('drift_worker.js'),
      ),
    );
  }
}
