import 'dart:io';

import 'package:drift/native.dart';
import 'package:sudo_lift/core/database/app_database.dart';
import 'package:sudo_lift/core/database/exercise_seeder.dart';

/// Loads the real bundled `assets/data/exercises.json` from disk for VM tests.
Future<String> loadTestExerciseCatalogJson() {
  return File('assets/data/exercises.json').readAsString();
}

/// Creates a fresh in-memory Drift [AppDatabase] with foreign keys enabled.
///
/// When [seedExercises] is `true`, populates the `exercises` table from
/// `assets/data/exercises.json`.
Future<AppDatabase> createTestDatabase({bool seedExercises = true}) async {
  final db = AppDatabase.forTesting(NativeDatabase.memory());
  if (seedExercises) {
    final rawJson = await loadTestExerciseCatalogJson();
    await ExerciseSeeder.seedFromJsonString(db, rawJson);
  }
  return db;
}
