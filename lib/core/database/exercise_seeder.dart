import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

import '../domain/models/exercise_item.dart';
import 'app_database.dart';

/// Loads and idempotently syncs the bundled exercise catalog into Drift.
final class ExerciseSeeder {
  const ExerciseSeeder._();

  static const String defaultAssetPath = 'assets/data/exercises.json';

  /// Loads [assetPath] from Flutter's [rootBundle] and upserts it if needed.
  ///
  /// Returns the number of exercises upserted (`0` if already up to date).
  static Future<int> syncIfNeeded(
    AppDatabase db, {
    String assetPath = defaultAssetPath,
    bool force = false,
  }) async {
    final rawJson = await rootBundle.loadString(assetPath);
    return seedFromJsonString(db, rawJson, force: force);
  }

  /// Parses [rawJson] as an [ExerciseCatalog] and syncs it into [db].
  ///
  /// Suitable for pure database tests running without Flutter asset loading.
  static Future<int> seedFromJsonString(
    AppDatabase db,
    String rawJson, {
    bool force = false,
  }) async {
    final Object? decoded = jsonDecode(rawJson);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException(
        'Exercise catalog JSON root must be a JSON object.',
      );
    }
    final catalog = ExerciseCatalog.fromJson(decoded);
    return syncFromCatalog(db, catalog, force: force);
  }

  /// Batch-upserts [catalog] into [db] inside one transaction when the catalog
  /// version is newer than `user_profiles.catalog_version`, the `exercises`
  /// table is missing entries, or [force] is `true`.
  ///
  /// Using `insertOnConflictUpdate` preserves all existing exercise IDs and
  /// foreign key references from plans and workout logs.
  static Future<int> syncFromCatalog(
    AppDatabase db,
    ExerciseCatalog catalog, {
    bool force = false,
  }) async {
    return db.transaction(() async {
      final profile = await db.profileDao.getProfile();
      final knownIds = await db.exerciseDao.getKnownExerciseIds();
      final catalogIds = catalog.exercises.map((ExerciseItem e) => e.id).toSet();

      final hasMissingExercises = !knownIds.containsAll(catalogIds);
      final isVersionNewer = profile != null &&
          profile.catalogVersion < catalog.catalogVersion;

      if (!force && !hasMissingExercises && !isVersionNewer) {
        return 0;
      }

      await db.exerciseDao.upsertCatalogBatch(catalog.exercises);

      if (profile != null && profile.catalogVersion < catalog.catalogVersion) {
        await db.profileDao.updateCatalogVersion(catalog.catalogVersion);
      }

      return catalog.exercises.length;
    });
  }
}
