import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/database/daos/workout_dao.dart';
import '../../core/domain/models/enums.dart';
import '../../core/domain/unit_converter.dart';
import '../../core/providers/core_providers.dart';
import '../../core/router/app_router.dart';
import 'today_providers.dart';

class TodayScreen extends ConsumerStatefulWidget {
  const TodayScreen({super.key, this.onQuickLog});

  /// Callback invoked when the user taps **+ Quick Log** in Today's Nutrition
  /// card. Defaults to `context.go('/calories')` when `null`.
  final VoidCallback? onQuickLog;

  @override
  ConsumerState<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends ConsumerState<TodayScreen> {
  bool _isStarting = false;

  Future<void> _handleStartWorkout(ResolvedNextWorkout next) async {
    if (_isStarting) return;
    setState(() => _isStarting = true);
    try {
      final sessionId = await startWorkout(ref, resolvedOverride: next);
      if (mounted) {
        await context.push('/workout/$sessionId');
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not start workout: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _isStarting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final activeSessionAsync = ref.watch(inProgressSessionProvider);
    final nextWorkoutAsync = ref.watch(nextWorkoutDayProvider);
    final nutritionAsync = ref.watch(todayNutritionSummaryProvider);
    final recentSessionsAsync = ref.watch(recentCompletedSessionsProvider);
    final profileAsync = ref.watch(activeProfileProvider);
    final unitSystem = profileAsync.value?.unitSystem ?? UnitSystem.metric;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Today'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: <Widget>[
          if (activeSessionAsync.value != null) ...<Widget>[
            _ResumeWorkoutBanner(
              hydratedSession: activeSessionAsync.value!,
              onResume: () => context.push(
                '/workout/${activeSessionAsync.value!.session.id}',
              ),
            ),
            const SizedBox(height: 16),
          ],
          _NextWorkoutCard(
            nextWorkoutAsync: nextWorkoutAsync,
            isStarting: _isStarting,
            onEnvironmentSelected: (
              TrainingEnvironment baseEnv,
              TrainingEnvironment selected,
            ) {
              final notifier =
                  ref.read(sessionEnvironmentOverrideProvider.notifier);
              notifier.setOverride(selected == baseEnv ? null : selected);
            },
            onStartWorkout: _handleStartWorkout,
          ),
          const SizedBox(height: 16),
          _TodayNutritionCard(
            nutritionAsync: nutritionAsync,
            onQuickLog: widget.onQuickLog ?? () => context.go('/calories'),
          ),
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              Text(
                'Recent Workouts',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              TextButton(
                key: const Key('today_view_all_history_button'),
                onPressed: () => context.push(AppRoutes.history),
                child: const Text('View All'),
              ),
            ],
          ),
          const SizedBox(height: 6),
          _RecentWorkoutsSection(
            recentSessionsAsync: recentSessionsAsync,
            unitSystem: unitSystem,
            onSessionTap: (int sessionId) =>
                context.push('/today/history/$sessionId'),
          ),
        ],
      ),
    );
  }
}

class _ResumeWorkoutBanner extends StatelessWidget {
  const _ResumeWorkoutBanner({
    required this.hydratedSession,
    required this.onResume,
  });

  final HydratedWorkoutSession hydratedSession;
  final VoidCallback onResume;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final session = hydratedSession.session;

    var totalSets = 0;
    var completedSets = 0;
    for (final ex in hydratedSession.exercises) {
      totalSets += ex.sets.length;
      for (final s in ex.sets) {
        if (s.isCompleted) completedSets++;
      }
    }

    return Card(
      key: const Key('today_resume_banner'),
      color: colorScheme.primaryContainer,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: colorScheme.primary.withValues(alpha: 0.4)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(
                  Icons.play_circle_fill,
                  color: colorScheme.onPrimaryContainer,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Workout in progress',
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: colorScheme.onPrimaryContainer,
                    ),
                  ),
                ),
                _EnvironmentBadge(
                  environment: session.environmentUsed,
                  backgroundColor: colorScheme.surface.withValues(alpha: 0.7),
                  foregroundColor: colorScheme.onSurface,
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              '${session.dayLabel} · $completedSets/$totalSets sets completed',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colorScheme.onPrimaryContainer,
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                key: const Key('today_resume_button'),
                onPressed: onResume,
                icon: const Icon(Icons.arrow_forward),
                label: const Text('Resume Workout'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NextWorkoutCard extends StatelessWidget {
  const _NextWorkoutCard({
    required this.nextWorkoutAsync,
    required this.isStarting,
    required this.onEnvironmentSelected,
    required this.onStartWorkout,
  });

  final AsyncValue<ResolvedNextWorkout?> nextWorkoutAsync;
  final bool isStarting;
  final void Function(TrainingEnvironment base, TrainingEnvironment selected)
      onEnvironmentSelected;
  final ValueChanged<ResolvedNextWorkout> onStartWorkout;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Card(
      key: const Key('today_next_workout_card'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: nextWorkoutAsync.when(
          loading: () => const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (Object error, StackTrace _) => Text(
            'Could not load next workout: $error',
            style: TextStyle(color: colorScheme.error),
          ),
          data: (ResolvedNextWorkout? next) {
            if (next == null) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'Next Workout',
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'No active workout plan found. Visit the Plan tab to create one.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              );
            }

            final dayNumber = next.dayIndex + 1;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            'NEXT WORKOUT',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colorScheme.primary,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.6,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Day $dayNumber of ${next.totalDays} · '
                            '${next.planDay.label}',
                            style: theme.textTheme.titleLarge,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            next.isOverridden
                                ? '${next.slots.length} exercises · '
                                    '${next.effectiveEnvironment.label} today (override)'
                                : '${next.slots.length} exercises',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: next.isOverridden
                                  ? colorScheme.primary
                                  : colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    Text(
                      'Today:',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    ChoiceChip(
                      key: const Key('today_env_chip_gym'),
                      label: const Text('Gym'),
                      avatar: const Icon(Icons.fitness_center, size: 16),
                      selected:
                          next.effectiveEnvironment == TrainingEnvironment.gym,
                      onSelected: (_) => onEnvironmentSelected(
                        next.baseEnvironment,
                        TrainingEnvironment.gym,
                      ),
                    ),
                    ChoiceChip(
                      key: const Key('today_env_chip_home'),
                      label: const Text('Home'),
                      avatar: const Icon(Icons.home_outlined, size: 16),
                      selected:
                          next.effectiveEnvironment == TrainingEnvironment.home,
                      onSelected: (_) => onEnvironmentSelected(
                        next.baseEnvironment,
                        TrainingEnvironment.home,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const Divider(),
                const SizedBox(height: 8),
                for (final slot in next.slots)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            slot.resolvedExercise.name,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        if (slot.wasSubstituted) ...<Widget>[
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: colorScheme.tertiaryContainer,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              'Swapped',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: colorScheme.onTertiaryContainer,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                        Text(
                          '${slot.targetSets}×${slot.repMin}–${slot.repMax}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    key: const Key('today_start_workout_button'),
                    onPressed:
                        isStarting ? null : () => onStartWorkout(next),
                    icon: isStarting
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.play_arrow),
                    label: Text(isStarting ? 'Starting…' : 'Start Workout'),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _TodayNutritionCard extends StatelessWidget {
  const _TodayNutritionCard({
    required this.nutritionAsync,
    required this.onQuickLog,
  });

  final AsyncValue<TodayNutritionSummary?> nutritionAsync;
  final VoidCallback onQuickLog;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Card(
      key: const Key('today_nutrition_card'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: nutritionAsync.when(
          loading: () => const Padding(
            padding: EdgeInsets.symmetric(vertical: 20),
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (Object error, StackTrace _) => Text(
            'Could not load nutrition summary: $error',
            style: TextStyle(color: colorScheme.error),
          ),
          data: (TodayNutritionSummary? summary) {
            if (summary == null) {
              return const SizedBox.shrink();
            }

            final calLogged = summary.totals.calories;
            final calTarget = summary.targets.targetCalories;
            final calProgress =
                calTarget > 0 ? (calLogged / calTarget).clamp(0.0, 1.0) : 0.0;

            final proLogged = summary.totals.proteinG;
            final proTarget = summary.targets.proteinG;
            final proProgress =
                proTarget > 0 ? (proLogged / proTarget).clamp(0.0, 1.0) : 0.0;

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        "Today's Nutrition",
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                    FilledButton.tonalIcon(
                      key: const Key('today_quick_log_button'),
                      onPressed: onQuickLog,
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('Quick Log'),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _MacroProgressBar(
                  label: 'Calories',
                  valueText: '$calLogged / $calTarget kcal',
                  progress: calProgress,
                  color: colorScheme.primary,
                ),
                const SizedBox(height: 12),
                _MacroProgressBar(
                  label: 'Protein',
                  valueText: '$proLogged / $proTarget g',
                  progress: proProgress,
                  color: colorScheme.secondary,
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _MacroProgressBar extends StatelessWidget {
  const _MacroProgressBar({
    required this.label,
    required this.valueText,
    required this.progress,
    required this.color,
  });

  final String label;
  final String valueText;
  final double progress;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w500,
              ),
            ),
            Text(
              valueText,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        LinearProgressIndicator(
          value: progress,
          color: color,
        ),
      ],
    );
  }
}

class _RecentWorkoutsSection extends StatelessWidget {
  const _RecentWorkoutsSection({
    required this.recentSessionsAsync,
    required this.unitSystem,
    required this.onSessionTap,
  });

  final AsyncValue<List<WorkoutSessionSummary>> recentSessionsAsync;
  final UnitSystem unitSystem;
  final ValueChanged<int> onSessionTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final dateFormat = DateFormat.yMMMd();

    return recentSessionsAsync.when(
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: 20),
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (Object error, StackTrace _) => Text(
        'Could not load recent workouts: $error',
        style: TextStyle(color: colorScheme.error),
      ),
      data: (List<WorkoutSessionSummary> sessions) {
        if (sessions.isEmpty) {
          return Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Text(
                'No completed workouts yet. Start your first session above to '
                'begin tracking history and PRs.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          );
        }

        return Column(
          children: <Widget>[
            for (var i = 0; i < sessions.length; i++) ...<Widget>[
              Card(
                key: Key('recent_workout_${sessions[i].session.id}'),
                child: InkWell(
                  onTap: () => onSessionTap(sessions[i].session.id),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Row(
                                children: <Widget>[
                                  Flexible(
                                    child: Text(
                                      sessions[i].session.dayLabel,
                                      style: theme.textTheme.titleSmall
                                          ?.copyWith(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  _EnvironmentBadge(
                                    environment:
                                        sessions[i].session.environmentUsed,
                                    backgroundColor:
                                        colorScheme.surfaceContainerHighest,
                                    foregroundColor:
                                        colorScheme.onSurfaceVariant,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${dateFormat.format(sessions[i].session.completedAt ?? sessions[i].session.startedAt)} · '
                                '${sessions[i].completedSets} sets · '
                                '${UnitConverter.formatWeight(sessions[i].totalVolumeKg, unitSystem)} vol',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          Icons.chevron_right,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (i < sessions.length - 1) const SizedBox(height: 10),
            ],
          ],
        );
      },
    );
  }
}

class _EnvironmentBadge extends StatelessWidget {
  const _EnvironmentBadge({
    required this.environment,
    required this.backgroundColor,
    required this.foregroundColor,
  });

  final TrainingEnvironment environment;
  final Color backgroundColor;
  final Color foregroundColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        environment.label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: foregroundColor,
              fontWeight: FontWeight.w600,
            ),
      ),
    );
  }
}
