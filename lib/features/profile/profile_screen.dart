import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/database/app_database.dart';
import '../../core/database/tables.dart';
import '../../core/domain/models/backup_payload.dart';
import '../../core/domain/models/enums.dart';
import '../../core/domain/models/nutrition_targets.dart';
import '../../core/domain/unit_converter.dart';
import '../../core/providers/core_providers.dart';
import '../../core/router/app_router.dart';
import 'debug_tools_card.dart';
import 'equipment_editor_sheet.dart';
import 'profile_providers.dart';
import 'weight_history_card.dart';

/// Profile, settings, weight tracking, equipment checklists, backup/restore,
/// and debug tools screen (`/profile`).
class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  final TextEditingController _ageController = TextEditingController();
  final TextEditingController _heightCmController = TextEditingController();
  final TextEditingController _feetController = TextEditingController();
  final TextEditingController _inchesController = TextEditingController();
  final TextEditingController _weightController = TextEditingController();

  BiologicalSex _sex = BiologicalSex.male;
  ActivityLevel _activityLevel = ActivityLevel.moderatelyActive;
  FitnessGoal _goal = FitnessGoal.maintain;
  int _daysPerWeek = 4;

  UserProfile? _lastSyncedProfile;
  Map<String, String> _fieldErrors = const <String, String>{};

  @override
  void dispose() {
    _ageController.dispose();
    _heightCmController.dispose();
    _feetController.dispose();
    _inchesController.dispose();
    _weightController.dispose();
    super.dispose();
  }

  void _syncFieldsFromProfile(UserProfile profile, {bool force = false}) {
    final prev = _lastSyncedProfile;
    final unitChanged = prev != null && prev.unitSystem != profile.unitSystem;
    final weightChanged =
        prev != null && (prev.weightKg - profile.weightKg).abs() > 0.01;
    final heightChanged =
        prev != null && (prev.heightCm - profile.heightCm).abs() > 0.05;
    final ageChanged = prev != null && prev.age != profile.age;
    final metaChanged = prev != null &&
        (prev.sex != profile.sex ||
            prev.activityLevel != profile.activityLevel ||
            prev.goal != profile.goal ||
            prev.daysPerWeek != profile.daysPerWeek);

    if (!force && prev != null && !unitChanged && !weightChanged &&
        !heightChanged && !ageChanged && !metaChanged) {
      return;
    }

    if (force || prev == null || ageChanged) {
      _ageController.text = profile.age.toString();
    }
    if (force || prev == null || unitChanged || heightChanged) {
      _heightCmController.text = profile.heightCm.round().toString();
      final parts = UnitConverter.cmToFeetAndInches(profile.heightCm);
      _feetController.text = parts.feet.toString();
      _inchesController.text = parts.inches.toString();
    }
    if (force || prev == null || unitChanged || weightChanged) {
      _weightController.text = UnitConverter.formatWeight(
        profile.weightKg,
        profile.unitSystem,
        includeUnit: false,
      );
    }
    if (force || prev == null || metaChanged) {
      _sex = profile.sex;
      _activityLevel = profile.activityLevel;
      _goal = profile.goal;
      _daysPerWeek = profile.daysPerWeek;
    }

    _lastSyncedProfile = profile;
  }

  Future<void> _saveBiometrics(UserProfile profile) async {
    final errors = <String, String>{};
    final age = int.tryParse(_ageController.text.trim());
    if (age == null ||
        age < ProfileController.minAge ||
        age > ProfileController.maxAge) {
      errors['age'] =
          'Enter ${ProfileController.minAge}–${ProfileController.maxAge}.';
    }

    final heightCm = switch (profile.unitSystem) {
      UnitSystem.metric => UnitConverter.parseHeightToCm(
          _heightCmController.text,
          UnitSystem.metric,
        ),
      UnitSystem.imperial => UnitConverter.parseFeetAndInchesToCm(
          _feetController.text,
          _inchesController.text,
        ),
    };
    if (heightCm == null ||
        heightCm < ProfileController.minHeightCm ||
        heightCm > ProfileController.maxHeightCm) {
      errors['height'] = profile.unitSystem == UnitSystem.metric
          ? 'Enter 120–250 cm.'
          : "Enter 3'11\"–8'2\".";
    }

    final weightKg = UnitConverter.parseWeightToKg(
      _weightController.text,
      profile.unitSystem,
    );
    if (weightKg == null ||
        weightKg < ProfileController.minWeightKg ||
        weightKg > ProfileController.maxWeightKg) {
      errors['weight'] = profile.unitSystem == UnitSystem.metric
          ? 'Enter 30–300 kg.'
          : 'Enter 66–661 lbs.';
    }

    if (errors.isNotEmpty) {
      setState(() => _fieldErrors = errors);
      return;
    }

    setState(() => _fieldErrors = const <String, String>{});
    FocusScope.of(context).unfocus();

    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      final result =
          await ref.read(profileControllerProvider.notifier).updateProfileDetails(
                age: age!,
                sex: _sex,
                heightCm: heightCm!,
                weightKg: weightKg!,
                activityLevel: _activityLevel,
                goal: _goal,
                daysPerWeek: _daysPerWeek,
              );

      if (!mounted) return;
      if (result.daysPerWeekChanged) {
        await _offerPlanRegeneration(
          daysPerWeek: result.newDaysPerWeek,
          environment: profile.activeEnvironment,
        );
      } else {
        messenger?.showSnackBar(
          SnackBar(
            content: Text(
              'Profile saved · ${result.targets.targetCalories} kcal/day',
            ),
          ),
        );
      }
    } catch (error) {
      messenger?.showSnackBar(
        SnackBar(content: Text('Failed to save profile: $error')),
      );
    }
  }

  Future<void> _offerPlanRegeneration({
    required int daysPerWeek,
    required TrainingEnvironment environment,
  }) async {
    final shouldRegenerate = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        final splitName = daysPerWeek <= 3
            ? SplitType.fullBody.label
            : (daysPerWeek == 4
                ? SplitType.upperLower.label
                : SplitType.ppl.label);
        return AlertDialog(
          title: const Text('Regenerate Workout Plan?'),
          content: Text(
            'You changed training frequency to $daysPerWeek days/week '
            '($splitName). Would you like to generate a new active '
            '${environment.label} plan now? Past workout logs are preserved.',
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Keep Current'),
            ),
            FilledButton(
              key: const Key('profile_regenerate_plan_confirm_button'),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Regenerate Plan'),
            ),
          ],
        );
      },
    );

    if (shouldRegenerate != true || !mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      await ref.read(profileControllerProvider.notifier).regenerateActivePlan(
            daysPerWeek: daysPerWeek,
            environment: environment,
          );
      messenger?.showSnackBar(
        SnackBar(
          content: Text('Generated new $daysPerWeek-day plan'),
        ),
      );
    } catch (error) {
      messenger?.showSnackBar(
        SnackBar(content: Text('Failed to regenerate plan: $error')),
      );
    }
  }

  Future<void> _editEquipment(
    UserProfile profile,
    TrainingEnvironment environment,
  ) async {
    final currentTags = decodeEquipmentTags(
      environment == TrainingEnvironment.gym
          ? profile.gymEquipmentJson
          : profile.homeEquipmentJson,
    );
    final updated = await showEquipmentEditorSheet(
      context,
      environment: environment,
      initialSelection: currentTags,
    );
    if (updated == null || !mounted) return;

    await ref.read(profileControllerProvider.notifier).updateEquipment(
          environment: environment,
          equipment: updated,
        );
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text('${environment.label} equipment updated'),
      ),
    );
  }

  Future<void> _exportBackup() async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      final savedLocation =
          await ref.read(profileControllerProvider.notifier).exportBackup();
      if (savedLocation == null) return;
      messenger?.showSnackBar(
        SnackBar(content: Text('Backup exported: $savedLocation')),
      );
    } catch (error) {
      messenger?.showSnackBar(
        SnackBar(content: Text('Export failed: $error')),
      );
    }
  }

  Future<void> _importBackup(UnitSystem unitSystem) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    BackupValidationResult? result;
    try {
      result = await ref
          .read(profileControllerProvider.notifier)
          .pickAndValidateBackup();
    } catch (error) {
      messenger?.showSnackBar(
        SnackBar(content: Text('Import failed: $error')),
      );
      return;
    }

    if (result == null || !mounted) return;

    if (!result.isValid || result.payload == null || result.summary == null) {
      await showDialog<void>(
        context: context,
        builder: (BuildContext dialogContext) {
          final theme = Theme.of(dialogContext);
          return AlertDialog(
            key: const Key('backup_validation_error_dialog'),
            title: const Text('Invalid Backup File'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Text(
                    'This file could not be restored because validation failed. '
                    'Your current data has not been modified.',
                  ),
                  const SizedBox(height: 12),
                  ...result!.errors.map(
                    (String err) => Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text(
                        '• $err',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.error,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            actions: <Widget>[
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('OK'),
              ),
            ],
          );
        },
      );
      return;
    }

    final summary = result.summary!;
    final parsedDate = DateTime.tryParse(summary.exportedAtIso)?.toLocal();
    final dateText = parsedDate == null
        ? summary.exportedAtIso
        : DateFormat('MMM d, yyyy · HH:mm').format(parsedDate);

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        final theme = Theme.of(dialogContext);
        return AlertDialog(
          key: const Key('backup_restore_confirm_dialog'),
          title: const Text('Restore JSON Backup?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              _SummaryRow(label: 'Exported', value: dateText),
              _SummaryRow(
                label: 'Workout sessions',
                value: summary.workoutSessionCount.toString(),
              ),
              _SummaryRow(
                label: 'Calorie entries',
                value: summary.calorieEntryCount.toString(),
              ),
              _SummaryRow(
                label: 'Weight logs',
                value: summary.weightLogCount.toString(),
              ),
              if (summary.customExerciseCount > 0)
                _SummaryRow(
                  label: 'Custom exercises',
                  value: summary.customExerciseCount.toString(),
                ),
              if (summary.hasProfile) ...<Widget>[
                _SummaryRow(
                  label: 'Profile weight',
                  value: formatBackupWeight(summary.profileWeightKg, unitSystem),
                ),
                _SummaryRow(
                  label: 'Profile goal',
                  value: formatBackupGoal(summary.profileGoal),
                ),
              ],
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: theme.colorScheme.errorContainer.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: <Widget>[
                    Icon(
                      Icons.warning_amber_rounded,
                      size: 18,
                      color: theme.colorScheme.onErrorContainer,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Warning: Current local data will be completely '
                        'replaced by this backup.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onErrorContainer,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              key: const Key('backup_restore_confirm_button'),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Restore Backup'),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) return;
    try {
      await ref
          .read(profileControllerProvider.notifier)
          .restoreBackup(result.payload!);
      messenger?.showSnackBar(
        const SnackBar(content: Text('Backup restored successfully')),
      );
    } catch (error) {
      messenger?.showSnackBar(
        SnackBar(content: Text('Restore failed: $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final profileAsync = ref.watch(activeProfileProvider);
    final targets = ref.watch(profileNutritionTargetsProvider);
    final controllerState = ref.watch(profileControllerProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: profileAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (Object error, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text('Unable to load profile: $error'),
          ),
        ),
        data: (UserProfile? profile) {
          if (profile == null) {
            return const Center(
              child: Text('No profile found. Complete onboarding to get started.'),
            );
          }

          _syncFieldsFromProfile(profile);

          final gymEquipment = decodeEquipmentTags(profile.gymEquipmentJson);
          final homeEquipment = decodeEquipmentTags(profile.homeEquipmentJson);

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
            children: <Widget>[
              if (targets != null) ...<Widget>[
                _DailyTargetsCard(
                  targets: targets,
                  goal: profile.goal,
                  weightKg: profile.weightKg,
                  unitSystem: profile.unitSystem,
                ),
                const SizedBox(height: 16),
              ],
              _buildBiometricsCard(context, profile, controllerState),
              const SizedBox(height: 16),
              WeightHistoryCard(
                unitSystem: profile.unitSystem,
                currentWeightKg: profile.weightKg,
              ),
              const SizedBox(height: 16),
              _buildEquipmentCard(context, profile, gymEquipment, homeEquipment),
              const SizedBox(height: 16),
              _buildPreferencesCard(context, profile),
              const SizedBox(height: 16),
              _buildBackupCard(context, profile, controllerState),
              if (kDebugMode) ...<Widget>[
                const SizedBox(height: 16),
                const DebugToolsCard(),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _buildBiometricsCard(
    BuildContext context,
    UserProfile profile,
    ProfileControllerState controllerState,
  ) {
    final theme = Theme.of(context);
    final weightUnitLabel =
        profile.unitSystem == UnitSystem.metric ? 'kg' : 'lbs';

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(Icons.person_outline, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Text(
                  'Biometrics & Goals',
                  style: theme.textTheme.titleMedium,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(
                  child: TextField(
                    key: const Key('profile_age_field'),
                    controller: _ageController,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: 'Age',
                      errorText: _fieldErrors['age'],
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    key: const Key('profile_weight_field'),
                    controller: _weightController,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: 'Weight ($weightUnitLabel)',
                      errorText: _fieldErrors['weight'],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (profile.unitSystem == UnitSystem.metric)
              TextField(
                key: const Key('profile_height_cm_field'),
                controller: _heightCmController,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: 'Height (cm)',
                  errorText: _fieldErrors['height'],
                ),
              )
            else
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(
                    child: TextField(
                      key: const Key('profile_height_ft_field'),
                      controller: _feetController,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: 'Height (ft)',
                        errorText: _fieldErrors['height'],
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      key: const Key('profile_height_in_field'),
                      controller: _inchesController,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Inches',
                      ),
                    ),
                  ),
                ],
              ),
            const SizedBox(height: 12),
            Text(
              'Biological Sex (for BMR formula)',
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 6),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<BiologicalSex>(
                key: const Key('profile_sex_segmented'),
                segments: BiologicalSex.values
                    .map(
                      (BiologicalSex sex) => ButtonSegment<BiologicalSex>(
                        value: sex,
                        label: Text(sex.label),
                      ),
                    )
                    .toList(growable: false),
                selected: <BiologicalSex>{_sex},
                onSelectionChanged: (Set<BiologicalSex> selection) {
                  setState(() => _sex = selection.first);
                },
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<ActivityLevel>(
              key: const Key('profile_activity_dropdown'),
              initialValue: _activityLevel,
              decoration: const InputDecoration(labelText: 'Activity Level'),
              isExpanded: true,
              items: ActivityLevel.values
                  .map(
                    (ActivityLevel level) => DropdownMenuItem<ActivityLevel>(
                      value: level,
                      child: Text(
                        level.label,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  )
                  .toList(growable: false),
              onChanged: (ActivityLevel? value) {
                if (value == null) return;
                setState(() => _activityLevel = value);
              },
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<FitnessGoal>(
              key: const Key('profile_goal_dropdown'),
              initialValue: _goal,
              decoration: const InputDecoration(labelText: 'Goal'),
              isExpanded: true,
              items: FitnessGoal.values
                  .map(
                    (FitnessGoal g) => DropdownMenuItem<FitnessGoal>(
                      value: g,
                      child: Text(
                        '${g.label} (${g.description})',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  )
                  .toList(growable: false),
              onChanged: (FitnessGoal? value) {
                if (value == null) return;
                setState(() => _goal = value);
              },
            ),
            const SizedBox(height: 12),
            Text(
              'Training Days per Week',
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 6),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<int>(
                key: const Key('profile_days_segmented'),
                segments: <int>[2, 3, 4, 5, 6]
                    .map(
                      (int d) => ButtonSegment<int>(
                        value: d,
                        label: Text('$d'),
                      ),
                    )
                    .toList(growable: false),
                selected: <int>{_daysPerWeek},
                onSelectionChanged: (Set<int> selection) {
                  setState(() => _daysPerWeek = selection.first);
                },
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                key: const Key('profile_save_button'),
                onPressed: controllerState.isSavingProfile
                    ? null
                    : () => _saveBiometrics(profile),
                icon: controllerState.isSavingProfile
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.check),
                label: const Text('Save Changes'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEquipmentCard(
    BuildContext context,
    UserProfile profile,
    List<EquipmentTag> gymEquipment,
    List<EquipmentTag> homeEquipment,
  ) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(Icons.fitness_center, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Text(
                  'Equipment Profiles',
                  style: theme.textTheme.titleMedium,
                ),
              ],
            ),
            const SizedBox(height: 8),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Gym Equipment'),
              subtitle: Text('${gymEquipment.length} items enabled'),
              trailing: OutlinedButton(
                key: const Key('profile_edit_gym_equipment_button'),
                onPressed: () =>
                    _editEquipment(profile, TrainingEnvironment.gym),
                child: const Text('Edit'),
              ),
            ),
            const Divider(),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Home Equipment'),
              subtitle: Text('${homeEquipment.length} items enabled'),
              trailing: OutlinedButton(
                key: const Key('profile_edit_home_equipment_button'),
                onPressed: () =>
                    _editEquipment(profile, TrainingEnvironment.home),
                child: const Text('Edit'),
              ),
            ),
            const Divider(),
            ListTile(
              key: const Key('profile_exercise_library_tile'),
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.menu_book_outlined),
              title: const Text('Exercise Library'),
              subtitle: const Text('Browse, search & create custom exercises'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push(AppRoutes.exercises),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPreferencesCard(BuildContext context, UserProfile profile) {
    final theme = Theme.of(context);
    final controller = ref.read(profileControllerProvider.notifier);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(Icons.tune, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Text(
                  'Preferences',
                  style: theme.textTheme.titleMedium,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'Unit System',
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 6),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<UnitSystem>(
                key: const Key('profile_unit_system_segmented'),
                segments: UnitSystem.values
                    .map(
                      (UnitSystem unit) => ButtonSegment<UnitSystem>(
                        value: unit,
                        label: Text(unit.label),
                      ),
                    )
                    .toList(growable: false),
                selected: <UnitSystem>{profile.unitSystem},
                onSelectionChanged: (Set<UnitSystem> selection) {
                  controller.updateUnitSystem(selection.first);
                },
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Theme Mode',
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 6),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<AppThemeMode>(
                key: const Key('profile_theme_mode_segmented'),
                segments: AppThemeMode.values
                    .map(
                      (AppThemeMode mode) => ButtonSegment<AppThemeMode>(
                        value: mode,
                        label: Text(mode.label),
                      ),
                    )
                    .toList(growable: false),
                selected: <AppThemeMode>{profile.themeMode},
                onSelectionChanged: (Set<AppThemeMode> selection) {
                  controller.updateThemeMode(selection.first);
                },
              ),
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              key: const Key('profile_wakelock_switch'),
              contentPadding: EdgeInsets.zero,
              title: const Text('Keep screen on during workouts'),
              subtitle: const Text('Active workout wakelock'),
              value: profile.wakelockEnabled,
              onChanged: controller.updateWakelockEnabled,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBackupCard(
    BuildContext context,
    UserProfile profile,
    ProfileControllerState controllerState,
  ) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(Icons.backup_outlined, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Text(
                  'Local Data & Backup',
                  style: theme.textTheme.titleMedium,
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Export all local profile, plan, workout, weight, and nutrition '
              'data to JSON, or restore a previous backup.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: <Widget>[
                Expanded(
                  child: FilledButton.tonalIcon(
                    key: const Key('profile_export_backup_button'),
                    onPressed: controllerState.isBusy ? null : _exportBackup,
                    icon: controllerState.isExporting
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.upload_file_outlined),
                    label: const Text('Export JSON Backup'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: <Widget>[
                Expanded(
                  child: OutlinedButton.icon(
                    key: const Key('profile_import_backup_button'),
                    onPressed: controllerState.isBusy
                        ? null
                        : () => _importBackup(profile.unitSystem),
                    icon: controllerState.isImporting
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.download_outlined),
                    label: const Text('Import JSON Backup'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _DailyTargetsCard extends StatelessWidget {
  const _DailyTargetsCard({
    required this.targets,
    required this.goal,
    required this.weightKg,
    required this.unitSystem,
  });

  final NutritionTargets targets;
  final FitnessGoal goal;
  final double weightKg;
  final UnitSystem unitSystem;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      key: const Key('profile_targets_card'),
      color: theme.colorScheme.primaryContainer.withValues(alpha: 0.45),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(
                  Icons.local_fire_department_outlined,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Daily Targets',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                Chip(
                  label: Text(goal.label),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              '${targets.targetCalories} kcal',
              key: const Key('profile_target_calories_text'),
              style: theme.textTheme.headlineMedium?.copyWith(
                color: theme.colorScheme.onPrimaryContainer,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              'Based on ${UnitConverter.formatWeight(weightKg, unitSystem)} · '
              'BMR ${targets.bmr.round()} · TDEE ${targets.tdee.round()}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: <Widget>[
                Expanded(
                  child: _MacroPill(
                    key: const Key('profile_target_protein_pill'),
                    label: 'Protein',
                    value: '${targets.proteinG}g',
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _MacroPill(
                    key: const Key('profile_target_fat_pill'),
                    label: 'Fat',
                    value: '${targets.fatG}g',
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _MacroPill(
                    key: const Key('profile_target_carbs_pill'),
                    label: 'Carbs',
                    value: '${targets.carbsG}g',
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _MacroPill extends StatelessWidget {
  const _MacroPill({
    super.key,
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Column(
        children: <Widget>[
          Text(
            value,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Text(
            value,
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
