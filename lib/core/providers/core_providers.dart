import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/app_database.dart';
import '../database/daos/backup_dao.dart';
import '../database/daos/exercise_dao.dart';
import '../database/daos/nutrition_dao.dart';
import '../database/daos/plan_dao.dart';
import '../database/daos/profile_dao.dart';
import '../database/daos/workout_dao.dart';
import '../domain/models/exercise_item.dart';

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
