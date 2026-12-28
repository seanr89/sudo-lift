# Flutter Android Fitness App — Design Architecture

A local-first, single-device **Flutter + SQLite (Drift)** architecture designed for instant startup at the gym with zero network latency, no backend hosting costs, and minimal moving parts.

---

## 1. Scope, Assumptions & Key Tradeoffs

To avoid over-engineering v1, this architecture makes four explicit assumptions. If your requirements change, the architecture can be adjusted accordingly:

| Decision Area | Default in This Design (Simplest) | Richer Alternative (Higher Complexity) | Tradeoff |
| :--- | :--- | :--- | :--- |
| **Storage & Sync** | **Local-only SQLite (Drift)** on Android | Cloud sync (Firebase / Supabase) + Auth | Local-only eliminates auth flows, conflict resolution, and cloud costs. Add sync later only if you need multi-device access. |
| **Plan Generation** | **Deterministic rule engine** over a bundled JSON/SQLite exercise catalog | LLM API call generating custom routines | A rule engine is instant, offline, unit-testable, and won't hallucinate unsafe volume or unavailable equipment. |
| **Calorie Component** | **Target calculator + quick manual meal/calorie logger** | Full food database + barcode scanner | Calculating targets and logging quick totals takes a weekend; integrating Open Food Facts / barcode scanning doubles scope. |
| **Biometric Inputs** | Height, weight, age **plus biological sex, training days/week, goal, and available equipment** | Strictly height, weight, and age only | Standard BMR/TDEE equations require biological sex and activity level; strength splits require weekly frequency and equipment. |

---

## 2. System Architecture & Tech Stack

Rather than heavy enterprise Clean Architecture with dozens of single-use `UseCase` wrapper classes, use a **3-layer feature-first architecture**:

**UI (Widgets) $\rightarrow$ State/Logic (Riverpod Notifiers) $\rightarrow$ Data (Drift DAOs & Pure Domain Calculators)**

### Recommended Stack (Android-Focused)

* **State Management & DI:** **Riverpod 3.x** — compile-time safe, decouples state from `BuildContext`, handles async loading/error states natively, and lets you unit-test logic with a `ProviderContainer` without spinning up widgets.
* **Local Persistence:** **Drift (SQLite)** — wraps native SQLite in a type-safe, reactive Dart API with compile-time SQL checks, joins, and schema migrations. Ideal for relational workout logs (`Plans` $\rightarrow$ `Workouts` $\rightarrow$ `Exercises` $\rightarrow$ `Sets`).
* **Navigation:** **go_router** — declarative routing with a persistent bottom navigation bar (`Today`, `Plan`, `Calories`, `Profile`).
* **UI System:** **Material 3** with Android dynamic color (`dynamic_color`) so the app feels native to Android.
* **Optional Android Integration:** The **`health`** Flutter plugin for **Android Health Connect** (which replaced the deprecated Google Fit API) if you later want to read daily step counts or write completed workouts. Leave this out of v1 until the core loop works.

### Feature-First Folder Layout

```text
lib/
├── main.dart
├── core/
│   ├── database/
│   │   ├── app_database.dart        # Drift DB definition & migrations
│   │   ├── tables.dart              # UserProfile, Exercises, Plans, Logs
│   │   └── seed_exercises.dart      # Bundled gym & home strength catalog
│   ├── router/
│   │   └── app_router.dart          # Bottom nav shell + active workout route
│   └── theme/
│       └── app_theme.dart           # Android Material 3 theme
└── features/
    ├── profile/                     # Onboarding form + unit toggles (kg/lbs, cm/ft)
    ├── nutrition/
    │   ├── calorie_calculator.dart  # Pure Dart Mifflin-St Jeor & macro engine
    │   └── nutrition_screen.dart    # Daily target progress + quick log
    ├── plan_generator/
    │   ├── routine_engine.dart      # Pure Dart strength split & exercise selector
    │   └── plan_screen.dart         # Weekly split view + gym/home switcher
    └── workouts/
        ├── active_session_notifier.dart  # Live set/rep state + rest timer
        └── workout_screen.dart           # Check-off sets, weight/rep logging
```

---

## 3. Core Engines & Data Model

Keep both the **Calorie Engine** and the **Strength Plan Engine** as pure Dart modules with zero Flutter or database dependencies. That makes them fast, deterministic, and trivial to test.

### 3.1 Calorie & Macro Engine (`calorie_calculator.dart`)

Use the **Mifflin–St Jeor equation**, which outperforms older formulas like Harris–Benedict on modern adult populations:

$$
\text{BMR}_{\text{male}} = (10 \times \text{weight}_{\text{kg}}) + (6.25 \times \text{height}_{\text{cm}}) - (5 \times \text{age}) + 5
$$

$$
\text{BMR}_{\text{female}} = (10 \times \text{weight}_{\text{kg}}) + (6.25 \times \text{height}_{\text{cm}}) - (5 \times \text{age}) - 161
$$

Derive daily targets in three steps:

1. **TDEE:** Multiply BMR by an activity factor:
   * `1.2` — Sedentary
   * `1.375` — Lightly active (1–3 sessions/week)
   * `1.55` — Moderately active (3–5 sessions/week)
   * `1.725` — Very active
2. **Goal Adjustment:** Apply an offset based on goal (`-350` to `-500` kcal for fat loss, `0` for maintenance/recomp, `+250` to `+350` kcal for lean strength gain) and round to the nearest 50 kcal to avoid false precision.
3. **Strength Macros:** Anchor protein first (e.g., `1.8 g/kg` of body weight for strength retention/growth), set dietary fat to \~25% of total calories, and assign remaining calories to carbohydrates. Recalculate automatically whenever the user updates their weight.

### 3.2 Strength Routine Engine (`routine_engine.dart`)

Model exercises around **movement patterns** rather than hardcoded routines so switching between **Gym** and **At-Home** is a clean filter swap instead of separate codebases:

* **Core Movement Patterns:** `horizontal_push`, `vertical_push`, `horizontal_pull`, `vertical_pull`, `knee_dominant` (squat), `hip_hinge`, `core`.
* **Environment & Equipment Tags:** Each bundled exercise carries tags such as `gym_barbell`, `gym_machine`, `dumbbells`, `resistance_bands`, `pullup_bar`, or `bodyweight`.
* **Split Selection Rules:**
  * **2–3 days/week:** Full Body (hits all 6 primary movement patterns each session).
  * **4 days/week:** Upper / Lower split.
  * **5–6 days/week:** Push / Pull / Legs (PPL).
* **Gym vs. At-Home Swap:** The user toggles their active training location (e.g., `Gym` vs. `Home - Dumbbells & Bodyweight`). The engine fills each movement slot with the highest-priority exercise matching the user's available equipment—for example, swapping `Barbell Back Squat` for `Goblet Squat` or `Bulgarian Split Squat`.
* **Simple Progressive Overload Rule:** Store completed sets in Drift. On the next session, if the user hit the top of the rep range (e.g., $3 \times 10$) on all sets, surface a small prompt to increase weight by `+2.5 kg` (or add 1–2 reps for bodyweight movements).

### 3.3 Local Relational Schema (Drift Tables)

| Table | Key Columns | Purpose |
| :--- | :--- | :--- |
| `user_profiles` | `id`, `age`, `sex`, `height_cm`, `weight_kg`, `activity_level`, `goal`, `days_per_week`, `environment`, `equipment_json` | Single active profile row driving both engines. |
| `exercises` | `id`, `name`, `movement_pattern`, `required_equipment`, `is_compound`, `cues` | Pre-seeded catalog (\~40–60 vetted strength exercises). |
| `workout_plans` | `id`, `name`, `split_type`, `environment`, `created_at`, `is_active` | Active generated plan; supports regenerating without losing past logs. |
| `plan_days` & `plan_exercises` | `plan_id`, `day_index`, `exercise_id`, `target_sets`, `rep_min`, `rep_max`, `rest_seconds` | Ordered template for each workout day. |
| `workout_sessions` & `logged_sets` | `session_id`, `exercise_id`, `set_number`, `weight_kg`, `reps`, `completed_at` | Actual performance history used for progression hints. |
| `calorie_entries` | `id`, `date_iso`, `label`, `calories`, `protein_g` | Lightweight daily calorie/protein log against calculated targets. |

---

## 4. Android-Specific Design & Build Plan

### Practical Android Considerations

* **Rest Timer Survival:** Android aggressively suspends background Dart isolates when the screen locks between sets. Do **not** rely on `Timer.periodic` alone—store the `restEndTimestamp` in state, calculate remaining time from `DateTime.now()`, and schedule a local notification via `flutter_local_notifications` so the timer still alerts when the phone is locked or you switch apps.
* **Screen Wake Lock:** Use `wakelock_plus` optionally during an active workout screen so the display doesn't constantly sleep mid-set.
* **Offline & Fast Writes:** Run Drift on a background isolate (`createInBackground()`) and wrap multi-row plan generation in a single SQLite transaction so the UI never drops frames.
* **Exportable Backup (Zero-Backend Safety Net):** Add a single "Export JSON / SQLite backup" button using Android's Storage Access Framework so switching phones doesn't wipe workout history.

### Goal-Driven Implementation Plan

1. **Core Calculators (Pure Dart)**
   * *Verify:* Unit tests confirm Mifflin–St Jeor BMR/TDEE outputs against known reference values and edge cases (metric/imperial conversions, invalid ages/weights).
2. **Exercise Seed & Routine Engine (Pure Dart)**
   * *Verify:* Unit tests confirm every combination of `(days_per_week: 2..5)` $\times$ `(gym | home_bodyweight | home_dumbbells)` produces a balanced plan with zero missing movement slots and zero unavailable equipment.
3. **Drift Schema & Migrations**
   * *Verify:* In-memory SQLite tests verify seeding exercises, saving a generated plan, logging sets, and querying previous session weights for progression hints.
4. **Onboarding & Dashboard UI**
   * *Verify:* Widget test completes onboarding with height/weight/age/environment and renders the generated weekly split and daily calorie/protein target.
5. **Active Workout & Rest Timer on Android Device**
   * *Verify:* End-to-end test on a physical Android device confirming set logging persists across app restarts and rest notifications fire with the screen locked.