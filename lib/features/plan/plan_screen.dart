import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/database/app_database.dart';
import '../../core/database/daos/plan_dao.dart';
import '../../core/domain/models/enums.dart';
import '../../core/providers/core_providers.dart';
import '../../core/router/app_router.dart';
import 'exercise_swap_sheet.dart';
import 'plan_providers.dart';

class PlanScreen extends ConsumerStatefulWidget {
  const PlanScreen({super.key});

  @override
  ConsumerState<PlanScreen> createState() => _PlanScreenState();
}

class _PlanScreenState extends ConsumerState<PlanScreen> {
  bool _isBusy = false;

  Future<void> _confirmAndSwitchEnvironment(
    TrainingEnvironment current,
    TrainingEnvironment target,
  ) async {
    if (_isBusy || current == target) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: Text('Switch Plan to ${target.label}?'),
          content: Text(
            'This generates and activates a new ${target.label} plan using your '
            'saved ${target.label} equipment checklist. Your current plan will '
            'be archived and all past workout logs are preserved.',
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text('Switch to ${target.label}'),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) return;

    setState(() => _isBusy = true);
    try {
      await ref.read(planActionsProvider).switchEnvironment(target);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Activated new ${target.label} plan.')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not switch plan: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _confirmAndRegeneratePlan(UserProfile profile) async {
    if (_isBusy) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text('Regenerate Plan?'),
          content: Text(
            'This refreshes your active plan for ${profile.daysPerWeek} days/week '
            'using your ${profile.activeEnvironment.label} equipment checklist. '
            'Any custom exercise swaps on the current plan will be reset, and '
            'all past workout logs are preserved.',
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Regenerate'),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) return;

    setState(() => _isBusy = true);
    try {
      await ref.read(planActionsProvider).regeneratePlan();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Workout plan regenerated.')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not regenerate plan: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _handleSwapExercise({
    required PlanExerciseWithDetail slot,
    required Set<EquipmentTag> availableEquipment,
  }) async {
    final selected = await showExerciseSwapSheet(
      context,
      movementPattern: slot.planExercise.movementPattern,
      currentExerciseId: slot.exercise.id,
      availableEquipment: availableEquipment,
    );
    if (selected == null || !mounted) return;

    try {
      await ref.read(planActionsProvider).swapExercise(
            planExerciseId: slot.planExercise.id,
            newExerciseId: selected.id,
          );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Swapped to ${selected.name}.')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not swap exercise: $error')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final planAsync = ref.watch(activePlanProvider);
    final profileAsync = ref.watch(activeProfileProvider);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Plan'),
        actions: <Widget>[
          IconButton(
            key: const Key('plan_exercise_library_button'),
            tooltip: 'Exercise Library',
            icon: const Icon(Icons.menu_book_outlined),
            onPressed: () => context.push(AppRoutes.exercises),
          ),
        ],
      ),
      body: planAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (Object error, StackTrace _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'Failed to load plan: $error',
              textAlign: TextAlign.center,
              style: TextStyle(color: colorScheme.error),
            ),
          ),
        ),
        data: (HydratedWorkoutPlan? hydratedPlan) {
          final profile = profileAsync.value;
          if (hydratedPlan == null || profile == null) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(
                      Icons.calendar_view_week_outlined,
                      size: 48,
                      color: colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'No active workout plan yet.',
                      style: theme.textTheme.titleMedium,
                    ),
                    if (profile != null) ...<Widget>[
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        onPressed: _isBusy
                            ? null
                            : () => _confirmAndRegeneratePlan(profile),
                        icon: const Icon(Icons.auto_awesome),
                        label: const Text('Generate Plan'),
                      ),
                    ],
                  ],
                ),
              ),
            );
          }

          final plan = hydratedPlan.plan;
          final nextIndex = hydratedPlan.days.isEmpty
              ? 0
              : plan.nextDayIndex % hydratedPlan.days.length;
          final availableEquipment = equipmentSetForEnvironment(
            profile,
            plan.environment,
          );

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: <Widget>[
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  plan.name,
                                  style: theme.textTheme.titleLarge,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '${plan.daysPerWeek} days / week · '
                                  '${hydratedPlan.days.length}-day rotation',
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (_isBusy)
                            const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Training Environment',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: SegmentedButton<TrainingEnvironment>(
                          key: const Key('plan_environment_switcher'),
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
                          selected: <TrainingEnvironment>{plan.environment},
                          onSelectionChanged: _isBusy
                              ? null
                              : (Set<TrainingEnvironment> selection) {
                                  if (selection.isEmpty) return;
                                  _confirmAndSwitchEnvironment(
                                    plan.environment,
                                    selection.first,
                                  );
                                },
                        ),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          key: const Key('plan_regenerate_button'),
                          onPressed: _isBusy
                              ? null
                              : () => _confirmAndRegeneratePlan(profile),
                          icon: const Icon(Icons.refresh),
                          label: const Text('Regenerate Plan'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Rotation Days',
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 10),
              for (var i = 0; i < hydratedPlan.days.length; i++) ...<Widget>[
                _PlanDayCard(
                  dayIndex: i,
                  totalDays: hydratedPlan.days.length,
                  hydratedDay: hydratedPlan.days[i],
                  isNext: i == nextIndex,
                  initiallyExpanded: i == nextIndex,
                  onSwap: (PlanExerciseWithDetail slot) => _handleSwapExercise(
                    slot: slot,
                    availableEquipment: availableEquipment,
                  ),
                ),
                if (i < hydratedPlan.days.length - 1)
                  const SizedBox(height: 10),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _PlanDayCard extends StatelessWidget {
  const _PlanDayCard({
    required this.dayIndex,
    required this.totalDays,
    required this.hydratedDay,
    required this.isNext,
    required this.initiallyExpanded,
    required this.onSwap,
  });

  final int dayIndex;
  final int totalDays;
  final HydratedPlanDay hydratedDay;
  final bool isNext;
  final bool initiallyExpanded;
  final ValueChanged<PlanExerciseWithDetail> onSwap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Card(
      key: Key('plan_day_card_${hydratedDay.day.id}'),
      child: ExpansionTile(
        initiallyExpanded: initiallyExpanded,
        shape: const Border(),
        collapsedShape: const Border(),
        tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        title: Row(
          children: <Widget>[
            Expanded(
              child: Text(
                'Day ${dayIndex + 1} of $totalDays · ${hydratedDay.day.label}',
                style: theme.textTheme.titleMedium,
              ),
            ),
            if (isNext)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'Next',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colorScheme.onPrimaryContainer,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
          ],
        ),
        subtitle: Text(
          '${hydratedDay.exercises.length} exercises',
          style: theme.textTheme.bodySmall?.copyWith(
            color: colorScheme.onSurfaceVariant,
          ),
        ),
        children: <Widget>[
          const Divider(),
          for (var i = 0; i < hydratedDay.exercises.length; i++) ...<Widget>[
            _PlanExerciseRow(
              slot: hydratedDay.exercises[i],
              onSwap: () => onSwap(hydratedDay.exercises[i]),
            ),
            if (i < hydratedDay.exercises.length - 1) const Divider(),
          ],
        ],
      ),
    );
  }
}

class _PlanExerciseRow extends StatelessWidget {
  const _PlanExerciseRow({
    required this.slot,
    required this.onSwap,
  });

  final PlanExerciseWithDetail slot;
  final VoidCallback onSwap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final pe = slot.planExercise;
    final ex = slot.exercise;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          Expanded(
            child: InkWell(
              key: Key('plan_exercise_progress_${ex.id}'),
              borderRadius: BorderRadius.circular(8),
              onTap: () => context.push(AppRoutes.exerciseProgress(ex.id)),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      ex.name,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${pe.targetSets} sets · ${pe.repMin}–${pe.repMax} reps · '
                      'Rest ${_formatRest(pe.restSeconds)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${pe.movementPattern.label} · ${ex.primaryMuscle}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          TextButton.icon(
            key: Key('plan_swap_${pe.id}'),
            onPressed: onSwap,
            icon: const Icon(Icons.swap_horiz, size: 18),
            label: const Text('Swap'),
          ),
        ],
      ),
    );
  }
}

String _formatRest(int seconds) {
  if (seconds < 60) return '${seconds}s';
  final minutes = seconds ~/ 60;
  final rem = seconds % 60;
  if (rem == 0) return '${minutes}m';
  return '${minutes}m ${rem}s';
}
