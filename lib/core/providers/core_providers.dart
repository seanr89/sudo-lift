import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/app_database.dart';
import '../database/daos/backup_dao.dart';
import '../database/daos/exercise_dao.dart';
import '../database/daos/nutrition_dao.dart';
import '../database/daos/plan_dao.dart';
import '../database/daos/profile_dao.dart';
import '../database/daos/workout_dao.dart';
import '../database/exercise_seeder.dart';
import '../domain/models/exercise_item.dart';
import '../platform/backup_file_service.dart';
import '../platform/rest_notification_service.dart';
import '../platform/wakelock_service.dart';

final appDatabaseProvider = Provider<AppDatabase>((Ref ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

final profileDaoProvider = Provider<ProfileDao>((Ref ref) {
  return ref.watch(appDatabaseProvider).profileDao;
});

final exerciseDaoProvider = Provider<ExerciseDao>((Ref ref) {
  return ref.watch(appDatabaseProvider).exerciseDao;
});

final planDaoProvider = Provider<PlanDao>((Ref ref) {
  return ref.watch(appDatabaseProvider).planDao;
});

final workoutDaoProvider = Provider<WorkoutDao>((Ref ref) {
  return ref.watch(appDatabaseProvider).workoutDao;
});

final nutritionDaoProvider = Provider<NutritionDao>((Ref ref) {
  return ref.watch(appDatabaseProvider).nutritionDao;
});

final backupDaoProvider = Provider<BackupDao>((Ref ref) {
  return ref.watch(appDatabaseProvider).backupDao;
});

final activeProfileProvider = StreamProvider<UserProfile?>((Ref ref) {
  return ref.watch(profileDaoProvider).watchProfile();
});

final profileExistsProvider = Provider<AsyncValue<bool>>((Ref ref) {
  return ref.watch(activeProfileProvider).whenData(
        (UserProfile? profile) => profile != null,
      );
});

final allExercisesProvider = StreamProvider<List<ExerciseItem>>((Ref ref) {
  return ref.watch(exerciseDaoProvider).watchAllExercises();
});

final restNotificationServiceProvider = Provider<RestNotificationService>(
  (Ref ref) => createRestNotificationService(),
);

final wakelockServiceProvider = Provider<WakelockService>(
  (Ref ref) => createWakelockService(),
);

final backupFileServiceProvider = Provider<BackupFileService>(
  (Ref ref) => createBackupFileService(),
);

final catalogSyncProvider = FutureProvider<void>((Ref ref) async {
  final db = ref.watch(appDatabaseProvider);
  await ExerciseSeeder.syncIfNeeded(db);
});
