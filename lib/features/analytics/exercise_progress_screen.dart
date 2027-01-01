import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/domain/models/enums.dart';
import '../../core/domain/unit_converter.dart';
import '../../core/domain/workout_metrics.dart';
import '../../core/providers/core_providers.dart';
import '../../core/router/app_router.dart';
import 'analytics_providers.dart';
import 'widgets/trend_line_chart.dart';

/// Displays all-time PR stats, toggleable trend chart, and session-by-session
/// set log history for a single exercise.
class ExerciseProgressScreen extends ConsumerStatefulWidget {
  const ExerciseProgressScreen({super.key, required this.exerciseId});

  final String exerciseId;

  @override
  ConsumerState<ExerciseProgressScreen> createState() =>
      _ExerciseProgressScreenState();
}

class _ExerciseProgressScreenState
    extends ConsumerState<ExerciseProgressScreen> {
  ExerciseMetricType _selectedMetric = ExerciseMetricType.weight;

  double _valueForPoint(ExerciseSessionPoint point) {
    return switch (_selectedMetric) {
      ExerciseMetricType.weight => point.bestWeightKg,
      ExerciseMetricType.e1rm => point.bestE1rmKg,
      ExerciseMetricType.volume => point.totalVolumeKg,
    };
  }

  @override
  Widget build(BuildContext context) {
    final progressAsync = ref.watch(
      exerciseProgressProvider(widget.exerciseId),
    );
    final profileAsync = ref.watch(activeProfileProvider);
    final unitSystem = profileAsync.value?.unitSystem ?? UnitSystem.metric;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final dateFormat = DateFormat.yMMMd();

    return Scaffold(
      appBar: AppBar(
        title: Text(
          progressAsync.value?.exercise.name ?? 'Exercise Progress',
        ),
      ),
      body: progressAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (Object error, StackTrace _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'Failed to load exercise progress: $error',
              textAlign: TextAlign.center,
              style: TextStyle(color: colorScheme.error),
            ),
          ),
        ),
        data: (ExerciseProgressSummary? summary) {
          if (summary == null) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('Exercise not found.'),
              ),
            );
          }

          final exercise = summary.exercise;
          final chartPoints = summary.points
              .map(
                (ExerciseSessionPoint p) => (
                  date: p.date,
                  value: _valueForPoint(p),
                ),
              )
              .toList(growable: false);
          final newestFirst = summary.points.reversed.toList(growable: false);

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: <Widget>[
              Text(
                '${exercise.movementPattern.label} · '
                '${exercise.primaryMuscle}',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              _PrSummaryCard(summary: summary, unitSystem: unitSystem),
              const SizedBox(height: 16),
              Card(
                key: const Key('exercise_progress_chart_card'),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        'Progress Trend',
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: SegmentedButton<ExerciseMetricType>(
                          key: const Key('exercise_metric_segmented'),
                          segments: const <ButtonSegment<ExerciseMetricType>>[
                            ButtonSegment<ExerciseMetricType>(
                              value: ExerciseMetricType.weight,
                              label: Text('Weight'),
                            ),
                            ButtonSegment<ExerciseMetricType>(
                              value: ExerciseMetricType.e1rm,
                              label: Text('e1RM'),
                            ),
                            ButtonSegment<ExerciseMetricType>(
                              value: ExerciseMetricType.volume,
                              label: Text('Volume'),
                            ),
                          ],
                          selected: <ExerciseMetricType>{_selectedMetric},
                          onSelectionChanged:
                              (Set<ExerciseMetricType> selection) {
                            if (selection.isEmpty) return;
                            setState(() => _selectedMetric = selection.first);
                          },
                        ),
                      ),
                      const SizedBox(height: 14),
                      TrendLineChart(
                        points: chartPoints,
                        valueFormatter: (double kg) =>
                            UnitConverter.formatWeight(kg, unitSystem),
                        lineColor: switch (_selectedMetric) {
                          ExerciseMetricType.weight => colorScheme.primary,
                          ExerciseMetricType.e1rm => colorScheme.tertiary,
                          ExerciseMetricType.volume => colorScheme.secondary,
                        },
                        emptyMessage: summary.points.isEmpty
                            ? 'Complete a workout with this exercise to begin '
                                'tracking progress.'
                            : 'Log at least 2 sessions to view a '
                                '${_selectedMetric.label} trend chart.',
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'Session History',
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 10),
              if (newestFirst.isEmpty)
                Card(
                  key: const Key('exercise_progress_empty_sessions'),
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text(
                      'No completed sessions recorded for ${exercise.name} yet.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                )
              else
                for (var i = 0; i < newestFirst.length; i++) ...<Widget>[
                  _ExerciseSessionHistoryCard(
                    point: newestFirst[i],
                    exerciseIsBodyweight: exercise.isBodyweight,
                    unitSystem: unitSystem,
                    dateFormat: dateFormat,
                    onTap: () => context.push(
                      AppRoutes.sessionDetail(newestFirst[i].sessionId),
                    ),
                  ),
                  if (i < newestFirst.length - 1) const SizedBox(height: 10),
                ],
            ],
          );
        },
      ),
    );
  }
}

class _PrSummaryCard extends StatelessWidget {
  const _PrSummaryCard({
    required this.summary,
    required this.unitSystem,
  });

  final ExerciseProgressSummary summary;
  final UnitSystem unitSystem;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isBodyweight = summary.exercise.isBodyweight;

    return Card(
      key: const Key('exercise_progress_pr_card'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(Icons.emoji_events_outlined, color: colorScheme.primary),
                const SizedBox(width: 8),
                Text(
                  'All-Time PRs',
                  style: theme.textTheme.titleMedium,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: isBodyweight
                  ? <Widget>[
                      Expanded(
                        child: _PrStat(
                          label: 'Max Reps',
                          value: summary.maxReps > 0
                              ? '${summary.maxReps}'
                              : '—',
                        ),
                      ),
                      Expanded(
                        child: _PrStat(
                          label: 'Sessions',
                          value: '${summary.totalSessions}',
                        ),
                      ),
                      if (summary.maxWeightKg > 0)
                        Expanded(
                          child: _PrStat(
                            label: 'Max Load',
                            value: UnitConverter.formatWeight(
                              summary.maxWeightKg,
                              unitSystem,
                            ),
                          ),
                        ),
                    ]
                  : <Widget>[
                      Expanded(
                        child: _PrStat(
                          label: 'Max Weight',
                          value: summary.maxWeightKg > 0
                              ? UnitConverter.formatWeight(
                                  summary.maxWeightKg,
                                  unitSystem,
                                )
                              : '—',
                        ),
                      ),
                      Expanded(
                        child: _PrStat(
                          label: 'Best e1RM',
                          value: summary.bestE1rmKg > 0
                              ? UnitConverter.formatWeight(
                                  summary.bestE1rmKg,
                                  unitSystem,
                                )
                              : '—',
                        ),
                      ),
                      Expanded(
                        child: _PrStat(
                          label: 'Max Reps',
                          value: summary.maxReps > 0
                              ? '${summary.maxReps}'
                              : '—',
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

class _PrStat extends StatelessWidget {
  const _PrStat({required this.label, required this.value});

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
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

class _ExerciseSessionHistoryCard extends StatelessWidget {
  const _ExerciseSessionHistoryCard({
    required this.point,
    required this.exerciseIsBodyweight,
    required this.unitSystem,
    required this.dateFormat,
    required this.onTap,
  });

  final ExerciseSessionPoint point;
  final bool exerciseIsBodyweight;
  final UnitSystem unitSystem;
  final DateFormat dateFormat;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Card(
      key: Key('exercise_history_session_${point.sessionId}'),
      child: Column(
        children: <Widget>[
          InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 12, 10),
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
                                '${dateFormat.format(point.date)} · '
                                '${point.dayLabel}',
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: colorScheme.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                point.environment.label,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: colorScheme.onSurfaceVariant,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${point.completedSetsCount} sets · '
                          '${UnitConverter.formatWeight(point.totalVolumeKg, unitSystem)} vol',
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
          const Divider(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Column(
              children: <Widget>[
                for (final s in point.sets)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(
                      children: <Widget>[
                        SizedBox(
                          width: 48,
                          child: Text(
                            'Set ${s.setNumber}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            exerciseIsBodyweight && s.weightKg == 0
                                ? 'Bodyweight × ${s.reps}'
                                : '${UnitConverter.formatWeight(s.weightKg, unitSystem)}'
                                    ' × ${s.reps}',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        if (s.e1rmKg > 0)
                          Text(
                            'e1RM ${UnitConverter.formatWeight(s.e1rmKg, unitSystem)}',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
