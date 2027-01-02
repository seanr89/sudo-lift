import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/app_database.dart';
import '../../core/database/exercise_seeder.dart';
import '../../core/database/tables.dart';
import '../../core/domain/models/enums.dart';
import '../../core/domain/models/exercise_item.dart';
import '../../core/domain/models/generated_plan.dart';
import '../../core/domain/models/nutrition_targets.dart';
import '../../core/domain/unit_converter.dart';
import '../../core/providers/core_providers.dart';
import '../nutrition/calorie_calculator.dart';
import '../plan/routine_engine.dart';

/// Immutable state for the 3-step onboarding wizard.
final class OnboardingState {
  const OnboardingState({
    this.step = 0,
    this.unitSystem = UnitSystem.metric,
    this.ageText = '',
    this.sex = BiologicalSex.male,
    this.heightCmText = '',
    this.feetText = '',
    this.inchesText = '',
    this.weightText = '',
    this.canonicalHeightCm,
    this.canonicalWeightKg,
    this.activityLevel = ActivityLevel.moderatelyActive,
    this.goal = FitnessGoal.maintain,
    this.daysPerWeek = 4,
    this.primaryEnvironment = TrainingEnvironment.gym,
    this.gymEquipment = const <EquipmentTag>{
      EquipmentTag.barbell,
      EquipmentTag.dumbbells,
      EquipmentTag.machines,
      EquipmentTag.cables,
      EquipmentTag.bench,
      EquipmentTag.pullupBar,
      EquipmentTag.dipBars,
    },
    this.homeEquipment = const <EquipmentTag>{
      EquipmentTag.bodyweight,
      EquipmentTag.dumbbells,
      EquipmentTag.resistanceBands,
      EquipmentTag.pullupBar,
    },
    this.fieldErrors = const <String, String>{},
    this.isSaving = false,
    this.submitError,
  });

  static const int minAge = 14;
  static const int maxAge = 100;
  static const double minHeightCm = 120;
  static const double maxHeightCm = 250;
  static const double minWeightKg = 30;
  static const double maxWeightKg = 300;
  static const int minDaysPerWeek = 2;
  static const int maxDaysPerWeek = 6;
  static const int defaultCatalogVersion = 1;

  static const Object _sentinel = Object();

  final int step;
  final UnitSystem unitSystem;
  final String ageText;
  final BiologicalSex sex;
  final String heightCmText;
  final String feetText;
  final String inchesText;
  final String weightText;
  final double? canonicalHeightCm;
  final double? canonicalWeightKg;
  final ActivityLevel activityLevel;
  final FitnessGoal goal;
  final int daysPerWeek;
  final TrainingEnvironment primaryEnvironment;
  final Set<EquipmentTag> gymEquipment;
  final Set<EquipmentTag> homeEquipment;
  final Map<String, String> fieldErrors;
  final bool isSaving;
  final String? submitError;

  int? get parsedAge => int.tryParse(ageText.trim());

  double? get parsedHeightCm {
    if (canonicalHeightCm != null) return canonicalHeightCm;
    return switch (unitSystem) {
      UnitSystem.metric =>
        UnitConverter.parseHeightToCm(heightCmText, UnitSystem.metric),
      UnitSystem.imperial =>
        UnitConverter.parseFeetAndInchesToCm(feetText, inchesText),
    };
  }

  double? get parsedWeightKg {
    if (canonicalWeightKg != null) return canonicalWeightKg;
    return UnitConverter.parseWeightToKg(weightText, unitSystem);
  }

  Set<EquipmentTag> get activeEquipment =>
      primaryEnvironment == TrainingEnvironment.gym
          ? gymEquipment
          : homeEquipment;

  SplitType get previewSplitType {
    if (daysPerWeek <= 3) return SplitType.fullBody;
    if (daysPerWeek == 4) return SplitType.upperLower;
    return SplitType.ppl;
  }

  bool get hasValidBiometrics {
    final age = parsedAge;
    final heightCm = parsedHeightCm;
    final weightKg = parsedWeightKg;
    return age != null &&
        age >= minAge &&
        age <= maxAge &&
        heightCm != null &&
        heightCm >= minHeightCm &&
        heightCm <= maxHeightCm &&
        weightKg != null &&
        weightKg >= minWeightKg &&
        weightKg <= maxWeightKg;
  }

  NutritionTargets? get previewTargets {
    if (!hasValidBiometrics) return null;
    return CalorieCalculator.calculate(
      age: parsedAge!,
      sex: sex,
      heightCm: parsedHeightCm!,
      weightKg: parsedWeightKg!,
      activityLevel: activityLevel,
      goal: goal,
    );
  }

  GeneratedPlan? previewPlan(List<ExerciseItem> catalog) {
    if (catalog.isEmpty) return null;
    try {
      return RoutineEngine.generatePlan(
        daysPerWeek: daysPerWeek,
        environment: primaryEnvironment,
        availableEquipment: activeEquipment,
        catalog: catalog,
      );
    } on StateError {
      return null;
    }
  }

  OnboardingState copyWith({
    int? step,
    UnitSystem? unitSystem,
    String? ageText,
    BiologicalSex? sex,
    String? heightCmText,
    String? feetText,
    String? inchesText,
    String? weightText,
    Object? canonicalHeightCm = _sentinel,
    Object? canonicalWeightKg = _sentinel,
    ActivityLevel? activityLevel,
    FitnessGoal? goal,
    int? daysPerWeek,
    TrainingEnvironment? primaryEnvironment,
    Set<EquipmentTag>? gymEquipment,
    Set<EquipmentTag>? homeEquipment,
    Map<String, String>? fieldErrors,
    bool? isSaving,
    Object? submitError = _sentinel,
  }) {
    return OnboardingState(
      step: step ?? this.step,
      unitSystem: unitSystem ?? this.unitSystem,
      ageText: ageText ?? this.ageText,
      sex: sex ?? this.sex,
      heightCmText: heightCmText ?? this.heightCmText,
      feetText: feetText ?? this.feetText,
      inchesText: inchesText ?? this.inchesText,
      weightText: weightText ?? this.weightText,
      canonicalHeightCm: identical(canonicalHeightCm, _sentinel)
          ? this.canonicalHeightCm
          : canonicalHeightCm as double?,
      canonicalWeightKg: identical(canonicalWeightKg, _sentinel)
          ? this.canonicalWeightKg
          : canonicalWeightKg as double?,
      activityLevel: activityLevel ?? this.activityLevel,
      goal: goal ?? this.goal,
      daysPerWeek: daysPerWeek ?? this.daysPerWeek,
      primaryEnvironment: primaryEnvironment ?? this.primaryEnvironment,
      gymEquipment: gymEquipment ?? this.gymEquipment,
      homeEquipment: homeEquipment ?? this.homeEquipment,
      fieldErrors: fieldErrors ?? this.fieldErrors,
      isSaving: isSaving ?? this.isSaving,
      submitError: identical(submitError, _sentinel)
          ? this.submitError
          : submitError as String?,
    );
  }
}

/// Riverpod 3 [Notifier] managing onboarding inputs, validation, previews, and
/// atomic persistence to Drift.
final class OnboardingController extends Notifier<OnboardingState> {
  @override
  OnboardingState build() {
    return OnboardingState(
      gymEquipment: Set<EquipmentTag>.unmodifiable(kDefaultGymEquipment),
      homeEquipment: Set<EquipmentTag>.unmodifiable(kDefaultHomeEquipment),
    );
  }

  void setUnitSystem(UnitSystem next) {
    if (next == state.unitSystem) return;

    final currentHeightCm = state.parsedHeightCm;
    final currentWeightKg = state.parsedWeightKg;

    String heightCmText = state.heightCmText;
    String feetText = state.feetText;
    String inchesText = state.inchesText;
    String weightText = state.weightText;

    if (currentHeightCm != null) {
      if (next == UnitSystem.metric) {
        heightCmText = currentHeightCm.round().toString();
      } else {
        final parts = UnitConverter.cmToFeetAndInches(currentHeightCm);
        feetText = parts.feet.toString();
        inchesText = parts.inches.toString();
      }
    }

    if (currentWeightKg != null) {
      weightText = UnitConverter.formatWeight(
        currentWeightKg,
        next,
        includeUnit: false,
      );
    }

    final updatedErrors = Map<String, String>.from(state.fieldErrors);
    if (currentHeightCm != null) updatedErrors.remove('height');
    if (currentWeightKg != null) updatedErrors.remove('weight');

    state = state.copyWith(
      unitSystem: next,
      heightCmText: heightCmText,
      feetText: feetText,
      inchesText: inchesText,
      weightText: weightText,
      canonicalHeightCm: currentHeightCm,
      canonicalWeightKg: currentWeightKg,
      fieldErrors: updatedErrors,
      submitError: null,
    );
  }

  void setAgeText(String value) {
    state = state.copyWith(
      ageText: value,
      fieldErrors: _withoutKey(state.fieldErrors, 'age'),
      submitError: null,
    );
  }

  void setSex(BiologicalSex sex) {
    state = state.copyWith(sex: sex, submitError: null);
  }

  void setHeightCmText(String value) {
    final parsed = UnitConverter.parseHeightToCm(value, UnitSystem.metric);
    state = state.copyWith(
      heightCmText: value,
      canonicalHeightCm: parsed,
      fieldErrors: _withoutKey(state.fieldErrors, 'height'),
      submitError: null,
    );
  }

  void setFeetText(String value) {
    final parsed = UnitConverter.parseFeetAndInchesToCm(value, state.inchesText);
    state = state.copyWith(
      feetText: value,
      canonicalHeightCm: parsed,
      fieldErrors: _withoutKey(state.fieldErrors, 'height'),
      submitError: null,
    );
  }

  void setInchesText(String value) {
    final parsed = UnitConverter.parseFeetAndInchesToCm(state.feetText, value);
    state = state.copyWith(
      inchesText: value,
      canonicalHeightCm: parsed,
      fieldErrors: _withoutKey(state.fieldErrors, 'height'),
      submitError: null,
    );
  }

  void setWeightText(String value) {
    final parsed = UnitConverter.parseWeightToKg(value, state.unitSystem);
    state = state.copyWith(
      weightText: value,
      canonicalWeightKg: parsed,
      fieldErrors: _withoutKey(state.fieldErrors, 'weight'),
      submitError: null,
    );
  }

  void setActivityLevel(ActivityLevel level) {
    state = state.copyWith(activityLevel: level, submitError: null);
  }

  void setGoal(FitnessGoal goal) {
    state = state.copyWith(goal: goal, submitError: null);
  }

  void setDaysPerWeek(int days) {
    final clamped =
        days.clamp(OnboardingState.minDaysPerWeek, OnboardingState.maxDaysPerWeek);
    state = state.copyWith(daysPerWeek: clamped, submitError: null);
  }

  void setPrimaryEnvironment(TrainingEnvironment environment) {
    state = state.copyWith(primaryEnvironment: environment, submitError: null);
  }

  void toggleEquipment(EquipmentTag tag) {
    // Bodyweight is always implicitly available as a guaranteed fallback.
    if (tag == EquipmentTag.bodyweight) return;

    if (state.primaryEnvironment == TrainingEnvironment.gym) {
      final updated = Set<EquipmentTag>.from(state.gymEquipment);
      if (!updated.remove(tag)) updated.add(tag);
      state = state.copyWith(
        gymEquipment: Set<EquipmentTag>.unmodifiable(updated),
        submitError: null,
      );
    } else {
      final updated = Set<EquipmentTag>.from(state.homeEquipment);
      if (!updated.remove(tag)) updated.add(tag);
      updated.add(EquipmentTag.bodyweight);
      state = state.copyWith(
        homeEquipment: Set<EquipmentTag>.unmodifiable(updated),
        submitError: null,
      );
    }
  }

  bool validateStep1() {
    final errors = <String, String>{};

    final age = state.parsedAge;
    if (age == null ||
        age < OnboardingState.minAge ||
        age > OnboardingState.maxAge) {
      errors['age'] =
          'Enter an age between ${OnboardingState.minAge} and ${OnboardingState.maxAge}.';
    }

    final heightCm = state.parsedHeightCm;
    if (heightCm == null ||
        heightCm < OnboardingState.minHeightCm ||
        heightCm > OnboardingState.maxHeightCm) {
      errors['height'] = state.unitSystem == UnitSystem.metric
          ? 'Enter a height between 120 and 250 cm.'
          : "Enter a valid height (3'11\" to 8'2\").";
    }

    final weightKg = state.parsedWeightKg;
    if (weightKg == null ||
        weightKg < OnboardingState.minWeightKg ||
        weightKg > OnboardingState.maxWeightKg) {
      errors['weight'] = state.unitSystem == UnitSystem.metric
          ? 'Enter a weight between 30 and 300 kg.'
          : 'Enter a weight between 66 and 661 lbs.';
    }

    state = state.copyWith(fieldErrors: errors);
    return errors.isEmpty;
  }

  bool nextStep() {
    if (state.step == 0 && !validateStep1()) {
      return false;
    }
    if (state.step < 2) {
      state = state.copyWith(step: state.step + 1, submitError: null);
    }
    return true;
  }

  void previousStep() {
    if (state.step > 0) {
      state = state.copyWith(step: state.step - 1, submitError: null);
    }
  }

  /// Pre-fills the wizard from an existing [profile] when re-running setup.
  void loadFromProfile(UserProfile profile) {
    final heightCm = profile.heightCm;
    final weightKg = profile.weightKg;
    final parts = UnitConverter.cmToFeetAndInches(heightCm);
    final gymTags = decodeEquipmentTags(profile.gymEquipmentJson).toSet();
    final homeTags = <EquipmentTag>{
      EquipmentTag.bodyweight,
      ...decodeEquipmentTags(profile.homeEquipmentJson),
    };

    state = OnboardingState(
      step: 0,
      unitSystem: profile.unitSystem,
      ageText: profile.age.toString(),
      sex: profile.sex,
      heightCmText: heightCm.round().toString(),
      feetText: parts.feet.toString(),
      inchesText: parts.inches.toString(),
      weightText: UnitConverter.formatWeight(
        weightKg,
        profile.unitSystem,
        includeUnit: false,
      ),
      canonicalHeightCm: heightCm,
      canonicalWeightKg: weightKg,
      activityLevel: profile.activityLevel,
      goal: profile.goal,
      daysPerWeek: profile.daysPerWeek,
      primaryEnvironment: profile.activeEnvironment,
      gymEquipment: Set<EquipmentTag>.unmodifiable(gymTags),
      homeEquipment: Set<EquipmentTag>.unmodifiable(homeTags),
    );
  }

  /// Persists `user_profiles`, initial `weight_logs`, generated
  /// `workout_plans`, and a `setup_runs` snapshot atomically in a single Drift
  /// transaction.
  Future<bool> completeOnboarding({bool isRerun = false}) async {
    if (state.isSaving) return false;
    if (!validateStep1()) {
      state = state.copyWith(step: 0);
      return false;
    }

    final age = state.parsedAge!;
    final heightCm = state.parsedHeightCm!;
    final weightKg = state.parsedWeightKg!;

    state = state.copyWith(isSaving: true, submitError: null);

    try {
      final db = ref.read(appDatabaseProvider);
      var catalog = await db.exerciseDao.getAllExercises();
      if (catalog.isEmpty) {
        await ExerciseSeeder.syncIfNeeded(db);
        catalog = await db.exerciseDao.getAllExercises();
      }

      if (catalog.isEmpty) {
        state = state.copyWith(
          isSaving: false,
          submitError: 'Exercise catalog is empty. Please try restarting.',
        );
        return false;
      }

      final plan = RoutineEngine.generatePlan(
        daysPerWeek: state.daysPerWeek,
        environment: state.primaryEnvironment,
        availableEquipment: state.activeEquipment,
        catalog: catalog,
      );

      final now = DateTime.now();
      final existingProfile = await db.profileDao.getProfile();
      final targets = CalorieCalculator.calculate(
        age: age,
        sex: state.sex,
        heightCm: heightCm,
        weightKg: weightKg,
        activityLevel: state.activityLevel,
        goal: state.goal,
      );

      await db.transaction(() async {
        await db.profileDao.upsertProfile(
          UserProfilesCompanion.insert(
            age: age,
            sex: state.sex,
            heightCm: heightCm,
            weightKg: weightKg,
            activityLevel: state.activityLevel,
            goal: state.goal,
            daysPerWeek: state.daysPerWeek,
            activeEnvironment: state.primaryEnvironment,
            gymEquipmentJson: encodeEquipmentTags(state.gymEquipment),
            homeEquipmentJson: encodeEquipmentTags(state.homeEquipment),
            unitSystem: Value<UnitSystem>(state.unitSystem),
            themeMode: Value<AppThemeMode>(
              existingProfile?.themeMode ?? AppThemeMode.system,
            ),
            wakelockEnabled: Value<bool>(
              existingProfile?.wakelockEnabled ?? true,
            ),
            catalogVersion: Value<int>(
              existingProfile?.catalogVersion ??
                  OnboardingState.defaultCatalogVersion,
            ),
            updatedAt: now,
          ),
        );

        await db.profileDao.insertWeightLog(
          weightKg: weightKg,
          recordedAt: now,
          note: isRerun ? 'Setup re-run' : 'Initial weight',
        );

        final planId = await db.planDao.saveGeneratedPlan(
          plan,
          setActive: true,
          createdAt: now,
        );

        await db.planDao.insertSetupRun(
          source:
              isRerun ? SetupRunSource.rerunSetup : SetupRunSource.onboarding,
          planId: planId,
          planName: plan.name,
          splitType: plan.splitType,
          environment: plan.environment,
          daysPerWeek: plan.daysPerWeek,
          goal: state.goal,
          activityLevel: state.activityLevel,
          weightKg: weightKg,
          targetCalories: targets.targetCalories,
          proteinG: targets.proteinG,
          equipment: state.activeEquipment,
          createdAt: now,
        );
      });

      state = state.copyWith(isSaving: false, submitError: null);
      return true;
    } catch (error) {
      state = state.copyWith(
        isSaving: false,
        submitError: 'Could not save your profile: $error',
      );
      return false;
    }
  }

  Map<String, String> _withoutKey(Map<String, String> map, String key) {
    if (!map.containsKey(key)) return map;
    final copy = Map<String, String>.from(map)..remove(key);
    return copy;
  }
}

final onboardingControllerProvider =
    NotifierProvider<OnboardingController, OnboardingState>(
  OnboardingController.new,
);
