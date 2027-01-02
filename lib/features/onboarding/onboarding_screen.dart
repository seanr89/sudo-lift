import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/domain/models/enums.dart';
import '../../core/domain/models/exercise_item.dart';
import '../../core/domain/models/generated_plan.dart';
import '../../core/domain/models/nutrition_targets.dart';
import '../../core/providers/core_providers.dart';
import '../../core/router/app_router.dart';
import 'onboarding_controller.dart';

/// 3-step onboarding wizard collecting biometrics, goal/schedule, and
/// equipment profile with live calorie/macro and workout split previews.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key, this.isRerun = false});

  /// When `true`, pre-fills inputs from the active profile, records the run as
  /// [SetupRunSource.rerunSetup], and returns to [AppRoutes.home] on finish.
  final bool isRerun;

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  late final ScrollController _scrollController;
  late final TextEditingController _ageController;
  late final TextEditingController _heightCmController;
  late final TextEditingController _feetController;
  late final TextEditingController _inchesController;
  late final TextEditingController _weightController;

  @override
  void initState() {
    super.initState();
    final initial = ref.read(onboardingControllerProvider);
    _scrollController = ScrollController();
    _ageController = TextEditingController(text: initial.ageText);
    _heightCmController = TextEditingController(text: initial.heightCmText);
    _feetController = TextEditingController(text: initial.feetText);
    _inchesController = TextEditingController(text: initial.inchesText);
    _weightController = TextEditingController(text: initial.weightText);

    if (widget.isRerun) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final profile = ref.read(activeProfileProvider).value;
        if (profile != null) {
          ref.read(onboardingControllerProvider.notifier).loadFromProfile(
                profile,
              );
          final updated = ref.read(onboardingControllerProvider);
          _setControllerText(_ageController, updated.ageText);
          _syncUnitControllers(updated);
        }
      });
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _ageController.dispose();
    _heightCmController.dispose();
    _feetController.dispose();
    _inchesController.dispose();
    _weightController.dispose();
    super.dispose();
  }

  void _syncUnitControllers(OnboardingState next) {
    _setControllerText(_heightCmController, next.heightCmText);
    _setControllerText(_feetController, next.feetText);
    _setControllerText(_inchesController, next.inchesText);
    _setControllerText(_weightController, next.weightText);
  }

  void _setControllerText(TextEditingController controller, String value) {
    if (controller.text == value) return;
    controller.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
  }

  Future<void> _onPrimaryPressed(OnboardingState state) async {
    FocusScope.of(context).unfocus();
    final controller = ref.read(onboardingControllerProvider.notifier);
    if (state.step < 2) {
      controller.nextStep();
      return;
    }
    final saved = await controller.completeOnboarding(isRerun: widget.isRerun);
    if (saved && widget.isRerun && mounted) {
      context.go(AppRoutes.home);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<UnitSystem>(
      onboardingControllerProvider.select((OnboardingState s) => s.unitSystem),
      (UnitSystem? previous, UnitSystem next) {
        if (previous != null && previous != next) {
          _syncUnitControllers(ref.read(onboardingControllerProvider));
        }
      },
    );

    ref.listen<int>(
      onboardingControllerProvider.select((OnboardingState s) => s.step),
      (int? previous, int next) {
        if (previous != null && previous != next && _scrollController.hasClients) {
          _scrollController.jumpTo(0);
        }
      },
    );

    final state = ref.watch(onboardingControllerProvider);
    final controller = ref.read(onboardingControllerProvider.notifier);
    final catalog =
        ref.watch(allExercisesProvider).value ?? const <ExerciseItem>[];
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isRerun ? 'Re-run Setup' : 'Setup Sudo Lift'),
        actions: <Widget>[
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Center(
              child: Text(
                'Step ${state.step + 1} of 3',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(4),
          child: LinearProgressIndicator(
            value: (state.step + 1) / 3,
            minHeight: 4,
            borderRadius: BorderRadius.zero,
          ),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: <Widget>[
            Expanded(
              child: SingleChildScrollView(
                controller: _scrollController,
                padding: const EdgeInsets.all(16),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: switch (state.step) {
                      0 => _BiometricsStep(
                          state: state,
                          controller: controller,
                          ageController: _ageController,
                          heightCmController: _heightCmController,
                          feetController: _feetController,
                          inchesController: _inchesController,
                          weightController: _weightController,
                        ),
                      1 => _GoalAndScheduleStep(
                          state: state,
                          controller: controller,
                        ),
                      _ => _EquipmentAndPreviewStep(
                          state: state,
                          controller: controller,
                          catalog: catalog,
                        ),
                    },
                  ),
                ),
              ),
            ),
            if (state.submitError != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Text(
                  state.submitError!,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            Container(
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                border: Border(
                  top: BorderSide(color: theme.colorScheme.outlineVariant),
                ),
              ),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: Row(
                    children: <Widget>[
                      if (state.step > 0) ...<Widget>[
                        Expanded(
                          child: OutlinedButton(
                            key: const Key('onboarding_back_button'),
                            onPressed: state.isSaving
                                ? null
                                : () {
                                    FocusScope.of(context).unfocus();
                                    controller.previousStep();
                                  },
                            child: const Text('Back'),
                          ),
                        ),
                        const SizedBox(width: 12),
                      ],
                      Expanded(
                        flex: 2,
                        child: FilledButton(
                          key: Key(
                            state.step < 2
                                ? 'onboarding_next_button'
                                : 'onboarding_finish_button',
                          ),
                          onPressed: state.isSaving
                              ? null
                              : () => _onPrimaryPressed(state),
                          child: state.isSaving
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : Text(state.step < 2 ? 'Next' : 'Finish'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BiometricsStep extends StatelessWidget {
  const _BiometricsStep({
    required this.state,
    required this.controller,
    required this.ageController,
    required this.heightCmController,
    required this.feetController,
    required this.inchesController,
    required this.weightController,
  });

  final OnboardingState state;
  final OnboardingController controller;
  final TextEditingController ageController;
  final TextEditingController heightCmController;
  final TextEditingController feetController;
  final TextEditingController inchesController;
  final TextEditingController weightController;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isMetric = state.unitSystem == UnitSystem.metric;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text('Your Biometrics', style: theme.textTheme.headlineSmall),
        const SizedBox(height: 6),
        Text(
          'Used locally on your device to calculate calorie and macro targets.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 20),
        Text('Units', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        SegmentedButton<UnitSystem>(
          key: const Key('onboarding_unit_toggle'),
          segments: const <ButtonSegment<UnitSystem>>[
            ButtonSegment<UnitSystem>(
              value: UnitSystem.metric,
              label: Text('Metric (kg, cm)'),
            ),
            ButtonSegment<UnitSystem>(
              value: UnitSystem.imperial,
              label: Text('Imperial (lbs, ft/in)'),
            ),
          ],
          selected: <UnitSystem>{state.unitSystem},
          onSelectionChanged: (Set<UnitSystem> selection) {
            controller.setUnitSystem(selection.first);
          },
        ),
        const SizedBox(height: 20),
        Text('Sex', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        SegmentedButton<BiologicalSex>(
          key: const Key('onboarding_sex_toggle'),
          segments: const <ButtonSegment<BiologicalSex>>[
            ButtonSegment<BiologicalSex>(
              value: BiologicalSex.male,
              label: Text('Male'),
            ),
            ButtonSegment<BiologicalSex>(
              value: BiologicalSex.female,
              label: Text('Female'),
            ),
          ],
          selected: <BiologicalSex>{state.sex},
          onSelectionChanged: (Set<BiologicalSex> selection) {
            controller.setSex(selection.first);
          },
        ),
        const SizedBox(height: 6),
        Text(
          'Used only for the Mifflin–St Jeor BMR formula.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 20),
        TextFormField(
          key: const Key('onboarding_age_field'),
          controller: ageController,
          decoration: InputDecoration(
            labelText: 'Age',
            suffixText: 'years',
            errorText: state.fieldErrors['age'],
          ),
          keyboardType: TextInputType.number,
          inputFormatters: <TextInputFormatter>[
            FilteringTextInputFormatter.digitsOnly,
          ],
          onChanged: controller.setAgeText,
        ),
        const SizedBox(height: 16),
        if (isMetric)
          TextFormField(
            key: const Key('onboarding_height_cm_field'),
            controller: heightCmController,
            decoration: InputDecoration(
              labelText: 'Height',
              suffixText: 'cm',
              errorText: state.fieldErrors['height'],
            ),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: controller.setHeightCmText,
          )
        else
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: TextFormField(
                      key: const Key('onboarding_height_ft_field'),
                      controller: feetController,
                      decoration: const InputDecoration(
                        labelText: 'Height (ft)',
                        suffixText: 'ft',
                      ),
                      keyboardType: TextInputType.number,
                      inputFormatters: <TextInputFormatter>[
                        FilteringTextInputFormatter.digitsOnly,
                      ],
                      onChanged: controller.setFeetText,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      key: const Key('onboarding_height_in_field'),
                      controller: inchesController,
                      decoration: const InputDecoration(
                        labelText: 'Inches',
                        suffixText: 'in',
                      ),
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      onChanged: controller.setInchesText,
                    ),
                  ),
                ],
              ),
              if (state.fieldErrors['height'] != null) ...<Widget>[
                const SizedBox(height: 6),
                Padding(
                  padding: const EdgeInsets.only(left: 12),
                  child: Text(
                    state.fieldErrors['height']!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  ),
                ),
              ],
            ],
          ),
        const SizedBox(height: 16),
        TextFormField(
          key: const Key('onboarding_weight_field'),
          controller: weightController,
          decoration: InputDecoration(
            labelText: 'Body Weight',
            suffixText: isMetric ? 'kg' : 'lbs',
            errorText: state.fieldErrors['weight'],
          ),
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: controller.setWeightText,
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}

class _GoalAndScheduleStep extends StatelessWidget {
  const _GoalAndScheduleStep({
    required this.state,
    required this.controller,
  });

  final OnboardingState state;
  final OnboardingController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text('Activity & Goal', style: theme.textTheme.headlineSmall),
        const SizedBox(height: 6),
        Text(
          'Choose how active you are outside the gym and your current target.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 20),
        Text('Activity Level', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        for (final level in ActivityLevel.values) ...<Widget>[
          _SelectableOptionCard(
            key: Key('onboarding_activity_${level.dbValue}'),
            title: level.label,
            subtitle: level.description,
            selected: state.activityLevel == level,
            onTap: () => controller.setActivityLevel(level),
          ),
          const SizedBox(height: 8),
        ],
        const SizedBox(height: 12),
        Text('Goal', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        for (final goal in FitnessGoal.values) ...<Widget>[
          _SelectableOptionCard(
            key: Key('onboarding_goal_${goal.dbValue}'),
            title: goal.label,
            subtitle: goal.description,
            selected: state.goal == goal,
            onTap: () => controller.setGoal(goal),
          ),
          const SizedBox(height: 8),
        ],
        const SizedBox(height: 12),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 4,
          children: <Widget>[
            Text('Training Days / Week', style: theme.textTheme.titleMedium),
            Chip(
              label: Text(state.previewSplitType.label),
              visualDensity: VisualDensity.compact,
            ),
          ],
        ),
        const SizedBox(height: 8),
        SegmentedButton<int>(
          key: const Key('onboarding_days_toggle'),
          segments: const <ButtonSegment<int>>[
            ButtonSegment<int>(value: 2, label: Text('2')),
            ButtonSegment<int>(value: 3, label: Text('3')),
            ButtonSegment<int>(value: 4, label: Text('4')),
            ButtonSegment<int>(value: 5, label: Text('5')),
            ButtonSegment<int>(value: 6, label: Text('6')),
          ],
          selected: <int>{state.daysPerWeek},
          onSelectionChanged: (Set<int> selection) {
            controller.setDaysPerWeek(selection.first);
          },
        ),
        const SizedBox(height: 8),
        Text(
          '${state.daysPerWeek} days/week uses a ${state.previewSplitType.label} '
          'sequential rotation.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _EquipmentAndPreviewStep extends StatelessWidget {
  const _EquipmentAndPreviewStep({
    required this.state,
    required this.controller,
    required this.catalog,
  });

  final OnboardingState state;
  final OnboardingController controller;
  final List<ExerciseItem> catalog;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final activeEquipment = state.activeEquipment;
    final previewTargets = state.previewTargets;
    final previewPlan = state.previewPlan(catalog);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text('Training Location', style: theme.textTheme.headlineSmall),
        const SizedBox(height: 6),
        Text(
          'Pick where you train most often. You can edit both Gym and Home '
          'profiles anytime in Profile.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 16),
        SegmentedButton<TrainingEnvironment>(
          key: const Key('onboarding_environment_toggle'),
          segments: const <ButtonSegment<TrainingEnvironment>>[
            ButtonSegment<TrainingEnvironment>(
              value: TrainingEnvironment.gym,
              icon: Icon(Icons.fitness_center),
              label: Text('Gym'),
            ),
            ButtonSegment<TrainingEnvironment>(
              value: TrainingEnvironment.home,
              icon: Icon(Icons.home_outlined),
              label: Text('Home'),
            ),
          ],
          selected: <TrainingEnvironment>{state.primaryEnvironment},
          onSelectionChanged: (Set<TrainingEnvironment> selection) {
            controller.setPrimaryEnvironment(selection.first);
          },
        ),
        const SizedBox(height: 16),
        Text(
          '${state.primaryEnvironment.label} Equipment',
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        Card(
          child: Column(
            children: <Widget>[
              for (int i = 0; i < EquipmentTag.values.length; i++) ...<Widget>[
                Builder(
                  builder: (BuildContext context) {
                    final tag = EquipmentTag.values[i];
                    final isBodyweight = tag == EquipmentTag.bodyweight;
                    final checked =
                        isBodyweight || activeEquipment.contains(tag);
                    return CheckboxListTile(
                      key: Key('onboarding_equipment_${tag.dbValue}'),
                      title: Text(tag.label),
                      subtitle: isBodyweight
                          ? const Text('Always included as a fallback')
                          : null,
                      value: checked,
                      onChanged: isBodyweight
                          ? null
                          : (_) => controller.toggleEquipment(tag),
                    );
                  },
                ),
                if (i < EquipmentTag.values.length - 1) const Divider(),
              ],
            ],
          ),
        ),
        const SizedBox(height: 20),
        _LivePreviewCard(
          targets: previewTargets,
          plan: previewPlan,
          splitType: state.previewSplitType,
          daysPerWeek: state.daysPerWeek,
        ),
      ],
    );
  }
}

class _LivePreviewCard extends StatelessWidget {
  const _LivePreviewCard({
    required this.targets,
    required this.plan,
    required this.splitType,
    required this.daysPerWeek,
  });

  final NutritionTargets? targets;
  final GeneratedPlan? plan;
  final SplitType splitType;
  final int daysPerWeek;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Card(
      color: colors.primaryContainer.withValues(alpha: 0.45),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(Icons.auto_awesome, color: colors.primary, size: 20),
                const SizedBox(width: 8),
                Text('Live Preview', style: theme.textTheme.titleMedium),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              plan?.name ?? '${splitType.label} ($daysPerWeek days/week)',
              style: theme.textTheme.titleLarge,
            ),
            if (plan != null) ...<Widget>[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  for (final day in plan!.days)
                    Chip(
                      label: Text('${day.label} (${day.exercises.length})'),
                      visualDensity: VisualDensity.compact,
                    ),
                ],
              ),
            ],
            if (targets != null) ...<Widget>[
              const SizedBox(height: 16),
              const Divider(),
              const SizedBox(height: 12),
              Text(
                'Daily Nutrition Targets',
                style: theme.textTheme.titleSmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 16,
                runSpacing: 8,
                children: <Widget>[
                  _MacroStat(
                    label: 'Calories',
                    value: '${targets!.targetCalories} kcal',
                  ),
                  _MacroStat(
                    label: 'Protein',
                    value: '${targets!.proteinG} g',
                  ),
                  _MacroStat(
                    label: 'Fat',
                    value: '${targets!.fatG} g',
                  ),
                  _MacroStat(
                    label: 'Carbs',
                    value: '${targets!.carbsG} g',
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MacroStat extends StatelessWidget {
  const _MacroStat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        Text(
          value,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

class _SelectableOptionCard extends StatelessWidget {
  const _SelectableOptionCard({
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Card(
      color: selected
          ? colors.secondaryContainer.withValues(alpha: 0.6)
          : colors.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: selected ? colors.primary : colors.outlineVariant,
          width: selected ? 2 : 1,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      title,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Icon(
                selected ? Icons.check_circle : Icons.circle_outlined,
                color: selected ? colors.primary : colors.outline,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
