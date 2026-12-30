import 'package:drift/drift.dart';

import '../app_database.dart';
import '../tables.dart';

part 'profile_dao.g.dart';

@DriftAccessor(tables: <Type>[UserProfiles, WeightLogs])
class ProfileDao extends DatabaseAccessor<AppDatabase> with _$ProfileDaoMixin {
  ProfileDao(super.db);

  static const int activeProfileId = 1;

  Stream<UserProfile?> watchProfile() {
    return (select(userProfiles)
          ..where(($UserProfilesTable t) => t.id.equals(activeProfileId)))
        .watchSingleOrNull();
  }

  Future<UserProfile?> getProfile() {
    return (select(userProfiles)
          ..where(($UserProfilesTable t) => t.id.equals(activeProfileId)))
        .getSingleOrNull();
  }

  Future<void> upsertProfile(UserProfilesCompanion entry) {
    final normalized = entry.copyWith(id: const Value<int>(activeProfileId));
    return into(userProfiles).insertOnConflictUpdate(normalized);
  }

  Future<int> updateProfile(UserProfilesCompanion entry) {
    return (update(userProfiles)
          ..where(($UserProfilesTable t) => t.id.equals(activeProfileId)))
        .write(entry.copyWith(id: const Value<int>.absent()));
  }

  Future<int> updateCatalogVersion(int version) {
    return (update(userProfiles)
          ..where(($UserProfilesTable t) => t.id.equals(activeProfileId)))
        .write(UserProfilesCompanion(catalogVersion: Value<int>(version)));
  }

  /// Inserts a new body-weight log entry and atomically updates
  /// `user_profiles.weight_kg` and `user_profiles.updated_at` if a profile row
  /// exists.
  Future<int> insertWeightLog({
    required double weightKg,
    DateTime? recordedAt,
    String? note,
  }) {
    final timestamp = recordedAt ?? DateTime.now();
    return transaction(() async {
      final id = await into(weightLogs).insert(
        WeightLogsCompanion.insert(
          weightKg: weightKg,
          recordedAt: timestamp,
          note: Value<String?>(note),
        ),
      );

      final existingProfile = await getProfile();
      if (existingProfile != null) {
        await (update(userProfiles)
              ..where(($UserProfilesTable t) => t.id.equals(activeProfileId)))
            .write(
          UserProfilesCompanion(
            weightKg: Value<double>(weightKg),
            updatedAt: Value<DateTime>(timestamp),
          ),
        );
      }

      return id;
    });
  }

  Future<int> deleteWeightLog(int id) {
    return (delete(weightLogs)..where(($WeightLogsTable t) => t.id.equals(id)))
        .go();
  }

  Stream<List<WeightLog>> watchWeightLogs({int? limit}) {
    final query = select(weightLogs)
      ..orderBy(<OrderingTerm Function($WeightLogsTable)>[
        ($WeightLogsTable t) => OrderingTerm.desc(t.recordedAt),
        ($WeightLogsTable t) => OrderingTerm.desc(t.id),
      ]);
    if (limit != null) {
      query.limit(limit);
    }
    return query.watch();
  }

  Future<List<WeightLog>> getWeightLogs({int? limit}) {
    final query = select(weightLogs)
      ..orderBy(<OrderingTerm Function($WeightLogsTable)>[
        ($WeightLogsTable t) => OrderingTerm.desc(t.recordedAt),
        ($WeightLogsTable t) => OrderingTerm.desc(t.id),
      ]);
    if (limit != null) {
      query.limit(limit);
    }
    return query.get();
  }
}
