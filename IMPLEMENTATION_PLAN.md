# Sudo Lift — Detailed Implementation Plan

A local-first, single-device **Flutter + Drift (SQLite)** fitness application targeting **Android** (with a **Flutter Web** build for rapid local testing). Based on [flutter-android-fitness-app-architecture.md](./flutter-android-fitness-app-architecture.md) and finalized through architecture design review.

---

## 1. Confirmed Scope & Design Decisions

All architectural decisions below are locked in for v1:

| Area | Decision |
| :--- | :--- |
| **Targets & Packaging** | `android` (production, `com.sudolift.app`, `minSdk = 26`, local APK sideload) + `web` (testing only). No iOS/macOS/desktop targets. |
| **Local Storage** | **Drift (SQLite)** via `drift_flutter`: native background SQLite on Android; full `sqlite3.wasm` + `drift_worker.js` (OPFS/IndexedDB persistence) on Web. |
| **Platform Fallbacks & Debug Tools** | Clean `kIsWeb` adapters for Android-only plugins (notifications, wakelock, dynamic color) plus a `kDebugMode`-only **Seed Demo Data / Reset DB** panel in Profile. |
| **Architecture & Codegen** | 3-layer feature-first (`UI → Riverpod 3 Notifiers → Drift DAOs & Pure Dart Engines`). `build_runner` strictly for **Drift** only; hand-written **Riverpod 3** notifiers and **Dart 3** immutable models. |
| **Units & Biometrics** | Canonical **metric (`kg`, `cm`)** stored in SQLite; UI defaults to **Metric** with a `Metric ↔ Imperial` toggle in Onboarding and Profile. Body-weight updates write to `weight_logs` and recalculate calorie/macro targets automatically. |
| **Exercise Catalog & Equipment** | ~50 vetted strength exercises in `assets/data/exercises.json` with **stable string IDs** upserted into Drift on DB create/catalog-version bump. Editable equipment checklists saved separately for **Gym** and **Home** profiles. |
| **Routine Engine & Scheduling** | Deterministic movement-pattern engine supporting **2–6 training days/week** (`2–3` Full Body, `4` Upper/Lower, `5–6` Push/Pull/Legs) on a **sequential rotation**. Supports **one-session location override** on `Today`, **permanent Gym/Home plan switch** on `Plan`, and **single-exercise swaps** filtered by movement pattern. |
| **Set Logging & Progression** | Working sets only (`weight`, `reps`, `is_completed`), pre-filled from the last completed session for each exercise. **Double progression**: hitting `rep_max` on all working sets surfaces a next-session hint (`+2.5 kg` / `+5 lbs` for weighted exercises, `+1–2 reps` for bodyweight). |
| **Active Session & Rest Timer** | Immediate `in_progress` row in `workout_sessions` + immediate Drift writes per completed set for crash/OS-kill recovery. Timestamp-based rest timer (`rest_end_epoch_ms`), lazy `POST_NOTIFICATIONS` request on first workout start, `exactAllowWhileIdle → inexactAllowWhileIdle` notification fallback, and optional **wakelock** (default ON during active workouts). |
| **Navigation & History** | 4 persistent bottom-nav tabs (`Today`, `Plan`, `Calories`, `Profile`) + full-screen `Active Workout` route. Recent workout history & exercise PRs live under `Today`; body-weight trend lives under `Profile`. |
| **Nutrition Logging** | Quick logging of **calories + protein** while displaying full calculated protein/fat/carb targets. Supports date switching (view/edit/delete past days), **"Quick Repeat"** chips from recent entries, and 3 goal presets (`Cut -400`, `Maintain 0`, `Lean Bulk +300`). |
| **Backup & Restore** | **Versioned JSON Export & Import** via `file_picker` (Android Storage Access Framework + Web download/upload). Import validates the entire payload first, previews summary counts, and executes an **atomic full replace** in one SQLite transaction. |
| **Theming** | **System / Light / Dark** mode selector (default `System`) with Android 12+ Material You `dynamic_color` and a high-contrast teal/emerald Material 3 fallback seed for Web and Android 8–11. |
| **Verification Strategy** | Automated **unit tests** (pure Dart engines), **Drift in-memory SQLite tests**, and **Flutter widget tests** per phase, plus structured **Chrome Web** and **Android device/emulator** verification checklists. |

---

## 2. Project Setup, Toolchain & Dependencies

### 2.1 Verified Development Environment
- **Flutter:** `3.50.1` (stable) / **Dart:** `3.14.0`
- **Android SDK:** API 36/37 (`build-tools 36.0.0`, OpenJDK 21 configured in Flutter)
- **Web Browser:** Google Chrome available (`flutter run -d chrome`)
- **Toolchain Note:** `flutter doctor` reported two `adb` binaries (`/Users/seanrafferty/Library/Android/sdk/platform-tools/adb` and `/opt/homebrew/.../adb`). Before physical Android device testing, ensure `PATH` prioritizes the Android SDK `platform-tools` binary to avoid daemon restarts.

### 2.2 Scaffolding Command (Phase 0)
Run inside the repository root (`/Users/seanrafferty/Documents/development/repos/sudo-lift`):

```bash
flutter create \
  --platforms=android,web \
  --org com.sudolift \
  --project-name sudo_lift \
  --description "Local-first Android strength & calorie tracker" \
  .
```

> **Note:** Preserve existing `README.md`, `.gitignore`, `flutter-android-fitness-app-architecture.md`, and `IMPLEMENTATION_PLAN.md` when scaffolding. Update `android/app/build.gradle.kts` so `applicationId = "com.sudolift.app"` and `minSdk = 26`.

### 2.3 Dependency Matrix (`pubspec.yaml`)

```yaml
dependencies:
  flutter:
    sdk: flutter
  flutter_riverpod: ^3.5.0        # State management & DI (hand-written Notifiers)
  drift: ^2.35.4                  # Type-safe reactive SQLite ORM
  drift_flutter: ^0.3.1           # Native Android SQLite + Web WASM connection helper
  sqlite3_flutter_libs: ^0.5.40   # Bundled native SQLite binary for Android
  go_router: ^18.1.4              # Declarative navigation + StatefulShellRoute tabs
  dynamic_color: ^2.1.0           # Android 12+ Material You dynamic color scheme
  flutter_local_notifications: ^23.2.0  # Locked-screen Android rest timer alerts
  timezone: ^0.10.0               # TZDateTime scheduling for local notifications
  wakelock_plus: ^1.6.1           # Optional keep-screen-on during active workouts
  file_picker: ^13.3.0            # Android SAF + Web download/upload for JSON backup
  intl: ^0.20.2                   # Locale-aware date & number formatting
  collection: ^1.19.1             # Collection utilities for pure-Dart engines

dev_dependencies:
  flutter_test:
    sdk: flutter
  flutter_lints: ^6.0.0
  drift_dev: ^2.35.3              # Drift table/DAO code generation ONLY
  build_runner: ^2.16.2
```

*(Exact patch versions will be resolved by `flutter pub get` against Dart 3.14 / Flutter 3.50.1 during Phase 0.)*

### 2.4 Android-Specific Configuration
1. **`android/app/build.gradle.kts`**
   - `applicationId = "com.sudolift.app"`
   - `minSdk = 26` (Android 8.0+ gives native notification channels, adaptive icons, and modern SAF without legacy workarounds)
   - Enable core library desugaring (`isCoreLibraryDesugaringEnabled = true` + `coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.5")`) required by `flutter_local_notifications`.
   - `multiDexEnabled = true`
2. **`android/app/src/main/AndroidManifest.xml`**
   - Add `<uses-permission android:name="android.permission.POST_NOTIFICATIONS" />` (requested at runtime lazily when the user starts their first workout on Android 13+).
   - Add `<uses-permission android:name="android.permission.VIBRATE" />`.
   - **No** `READ_EXTERNAL_STORAGE` / `WRITE_EXTERNAL_STORAGE` needed — `file_picker` uses Android's Storage Access Framework natively.
   - **No** `USE_EXACT_ALARM` permission needed — avoid Play Store restrictions and Android 14+ mandatory Settings detours.
   - Set `android:label="Sudo Lift"`.

### 2.5 Web Testing Configuration (Drift WASM)
1. Download matching `sqlite3.wasm` (from `sqlite3.dart` releases) and `drift_worker.js` (from `drift` releases matching the resolved `drift` / `sqlite3` versions) into `web/`:
   ```text
   web/
   ├── index.html
   ├── manifest.json
   ├── sqlite3.wasm
   └── drift_worker.js
   ```
2. Add a helper run command (documented in `README.md`) that passes COOP/COEP headers so Chrome uses fast **OPFS** storage (and gracefully falls back to IndexedDB if omitted):
   ```bash
   flutter run -d chrome \
     --web-header=Cross-Origin-Opener-Policy=same-origin \
     --web-header=Cross-Origin-Embedder-Policy=require-corp
   ```

---

## 3. Architecture & Directory Structure

### 3.1 Layered Architecture

```mermaid
flowchart TB
    UI["UI Layer (Material 3 Screens & Widgets)"]
    State["State & Logic Layer (Riverpod 3 Notifiers / StreamProviders)"]
    Engines["Pure-Dart Domain Engines\n(CalorieCalculator, RoutineEngine, ProgressionEngine, BackupCodec)"]
    Data["Data Layer (Drift AppDatabase & DAOs)"]
    Platform["Platform Adapters (kIsWeb vs Android)\n(RestNotificationService, WakelockService, BackupFileService)"]

    UI --> State
    State --> Engines
    State --> Data
    State --> Platform
```

### 3.2 Feature-First Folder Layout

```text
assets/
└── data/
    └── exercises.json                        # ~50 vetted strength exercises with stable string IDs

lib/
├── main.dart                                 # ProviderScope bootstrap, timezone init, theme wrapper
├── app.dart                                  # MaterialApp.router + DynamicColorBuilder + ThemeMode
├── core/
│   ├── database/
│   │   ├── app_database.dart                 # @DriftDatabase, drift_flutter setup, migrations, catalog sync
│   │   ├── app_database.g.dart               # Generated by drift_dev
│   │   ├── tables.dart                       # All 9 Drift table definitions + enum converters
│   │   ├── exercise_seeder.dart              # Loads assets/data/exercises.json & upserts by catalogVersion
│   │   └── daos/
│   │       ├── profile_dao.dart              # User profile & weight_logs CRUD + streams
│   │       ├── exercise_dao.dart             # Catalog queries by pattern/equipment
│   │       ├── plan_dao.dart                 # Active plan creation, archiving, swaps, rotation advance
│   │       ├── workout_dao.dart              # In-progress session recovery, set logging, history & PRs
│   │       ├── nutrition_dao.dart            # Daily calorie entries, date totals, Quick-Repeat distinct query
│   │       └── backup_dao.dart               # Full DB export read + atomic transactional restore + reset
│   ├── domain/
│   │   ├── models/
│   │   │   ├── enums.dart                    # BiologicalSex, ActivityLevel, FitnessGoal, UnitSystem, etc.
│   │   │   ├── exercise_item.dart            # Pure Dart exercise model (JSON <-> Drift)
│   │   │   ├── nutrition_targets.dart        # BMR, TDEE, targetCalories, proteinG, fatG, carbsG
│   │   │   ├── generated_plan.dart           # Pure Dart plan output from RoutineEngine
│   │   │   ├── progression_hint.dart         # Suggested weight/rep target + reason banner
│   │   │   └── backup_payload.dart           # Versioned JSON backup DTO + validation result
│   │   ├── unit_converter.dart               # kg<->lbs, cm<->ft/in, display formatting
│   │   └── backup_codec.dart                 # Encode/decode + schema & referential validation
│   ├── platform/
│   │   ├── rest_notification_service.dart    # Abstract interface + Android / Web implementations
│   │   ├── wakelock_service.dart             # Safe wakelock wrapper (no-op on Web)
│   │   └── backup_file_service.dart          # file_picker SAF (Android) + browser download/upload (Web)
│   ├── providers/
│   │   └── core_providers.dart               # appDatabaseProvider, platform services, activeProfileProvider
│   ├── router/
│   │   └── app_router.dart                   # go_router: /onboarding, 4-tab shell, /workout/:id, /history/:id
│   └── theme/
│       └── app_theme.dart                    # Material 3 Light/Dark themes + DynamicColor fallback seed
└── features/
    ├── onboarding/
    │   ├── onboarding_controller.dart        # Multi-step validation, creates profile + weight log + first plan
    │   └── onboarding_screen.dart            # 3-step stepper: Biometrics -> Goal & Schedule -> Equipment
    ├── today/
    │   ├── today_providers.dart              # Next workout, in-progress session, today nutrition summary, recent history
    │   ├── today_screen.dart                 # Hub: Resume/Start workout, one-session Gym/Home toggle, Calories card, Recent history
    │   └── session_detail_screen.dart        # Completed workout log viewer + exercise PR badges
    ├── plan/
    │   ├── routine_engine.dart               # Pure Dart deterministic split + exercise selector + override resolver
    │   ├── plan_providers.dart               # Active plan stream + Gym/Home switch + exercise swap actions
    │   ├── plan_screen.dart                  # Weekly split days, Gym/Home switch, Regenerate plan
    │   └── exercise_swap_sheet.dart          # Bottom sheet listing valid movement-pattern alternatives
    ├── workouts/
    │   ├── progression_engine.dart           # Pure Dart double-progression & pre-fill calculator
    │   ├── active_session_controller.dart    # Live session state, immediate Drift writes, rest timer ticker
    │   ├── workout_screen.dart               # Exercise cards, cues, pre-filled sets, progression hints, Finish/Discard
    │   └── rest_timer_bar.dart               # Persistent countdown bar (-15s / +15s / Skip)
    ├── nutrition/
    │   ├── calorie_calculator.dart           # Pure Dart Mifflin-St Jeor + macro engine
    │   ├── nutrition_providers.dart          # Selected date, entries stream, Quick-Repeat chips, CRUD actions
    │   ├── nutrition_screen.dart             # Date switcher, macro target cards, Quick-Repeat chips, log list
    │   └── meal_entry_sheet.dart             # Fast Add/Edit meal bottom sheet (label, kcal, protein)
    └── profile/
        ├── profile_providers.dart            # Profile edits, weight logs, theme/unit/wakelock toggles, backup actions
        ├── profile_screen.dart               # Biometrics, unit/theme/wakelock settings, equipment checklists, backup/restore
        ├── equipment_editor_sheet.dart       # Edit Gym or Home equipment checkboxes
        ├── weight_history_card.dart          # Log new weight + recent trend list/sparkline
        └── debug_tools_card.dart             # kDebugMode-only: Seed Demo Data & Wipe/Reset DB

test/
├── unit/
│   ├── calorie_calculator_test.dart
│   ├── unit_converter_test.dart
│   ├── routine_engine_test.dart
│   ├── progression_engine_test.dart
│   └── backup_codec_test.dart
├── database/
│   ├── test_database_helper.dart             # In-memory Drift DB (NativeDatabase.memory()) + test JSON seed
│   ├── exercise_seeder_test.dart
│   ├── plan_and_workout_dao_test.dart
│   ├── nutrition_and_profile_dao_test.dart
│   └── backup_restore_test.dart
└── widget/
    ├── onboarding_flow_test.dart
    ├── today_and_plan_test.dart
    ├── calories_screen_test.dart
    └── active_workout_test.dart
```

---

## 4. Local Database Schema (Drift / SQLite)

### 4.1 Database Connection & Testing Setup
- `AppDatabase` exposes two constructors:
  - `AppDatabase()` using `driftDatabase(name: 'sudo_lift_db', web: DriftWebOptions(sqlite3Wasm: Uri.parse('sqlite3.wasm'), driftWorker: Uri.parse('drift_worker.js')))`.
  - `AppDatabase.forTesting(QueryExecutor executor)` for `NativeDatabase.memory()` in automated tests.
- `MigrationStrategy.beforeOpen` runs `PRAGMA foreign_keys = ON;`.
- `schemaVersion = 1`.
- Catalog sync runs on app startup via `ExerciseSeeder.syncIfNeeded(db)`: compares `kBundledCatalogVersion` against `user_profiles.catalog_version` (or an internal `app_meta` key / exercise count) and performs a batch `insertOnConflictUpdate` inside a single transaction so existing exercise IDs referenced by plans/logs are never broken when new exercises are added later.

### 4.2 Relational Tables (`lib/core/database/tables.dart`)

#### 1. `user_profiles` (single active row, `id = 1`)
| Column | SQLite Type | Constraints / Notes |
| :--- | :--- | :--- |
| `id` | `INTEGER` | PK (always `1` in v1) |
| `age` | `INTEGER` | Validated `14..100` |
| `sex` | `TEXT` | Enum: `'male'`, `'female'` |
| `height_cm` | `REAL` | Canonical metric (`120..250`) |
| `weight_kg` | `REAL` | Canonical metric (`30..300`); updated whenever a `weight_logs` row is added |
| `activity_level` | `TEXT` | Enum: `'sedentary'`, `'lightly_active'`, `'moderately_active'`, `'very_active'` |
| `goal` | `TEXT` | Enum: `'cut'`, `'maintain'`, `'lean_bulk'` |
| `days_per_week` | `INTEGER` | `2..6` |
| `active_environment` | `TEXT` | Enum: `'gym'`, `'home'` |
| `gym_equipment_json` | `TEXT` | JSON array of equipment tag strings |
| `home_equipment_json` | `TEXT` | JSON array of equipment tag strings |
| `unit_system` | `TEXT` | Enum: `'metric'` (default), `'imperial'` |
| `theme_mode` | `TEXT` | Enum: `'system'` (default), `'light'`, `'dark'` |
| `wakelock_enabled` | `INTEGER` (bool) | Default `true` |
| `catalog_version` | `INTEGER` | Tracks last synced `exercises.json` version |
| `updated_at` | `INTEGER` (DateTime) | Epoch millis |

#### 2. `weight_logs`
| Column | SQLite Type | Constraints / Notes |
| :--- | :--- | :--- |
| `id` | `INTEGER` | PK autoIncrement |
| `weight_kg` | `REAL` | Canonical metric |
| `recorded_at` | `INTEGER` (DateTime) | Indexed descending for history list & sparkline |
| `note` | `TEXT` | Nullable |

#### 3. `exercises` (pre-seeded catalog)
| Column | SQLite Type | Constraints / Notes |
| :--- | :--- | :--- |
| `id` | `TEXT` | PK — stable snake_case ID (e.g. `'barbell_back_squat'`) |
| `name` | `TEXT` | Display name |
| `movement_pattern` | `TEXT` | `'horizontal_push'`, `'vertical_push'`, `'horizontal_pull'`, `'vertical_pull'`, `'knee_dominant'`, `'hip_hinge'`, `'core'`, `'biceps'`, `'triceps'` |
| `primary_muscle` | `TEXT` | Display label (e.g. `'Quads'`, `'Chest'`, `'Lats'`) |
| `required_equipment_json` | `TEXT` | JSON array of required tags (e.g. `["barbell"]` or `["dumbbells","bench"]`, `["bodyweight"]`) |
| `priority` | `INTEGER` | Higher = preferred when multiple exercises satisfy available equipment |
| `is_compound` | `INTEGER` (bool) | Drives rep range & rest defaults |
| `is_bodyweight` | `INTEGER` (bool) | Drives rep-based vs weight-based progression |
| `default_rep_min` | `INTEGER` | e.g. `6` or `8` or `10` |
| `default_rep_max` | `INTEGER` | e.g. `8` or `10` or `12` |
| `default_rest_seconds` | `INTEGER` | e.g. `150` compound, `90` accessory, `60` core |
| `cues` | `TEXT` | Short 1–2 sentence form cues shown in Active Workout |

#### 4. `workout_plans`
| Column | SQLite Type | Constraints / Notes |
| :--- | :--- | :--- |
| `id` | `INTEGER` | PK autoIncrement |
| `name` | `TEXT` | e.g. `'Upper / Lower (Gym)'` |
| `split_type` | `TEXT` | `'full_body'`, `'upper_lower'`, `'ppl'` |
| `environment` | `TEXT` | `'gym'`, `'home'` |
| `days_per_week` | `INTEGER` | `2..6` |
| `next_day_index` | `INTEGER` | `0..planDays.length - 1`; advances sequentially on workout completion |
| `is_active` | `INTEGER` (bool) | Exactly one active plan; older plans archived (`false`) |
| `created_at` | `INTEGER` (DateTime) | Creation timestamp |

#### 5. `plan_days`
| Column | SQLite Type | Constraints / Notes |
| :--- | :--- | :--- |
| `id` | `INTEGER` | PK autoIncrement |
| `plan_id` | `INTEGER` | FK → `workout_plans.id` (CASCADE) |
| `day_index` | `INTEGER` | `0`-based order within the rotation |
| `label` | `TEXT` | e.g. `'Full Body A'`, `'Upper A'`, `'Push'` |

#### 6. `plan_exercises`
| Column | SQLite Type | Constraints / Notes |
| :--- | :--- | :--- |
| `id` | `INTEGER` | PK autoIncrement |
| `plan_day_id` | `INTEGER` | FK → `plan_days.id` (CASCADE) |
| `sort_order` | `INTEGER` | `0`-based display order |
| `movement_pattern` | `TEXT` | Stored on the slot so swaps & Gym/Home overrides preserve balance |
| `exercise_id` | `TEXT` | FK → `exercises.id` |
| `target_sets` | `INTEGER` | Default `3` |
| `rep_min` | `INTEGER` | Target rep range floor |
| `rep_max` | `INTEGER` | Target rep range ceiling |
| `rest_seconds` | `INTEGER` | Default rest duration |

#### 7. `workout_sessions`
| Column | SQLite Type | Constraints / Notes |
| :--- | :--- | :--- |
| `id` | `INTEGER` | PK autoIncrement |
| `plan_id` | `INTEGER` | Nullable FK → `workout_plans.id` (SET NULL) |
| `plan_day_id` | `INTEGER` | Nullable FK → `plan_days.id` (SET NULL) |
| `day_label` | `TEXT` | Snapshot of day name (e.g. `'Upper A'`) so history survives plan regeneration |
| `environment_used` | `TEXT` | `'gym'` or `'home'` (records whether a one-session override was used) |
| `status` | `TEXT` | `'in_progress'`, `'completed'`, `'discarded'` |
| `started_at` | `INTEGER` (DateTime) | Indexed |
| `completed_at` | `INTEGER` (DateTime) | Nullable |
| `rest_end_epoch_ms` | `INTEGER` | Nullable — persisted timestamp for lock-screen & process-kill survival |

#### 8. `session_exercises` *(normalized snapshot for crash recovery & one-session overrides)*
| Column | SQLite Type | Constraints / Notes |
| :--- | :--- | :--- |
| `id` | `INTEGER` | PK autoIncrement |
| `session_id` | `INTEGER` | FK → `workout_sessions.id` (CASCADE) |
| `sort_order` | `INTEGER` | Order within this session |
| `movement_pattern` | `TEXT` | Slot pattern |
| `exercise_id` | `TEXT` | FK → `exercises.id` |
| `target_sets` | `INTEGER` | Copied from `plan_exercises` at session start |
| `rep_min` | `INTEGER` | Copied from `plan_exercises` |
| `rep_max` | `INTEGER` | Copied from `plan_exercises` |
| `rest_seconds` | `INTEGER` | Copied from `plan_exercises` |

> **Why `session_exercises` matters:** When a user toggles "Train at Home today" (one-session override) or swaps an exercise mid-workout, writing the resolved exercise list into `session_exercises` means OS process death restores the exact session intact without mutating the saved `plan_exercises` template.

#### 9. `logged_sets`
| Column | SQLite Type | Constraints / Notes |
| :--- | :--- | :--- |
| `id` | `INTEGER` | PK autoIncrement |
| `session_id` | `INTEGER` | FK → `workout_sessions.id` (CASCADE) |
| `session_exercise_id` | `INTEGER` | FK → `session_exercises.id` (CASCADE) |
| `exercise_id` | `TEXT` | FK → `exercises.id` (denormalized + indexed with `completed_at` for fast progression & PR queries) |
| `set_number` | `INTEGER` | `1`-based working set index |
| `weight_kg` | `REAL` | `0.0` for pure bodyweight exercises |
| `reps` | `INTEGER` | `>= 0` |
| `is_completed` | `INTEGER` (bool) | Persisted immediately on tap |
| `completed_at` | `INTEGER` (DateTime) | Nullable |

#### 10. `calorie_entries`
| Column | SQLite Type | Constraints / Notes |
| :--- | :--- | :--- |
| `id` | `INTEGER` | PK autoIncrement |
| `date_iso` | `TEXT` | `'YYYY-MM-DD'` local calendar date (indexed) |
| `label` | `TEXT` | e.g. `'Chicken & rice bowl'`, `'Whey shake'` |
| `calories` | `INTEGER` | `>= 0` |
| `protein_g` | `INTEGER` | `>= 0` |
| `created_at` | `INTEGER` (DateTime) | Used for ordering & Quick-Repeat recency |

### 4.3 Indexes & Transaction Guarantees
- Indexes:
  - `idx_logged_sets_exercise_completed ON logged_sets(exercise_id, completed_at DESC)` — powers instant pre-fill, progressive overload hints, and PR detection.
  - `idx_workout_sessions_status_started ON workout_sessions(status, started_at DESC)` — powers instant resume detection and recent history.
  - `idx_calorie_entries_date ON calorie_entries(date_iso, created_at DESC)` — powers fast daily totals and Quick-Repeat queries.
  - `idx_weight_logs_recorded ON weight_logs(recorded_at DESC)`.
- Transactions:
  - Plan generation / permanent Gym-Home switch (`archive old plan + insert plan + days + exercises`) runs in a single `db.transaction()`.
  - Starting a workout (`insert workout_session + session_exercises + pre-filled uncompleted logged_sets`) runs in a single `db.transaction()`.
  - Finishing a workout (`mark session completed + advance workout_plans.next_day_index`) runs in a single `db.transaction()`.
  - JSON Restore (`delete all user tables + insert restored rows`) runs in a single `db.transaction()`.

---

## 5. Pure-Dart Core Engines

All modules under `lib/core/domain/`, `lib/features/nutrition/calorie_calculator.dart`, `lib/features/plan/routine_engine.dart`, and `lib/features/workouts/progression_engine.dart` have **zero Flutter or Drift imports**.

### 5.1 Calorie & Macro Engine (`calorie_calculator.dart`)
1. **BMR (Mifflin–St Jeor):**
   - Male: `(10 * weightKg) + (6.25 * heightCm) - (5 * age) + 5`
   - Female: `(10 * weightKg) + (6.25 * heightCm) - (5 * age) - 161`
2. **TDEE:** `BMR * multiplier`:
   - `sedentary`: `1.2`
   - `lightlyActive`: `1.375`
   - `moderatelyActive`: `1.55`
   - `veryActive`: `1.725`
3. **Goal Offset & Safe Floor:**
   - `cut`: `-400 kcal`
   - `maintain`: `0 kcal`
   - `leanBulk`: `+300 kcal`
   - Round target calories to the nearest `50 kcal`: `((raw / 50).round() * 50)`.
   - Clamp to safe minimum floor (`1500 kcal` male, `1200 kcal` female) so extreme inputs never output unsafe targets.
4. **Strength Macros:**
   - `proteinG = (weightKg * 1.8).round()` (`proteinKcal = proteinG * 4`)
   - `fatG = ((targetCalories * 0.25) / 9).round()` (`fatKcal = fatG * 9`)
   - `carbsG = max(0, ((targetCalories - proteinKcal - fatKcal) / 4).round())`

### 5.2 Unit Converter (`unit_converter.dart`)
- `1 kg = 2.2046226218 lbs`, `1 inch = 2.54 cm`, `1 ft = 12 in`.
- Weight formatting: Metric displays to nearest `0.5 kg` (dropping `.0`, e.g. `82.5 kg` or `80 kg`); Imperial displays to nearest `1 lb` (or `0.5 lb` if entered).
- Input parsing converts Imperial user input to canonical `kg` / `cm` before persistence.

### 5.3 Exercise Catalog & Routine Engine (`routine_engine.dart`)
1. **Equipment Tag Taxonomy:**
   - `bodyweight` (always implicitly available — guaranteed fallback so every movement pattern resolves even if all checkboxes are cleared)
   - `barbell`, `dumbbells`, `machines`, `cables`, `bench`, `pullup_bar`, `resistance_bands`, `dip_bars`
   - **Default Gym checklist:** `barbell`, `dumbbells`, `machines`, `cables`, `bench`, `pullup_bar`, `dip_bars`
   - **Default Home checklist:** `bodyweight`, `dumbbells`, `resistance_bands`, `pullup_bar`
2. **Bundled Catalog (`assets/data/exercises.json`, ~50 exercises):**
   - Covers every primary movement pattern (`horizontal_push`, `vertical_push`, `horizontal_pull`, `vertical_pull`, `knee_dominant`, `hip_hinge`, `core`) plus `biceps` and `triceps` accessories across:
     - Gym Barbell / Machine / Cable priority tiers (e.g., `barbell_back_squat`, `leg_press`, `barbell_bench_press`, `lat_pulldown`, `cable_row`, `barbell_rdl`)
     - Dumbbell / Bench tiers (e.g., `db_goblet_squat`, `db_bulgarian_split_squat`, `db_bench_press`, `db_overhead_press`, `db_one_arm_row`, `db_rdl`)
     - Band / Pull-up Bar / Bodyweight tiers (e.g., `pull_up`, `band_lat_pulldown`, `push_up`, `pike_push_up`, `inverted_row`, `band_row`, `bodyweight_split_squat`, `single_leg_glute_bridge`, `plank`, `dead_bug`)
   - **Invariant verified by unit tests:** Every movement pattern has at least 2 distinct exercises playable with `bodyweight` alone, ensuring zero missing slots for any equipment configuration.
3. **Split Templates (Sequential Rotation, `days_per_week = 2..6`):**
   - **2–3 days/week (`full_body`):** 2 alternating templates (`Full Body A`, `Full Body B` — or `A / B / C` for 3 days):
     - Each day hits all 6 primary patterns (`knee_dominant`, `horizontal_push`, `horizontal_pull`, `hip_hinge`, `vertical_push` or `vertical_pull`, `core`) with variety across A/B/C by down-ranking exercises already selected on Day A when filling Day B/C.
   - **4 days/week (`upper_lower`):** 4 templates (`Upper A`, `Lower A`, `Upper B`, `Lower B`):
     - Upper: `horizontal_push`, `horizontal_pull`, `vertical_push`, `vertical_pull`, `biceps`, `triceps`
     - Lower: `knee_dominant`, `hip_hinge`, secondary `knee_dominant`, secondary `hip_hinge`, `core`
   - **5–6 days/week (`ppl`):** 3 templates (`Push`, `Pull`, `Legs`) rotating continuously (`Push → Pull → Legs → Push → ...`):
     - Push: primary `horizontal_push`, `vertical_push`, secondary `horizontal_push`, `triceps`, `core`
     - Pull: `vertical_pull`, `horizontal_pull`, secondary `horizontal_pull`, `biceps`
     - Legs: primary `knee_dominant`, `hip_hinge`, secondary `knee_dominant`, secondary `hip_hinge`, `core`
4. **Deterministic Selection & Overrides:**
   - `generatePlan(daysPerWeek, environment, availableEquipment, catalog)` returns a pure `GeneratedPlan`.
   - `resolveDayForEquipment(planDay, availableEquipment, catalog)` powers the **one-session "Train at Home / Gym today"** override on `Today`: keeps any exercise whose `required_equipment` is satisfied, and deterministically substitutes incompatible ones with the highest-priority compatible exercise sharing the same `movement_pattern`.
   - `listSwapCandidates(movementPattern, currentExerciseId, availableEquipment, catalog)` powers the **Exercise Swap** bottom sheet.

### 5.4 Double Progression & Pre-Fill Engine (`progression_engine.dart`)
- Inputs: `exercise`, `targetSets`, `repMin`, `repMax`, `lastCompletedSets` (from the most recent `completed` session containing `exercise.id`), `unitSystem`.
- **Pre-fill logic:**
  - If `lastCompletedSets` is empty: pre-fill `weightKg = 0` (user enters starting weight; bodyweight stays `0`), `reps = repMin`.
  - If `lastCompletedSets` exists: pre-fill each set `i` with the matching set's `weightKg` and `reps` (or the last set's values if `targetSets` increased).
- **Progression hint logic:**
  - Trigger condition: `lastCompletedSets.length >= targetSets` AND every set has `isCompleted == true` AND `reps >= repMax`.
  - Weighted exercise (`!isBodyweight`): suggest `lastWeight + 2.5 kg` (Metric) or `lastWeight + 5 lbs (~2.27 kg)` (Imperial) at `repMin`, with hint banner: *"Hit top reps last time — try +2.5 kg (+5 lbs)"*.
  - Bodyweight exercise (`isBodyweight`): suggest `lastReps + 1` (or `+2` for high-rep core/bodyweight), with hint banner: *"Hit target reps — try +1–2 reps per set"*.
  - Otherwise: show neutral reference *"Last session: 3×8 @ 60 kg — aim to beat reps"*.

---

## 6. JSON Backup & Restore Specification

### 6.1 Payload Format (`backup_version = 1`)
```json
{
  "backup_version": 1,
  "app": "sudo_lift",
  "exported_at_iso": "2026-12-28T18:55:00.000Z",
  "data": {
    "user_profile": { "...": "..." },
    "weight_logs": [ ... ],
    "workout_plans": [ ... ],
    "plan_days": [ ... ],
    "plan_exercises": [ ... ],
    "workout_sessions": [ ... ],
    "session_exercises": [ ... ],
    "logged_sets": [ ... ],
    "calorie_entries": [ ... ]
  }
}
```
*(The static bundled `exercises` table is not overwritten by user backups; instead, restore validates that every referenced `exercise_id` exists in the bundled catalog, flagging an actionable validation error if corrupted or from a newer incompatible app version.)*

### 6.2 Export & Import Flow
- **Export:**
  1. `BackupDao.readAllUserData()` snapshots all user tables inside a read transaction.
  2. `BackupCodec.encode(snapshot)` produces pretty-printed UTF-8 JSON bytes.
  3. `BackupFileService.saveJson(fileName: 'sudo-lift-backup-YYYY-MM-DD.json', bytes: bytes)` calls `FilePicker.platform.saveFile(...)` — opens Android SAF picker on device and triggers browser download on Web.
  - **Web UX constraint:** Keep async work fast before invoking `saveFile` (or pre-prepare bytes) so browser popup/download gesture restrictions never block the download.
- **Import:**
  1. `BackupFileService.pickJson()` calls `FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['json'], withData: true)`.
  2. `BackupCodec.decodeAndValidate(bytes, knownExerciseIds)` parses and validates structure, `backup_version <= 1`, required fields, and foreign key consistency.
  3. UI shows confirmation dialog summarizing the backup (export timestamp, workout session count, calorie entry count, profile weight/goal) and warning that current data will be replaced.
  4. On confirm, `BackupDao.atomicReplaceAll(payload)` clears user tables and inserts all restored rows inside one `db.transaction(...)`, then invalidates Riverpod providers.

---

## 7. Platform Adapters, Navigation & UI Flows

### 7.1 Platform Adapters (`lib/core/platform/`)
| Adapter | Android Implementation | Web Implementation (`kIsWeb`) |
| :--- | :--- | :--- |
| `RestNotificationService` | `flutter_local_notifications` with `rest_timer_channel` (high importance, sound + vibration). Requests `POST_NOTIFICATIONS` lazily on first workout start. Schedules via `zonedSchedule` using `exactAllowWhileIdle` if permitted, falling back to `inexactAllowWhileIdle`. Cancels on Skip/Finish. | No-op OS notification; triggers an in-app snackbar/banner alert when the foreground countdown hits `00:00`. |
| `WakelockService` | Delegates to `WakelockPlus.enable()` / `disable()`. | Safe no-op (prevents unhandled web permission errors). |
| `BackupFileService` | `FilePicker.platform.saveFile(bytes: ...)` (Android SAF) + `pickFiles(withData: true)`. | `FilePicker.platform.saveFile(bytes: ...)` (browser download) + `pickFiles(withData: true)`. |

### 7.2 Navigation (`go_router`)
- **Redirect Guard:** Watches `profileExistsProvider`:
  - If no `user_profiles` row exists → redirect to `/onboarding`.
  - Once onboarded, `/onboarding` redirects to `/today`.
- **Routes:**
  - `/onboarding` — 3-step setup wizard.
  - `StatefulShellRoute.indexedStack` (4 bottom-nav tabs):
    1. `/today` (`TodayScreen`)
       - Nested push route: `/today/history/:sessionId` (`SessionDetailScreen`)
    2. `/plan` (`PlanScreen`)
    3. `/calories` (`NutritionScreen`)
    4. `/profile` (`ProfileScreen`)
  - `/workout/:sessionId` (`WorkoutScreen`, root navigator — hides bottom nav during live lifting).

### 7.3 Key Screen UX Specifications
1. **Onboarding (`/onboarding`):**
   - Step 1: Age, Sex (`Male` / `Female` with concise note: *"Used only for the Mifflin–St Jeor BMR formula"*), Height, Weight, Unit toggle (`Metric` / `Imperial`).
   - Step 2: Activity Level (4 descriptions), Goal (`Cut -400 kcal`, `Maintain`, `Lean Bulk +300 kcal`), Training Days/Week (`2–6` slider/segmented control).
   - Step 3: Primary Training Location (`Gym` / `Home`) + editable equipment checkboxes, plus a live preview of generated split type & daily calorie/protein target.
   - Finish: Atomically saves `user_profiles`, initial `weight_logs` row, and first generated `workout_plans` row → navigates to `/today`.
2. **Today (`/today`):**
   - **Active Session Banner (conditional):** If an `in_progress` session exists, shows a prominent *"Resume Workout"* card at the top.
   - **Next Workout Card:** Shows the next sequential day (e.g. `Day 2 of 4 · Lower A`), exercise preview count, a compact **Gym / Home today** toggle chip (one-session override without mutating saved plan), and a primary **Start Workout** button.
   - **Today's Nutrition Summary Card:** Calories progress bar (`logged / target kcal`), Protein progress bar (`logged / target g`), and a `+ Quick Log` button opening `MealEntrySheet`.
   - **Recent Workouts List:** Last 10 completed sessions (date, day label, gym/home badge, total sets/volume); tapping opens `SessionDetailScreen` with logged sets and all-time PR highlights.
3. **Active Workout (`/workout/:sessionId`):**
   - Exercises displayed in order with movement-pattern chip, expandable form cues, and a `Swap` action (updates `session_exercises` for this session only).
   - Progression hint banner above each exercise card (e.g. *"Last: 3×8 @ 60 kg → Try 62.5 kg"*).
   - Compact tabular set rows (`Set #`, `Weight` numeric input, `Reps` numeric input, large thumb-friendly check-off button).
   - Checking off a set writes immediately to Drift and auto-starts the rest timer (`rest_end_epoch_ms = now + rest_seconds`), displaying the sticky bottom `RestTimerBar` (`01:45` remaining, `-15s`, `+15s`, `Skip`).
   - App bar has **Discard** (with confirmation) and **Finish Workout** (marks `completed`, cancels pending rest notification, releases wakelock, advances `next_day_index`, shows brief summary).
4. **Plan (`/plan`):**
   - Header showing active split name, frequency, and permanent **Gym / Home** segmented switcher (switching prompts to generate/activate a plan for that environment while preserving past logs).
   - Expandable cards for each day in the sequential rotation showing exercises, target sets/reps, rest times, and a per-exercise **Swap** button (`ExerciseSwapSheet` filtered to compatible catalog items for that movement pattern).
   - **Regenerate Plan** action for refreshing after updating equipment or days/week.
5. **Calories (`/calories`):**
   - Date header (`< Today, 28 Dec >`) with calendar picker / previous-next day arrows.
   - Target overview: Calories & Protein progress bars + compact Fat/Carb target reference pills.
   - **Quick Repeat** horizontal chip row populated from the 8 most recent distinct `(label, calories, protein_g)` entries — 1 tap logs the meal for the selected date.
   - Daily entries list with swipe-to-delete or tap-to-edit (`MealEntrySheet`), plus FAB `+ Log Meal`.
6. **Profile (`/profile`):**
   - Editable biometrics, activity level, goal, days/week (saving updates targets immediately and offers to regenerate plan if days/week changed).
   - **Weight Log Card:** Quick "+ Log Weight" input + recent entries list & lightweight custom-painted sparkline.
   - **Equipment Profiles:** Buttons to edit **Gym Equipment** and **Home Equipment** checklists.
   - **Preferences:** Unit System (`Metric` / `Imperial`), Theme Mode (`System` / `Light` / `Dark`), Active Workout Wakelock (`On` / `Off`).
   - **Local Data & Backup:** `Export JSON Backup` and `Import JSON Backup` buttons.
   - **Debug Tools (`kDebugMode` only):** `Seed Demo Data` (creates sample profile, 4-day plan, 4 completed workouts with progression history, 7 days of weight logs, and today's calorie entries) and `Reset Database` (wipes all user tables back to `/onboarding`).

---

## 8. Phased Implementation Roadmap & Verification Gates

Each phase ends with a mandatory verification gate (`dart analyze` clean + automated tests passing) before moving to the next phase.

### Phase 0: Project Scaffolding & Platform Baseline
- **Goal:** Working Flutter project targeting Android + Web with Drift codegen, Web WASM assets, and clean lints.
- **Files / Tasks:**
  1. Scaffold with `flutter create --platforms=android,web --org com.sudolift --project-name sudo_lift .`.
  2. Configure `pubspec.yaml` with the dependency matrix and asset declaration (`assets/data/exercises.json`).
  3. Configure Android `build.gradle.kts` (`com.sudolift.app`, `minSdk = 26`, desugaring) and `AndroidManifest.xml` (`POST_NOTIFICATIONS`, `VIBRATE`, label `Sudo Lift`).
  4. Place matching `sqlite3.wasm` and `drift_worker.js` in `web/`.
  5. Configure strict `analysis_options.yaml`.
- **Verification Gate:**
  - `flutter pub get` succeeds.
  - `dart analyze` reports 0 issues.
  - `flutter build web` and `flutter build apk --debug` both compile cleanly.

### Phase 1: Pure-Dart Domain Engines & Bundled Exercise Catalog
- **Goal:** Complete, 100% deterministic, Flutter-free business logic and vetted exercise dataset.
- **Files:**
  - `assets/data/exercises.json` (~50 vetted exercises covering all movement patterns across Gym, Dumbbell, Band, Pull-up Bar, and Bodyweight tiers)
  - `lib/core/domain/models/` (`enums.dart`, `exercise_item.dart`, `nutrition_targets.dart`, `generated_plan.dart`, `progression_hint.dart`, `backup_payload.dart`)
  - `lib/core/domain/unit_converter.dart`
  - `lib/features/nutrition/calorie_calculator.dart`
  - `lib/features/plan/routine_engine.dart`
  - `lib/features/workouts/progression_engine.dart`
  - `lib/core/domain/backup_codec.dart`
- **Verification Gate (`flutter test test/unit/`):**
  - `calorie_calculator_test.dart`: Mifflin–St Jeor reference fixtures (male/female, all 4 activity levels, Cut/Maintain/Lean Bulk, nearest-50 rounding, safe calorie floor, macro math).
  - `unit_converter_test.dart`: Round-trip `kg ↔ lbs`, `cm ↔ ft-in`, display formatting.
  - `routine_engine_test.dart`: Exhaustive matrix test over `(days_per_week: 2..6)` × `(gym_full, gym_minimal, home_dumbbells, home_bands_pullup, home_bodyweight_only)` verifying:
    - Zero empty movement slots
    - Zero exercises requiring unavailable equipment
    - Proper split selection (`full_body`, `upper_lower`, `ppl`)
    - One-session override swaps only incompatible exercises while preserving compatible ones
    - Swap candidates match movement pattern & exclude current exercise.
  - `progression_engine_test.dart`: First-time pre-fill, partial completion (no bump), full `rep_max` completion (`+2.5 kg` metric, `+5 lbs` imperial, `+1–2 reps` bodyweight).
  - `backup_codec_test.dart`: Valid encode/decode round-trip, malformed JSON rejection, unsupported `backup_version` rejection, unknown `exercise_id` rejection.

### Phase 2: Drift Database, Seeder & DAOs
- **Goal:** Complete SQLite persistence layer running identically on Android, Web WASM, and in-memory test DBs.
- **Files:**
  - `lib/core/database/tables.dart`
  - `lib/core/database/app_database.dart` (+ generated `app_database.g.dart`)
  - `lib/core/database/exercise_seeder.dart`
  - `lib/core/database/daos/` (`profile_dao.dart`, `exercise_dao.dart`, `plan_dao.dart`, `workout_dao.dart`, `nutrition_dao.dart`, `backup_dao.dart`)
  - `lib/core/providers/core_providers.dart`
- **Commands:** `dart run build_runner build --delete-conflicting-outputs`
- **Verification Gate (`flutter test test/database/`):**
  - `exercise_seeder_test.dart`: Seeds all ~50 exercises from `exercises.json`, verifies idempotent upsert on re-run without breaking foreign keys.
  - `plan_and_workout_dao_test.dart`: Generates/saves plan in transaction, archives previous plan on permanent switch, creates `in_progress` session with `session_exercises` + pre-filled sets, logs sets, simulates resume query, finishes session & verifies `next_day_index` wraps sequentially, queries previous session sets for progression & PR calculation.
  - `nutrition_and_profile_dao_test.dart`: Profile creation, `weight_logs` insert updating `user_profiles.weight_kg`, daily calorie sums across multiple dates, Quick-Repeat distinct query ordering.
  - `backup_restore_test.dart`: Populates full relational dataset → exports JSON → wipes DB → atomic restores JSON → asserts 100% row-level equivalence; also tests failed/invalid restore leaves existing DB untouched.

### Phase 3: App Shell, Theming, Routing & Onboarding
- **Goal:** Runnable app on Chrome & Android with Material 3 theming, `go_router` guards, and complete onboarding.
- **Files:**
  - `lib/core/theme/app_theme.dart`
  - `lib/core/router/app_router.dart`
  - `lib/app.dart`, `lib/main.dart`
  - `lib/features/onboarding/onboarding_controller.dart`
  - `lib/features/onboarding/onboarding_screen.dart`
  - Placeholder scaffolds for the 4 shell tabs.
- **Verification Gate (`flutter test test/widget/onboarding_flow_test.dart`):**
  - Widget test launches app against in-memory Drift DB, verifies redirect to `/onboarding`, completes all 3 steps (including unit toggle and equipment selection), and verifies landing on `/today` with persisted profile, weight log, and generated plan.

### Phase 4: Today, Plan & Profile Features (Including Debug Tools & Backup UI)
- **Goal:** Full navigation loop for viewing/customizing plans, tracking body weight, managing settings, and running Web debug seed/reset.
- **Files:**
  - `lib/features/today/` (`today_providers.dart`, `today_screen.dart`, `session_detail_screen.dart`)
  - `lib/features/plan/` (`plan_providers.dart`, `plan_screen.dart`, `exercise_swap_sheet.dart`)
  - `lib/features/profile/` (`profile_providers.dart`, `profile_screen.dart`, `equipment_editor_sheet.dart`, `weight_history_card.dart`, `debug_tools_card.dart`)
  - `lib/core/platform/backup_file_service.dart`
- **Verification Gate (`flutter test test/widget/today_and_plan_test.dart`):**
  - Widget tests verify:
    - `Today` displays next workout and updates exercise preview when toggling one-session Gym/Home override.
    - `Plan` swaps an exercise via `ExerciseSwapSheet` and persists change in Drift.
    - `Profile` logs a new body weight and reactively updates displayed calorie/protein targets.
    - Debug `Seed Demo Data` and `Reset DB` work cleanly.

### Phase 5: Calories & Nutrition Tracking
- **Goal:** Complete, sub-5-second manual calorie & protein logging with date switching and Quick-Repeat.
- **Files:**
  - `lib/features/nutrition/` (`nutrition_providers.dart`, `nutrition_screen.dart`, `meal_entry_sheet.dart`)
- **Verification Gate (`flutter test test/widget/calories_screen_test.dart`):**
  - Widget tests verify adding, editing, and deleting entries, switching to yesterday and back, 1-tap Quick-Repeat logging, and live progress-bar updates synced with `Today`.

### Phase 6: Active Workout, Crash Recovery & Android Runtime Polish
- **Goal:** Gym-ready active workout logger with immediate SQLite persistence, double progression hints, timestamp-based rest timer, Android local notifications, and screen wakelock.
- **Files:**
  - `lib/core/platform/rest_notification_service.dart`
  - `lib/core/platform/wakelock_service.dart`
  - `lib/features/workouts/` (`active_session_controller.dart`, `workout_screen.dart`, `rest_timer_bar.dart`)
- **Verification Gate (`flutter test test/widget/active_workout_test.dart`):**
  - Widget tests (with fake `RestNotificationService` & `WakelockService`) verify:
    - Pre-filled sets & double-progression banner render from prior completed session.
    - Checking off a set persists immediately to Drift and starts countdown from `rest_end_epoch_ms`.
    - `-15s`, `+15s`, and `Skip` update timestamp and cancel/reschedule notification cleanly.
    - Recreating the widget tree mid-session resumes from the persisted `in_progress` session without losing checked sets.
    - Finishing advances `next_day_index` and records session in Recent Workouts history.

---

## 9. End-to-End Verification Checklists

### 9.1 Automated Verification Command Suite
```bash
dart run build_runner build --delete-conflicting-outputs
dart analyze
flutter test
```

### 9.2 Chrome Web Testing Checklist
Launch with COOP/COEP headers:
```bash
flutter run -d chrome \
  --web-header=Cross-Origin-Opener-Policy=same-origin \
  --web-header=Cross-Origin-Embedder-Policy=require-corp
```
- [ ] Onboarding completes and generates split + calorie/protein targets.
- [ ] Hard browser refresh (`Cmd+Shift+R`) preserves profile, plan, logged sets, and calorie entries in Drift WASM (OPFS/IndexedDB).
- [ ] Debug `Seed Demo Data` populates history, weight trend, and progression hints; `Reset DB` cleanly returns to `/onboarding`.
- [ ] One-session Gym/Home toggle swaps today's exercises without altering `Plan` tab.
- [ ] Active workout rest timer counts down smoothly and triggers in-app alert at `00:00` with zero console errors from Android-only plugins.
- [ ] JSON Export downloads a `.json` file; Reset DB → JSON Import restores all data identically.

### 9.3 Android Device / Emulator Verification Checklist
Build & install debug/release APK:
```bash
flutter build apk --debug
flutter install
```
- [ ] Cold start is instant and offline (verify with Airplane Mode ON).
- [ ] Material You dynamic color applies on Android 12+ (and fallback theme looks crisp in both Light and Dark mode).
- [ ] Starting first workout requests `POST_NOTIFICATIONS` gracefully; denying permission still runs in-app timer cleanly without crashing.
- [ ] Checking off a set starts the rest timer; **locking the screen** and waiting for the timer fires the Android notification with sound/vibration; unlocking shows accurate remaining/elapsed time via `rest_end_epoch_ms`.
- [ ] Force-stopping the app mid-workout and reopening surfaces the **Resume Workout** banner with every previously checked set intact.
- [ ] Screen stays awake during an active workout when Wakelock is ON and sleeps normally once Finished or toggled OFF.
- [ ] JSON Export opens Android's Storage Access Framework picker and writes backup; clearing app storage → JSON Import restores all workouts, weights, and meals cleanly.

---

## 10. Key Risks, Mitigations & Deferred Post-v1 Backlog

### Risks & Mitigations
| Risk | Mitigation |
| :--- | :--- |
| **`sqlite3.wasm` / `drift_worker.js` version mismatch on Web** | Pin exact `drift` + `sqlite3` release artifacts during Phase 0 and verify `WasmDatabase` initialization in Chrome DevTools console immediately. |
| **Android 14+ exact-alarm restrictions blocking rest notifications** | Never require `SCHEDULE_EXACT_ALARM` Settings detour; attempt `exactAllowWhileIdle` only if granted and fall back cleanly to `inexactAllowWhileIdle`, backed by wakelock foreground countdown. |
| **Browser popup blocker rejecting async Web JSON download** | Keep `BackupDao.readAllUserData()` fast (small local SQLite read) and invoke `FilePicker.platform.saveFile` directly inside the tap handler chain. |
| **Duplicate `adb` binaries causing flaky device detection** | Ensure Android SDK `platform-tools` precedes Homebrew's `adb` in shell `PATH` before physical device testing. |

### Explicitly Deferred to Post-v1
- Android Health Connect integration (`health` plugin for steps & workout write-back)
- Custom from-scratch workout builder / drag-and-drop routine editor
- Warm-up set classification, RPE/RIR tracking, and plate calculator
- Full food database & barcode scanning (Open Food Facts)
- Cloud sync / multi-device authentication
- Automated `integration_test` / Patrol UI driver suite & Play Store release signing
