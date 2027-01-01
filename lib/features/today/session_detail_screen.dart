import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/database/app_database.dart';
import '../../core/domain/models/enums.dart';
import '../../core/domain/unit_converter.dart';
import '../../core/providers/core_providers.dart';
import '../../core/router/app_router.dart';
import 'today_providers.dart';

class SessionDetailScreen extends ConsumerWidget {
  const SessionDetailScreen({super.key, required this.sessionId});

  final int sessionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detailAsync = ref.watch(sessionDetailProvider(sessionId));
    final profileAsync = ref.watch(activeProfileProvider);
    final unitSystem = profileAsync.value?.unitSystem ?? UnitSystem.metric;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final dateFormat = DateFormat.yMMMd();

    return Scaffold(
      appBar: AppBar(
        title: Text(
          detailAsync.value?.hydratedSession.session.dayLabel ??
              'Workout Details',
        ),
      ),
      body: detailAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (Object error, StackTrace _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'Failed to load workout details: $error',
              textAlign: TextAlign.center,
              style: TextStyle(color: colorScheme.error),
            ),
          ),
        ),
        data: (SessionDetailData? detail) {
          if (detail == null) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('Workout session not found.'),
              ),
            );
          }

          final session = detail.hydratedSession.session;
          final displayDate = session.completedAt ?? session.startedAt;

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: <Widget>[
              Card(
                key: const Key('session_detail_summary_card'),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              session.dayLabel,
                              style: theme.textTheme.titleLarge,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: colorScheme.secondaryContainer,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              session.environmentUsed.label,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: colorScheme.onSecondaryContainer,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        dateFormat.format(displayDate),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 14),
                      const Divider(),
                      const SizedBox(height: 12),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: _SummaryStat(
                              label: 'Completed Sets',
                              value: '${detail.completedSetsCount}',
                            ),
                          ),
                          Expanded(
                            child: _SummaryStat(
                              label: 'Total Volume',
                              value: UnitConverter.formatWeight(
                                detail.totalVolumeKg,
                                unitSystem,
                              ),
                            ),
                          ),
                          Expanded(
                            child: _SummaryStat(
                              label: 'Exercises',
                              value: '${detail.exerciseDetails.length}',
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              for (var i = 0; i < detail.exerciseDetails.length; i++) ...<Widget>[
                _SessionExerciseCard(
                  detail: detail.exerciseDetails[i],
                  unitSystem: unitSystem,
                ),
                if (i < detail.exerciseDetails.length - 1)
                  const SizedBox(height: 12),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _SummaryStat extends StatelessWidget {
  const _SummaryStat({required this.label, required this.value});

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
        const SizedBox(height: 2),
        Text(
          value,
          style: theme.textTheme.titleMedium,
        ),
      ],
    );
  }
}

class _SessionExerciseCard extends StatelessWidget {
  const _SessionExerciseCard({
    required this.detail,
    required this.unitSystem,
  });

  final SessionExerciseDetail detail;
  final UnitSystem unitSystem;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final exercise = detail.exerciseWithSets.exercise;
    final sets = detail.exerciseWithSets.sets;

    return Card(
      key: Key('session_detail_exercise_${exercise.id}'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            InkWell(
              key: Key('session_detail_exercise_progress_${exercise.id}'),
              borderRadius: BorderRadius.circular(8),
              onTap: () => context.push(
                AppRoutes.exerciseProgress(exercise.id),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            exercise.name,
                            style: theme.textTheme.titleMedium,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${exercise.movementPattern.label} · '
                            '${exercise.primaryMuscle}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (detail.isPr) ...<Widget>[
                      Container(
                        key: Key('pr_badge_${exercise.id}'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: colorScheme.tertiaryContainer,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Icon(
                              Icons.emoji_events,
                              size: 14,
                              color: colorScheme.onTertiaryContainer,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              detail.prLabel ?? 'PR',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: colorScheme.onTertiaryContainer,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                    ],
                    Icon(
                      Icons.show_chart,
                      size: 18,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            const Divider(),
            const SizedBox(height: 8),
            Row(
              children: <Widget>[
                SizedBox(
                  width: 48,
                  child: Text(
                    'Set',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    'Load',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                SizedBox(
                  width: 64,
                  child: Text(
                    'Reps',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                const SizedBox(width: 28),
              ],
            ),
            const SizedBox(height: 6),
            for (final LoggedSet s in sets)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: <Widget>[
                    SizedBox(
                      width: 48,
                      child: Text(
                        '${s.setNumber}',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        exercise.isBodyweight && s.weightKg == 0
                            ? 'Bodyweight'
                            : UnitConverter.formatWeight(
                                s.weightKg,
                                unitSystem,
                              ),
                        style: theme.textTheme.bodyMedium,
                      ),
                    ),
                    SizedBox(
                      width: 64,
                      child: Text(
                        '${s.reps}',
                        style: theme.textTheme.bodyMedium,
                      ),
                    ),
                    Icon(
                      s.isCompleted
                          ? Icons.check_circle
                          : Icons.radio_button_unchecked,
                      size: 18,
                      color: s.isCompleted
                          ? colorScheme.primary
                          : colorScheme.outlineVariant,
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
