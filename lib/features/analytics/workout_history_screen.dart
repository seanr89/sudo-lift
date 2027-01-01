import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/database/daos/workout_dao.dart';
import '../../core/domain/models/enums.dart';
import '../../core/domain/unit_converter.dart';
import '../../core/domain/workout_metrics.dart';
import '../../core/providers/core_providers.dart';
import '../../core/router/app_router.dart';
import 'analytics_providers.dart';
import 'widgets/weekly_volume_chart.dart';

/// Local-only History, PR Board, and Weekly Training Summary screen.
class WorkoutHistoryScreen extends ConsumerWidget {
  const WorkoutHistoryScreen({super.key, this.initialTabIndex = 0});

  final int initialTabIndex;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileAsync = ref.watch(activeProfileProvider);
    final unitSystem = profileAsync.value?.unitSystem ?? UnitSystem.metric;

    return DefaultTabController(
      length: 3,
      initialIndex: initialTabIndex.clamp(0, 2),
      child: Scaffold(
        appBar: AppBar(
          title: const Text('History & Analytics'),
          bottom: const TabBar(
            tabs: <Widget>[
              Tab(key: Key('analytics_tab_history'), text: 'History'),
              Tab(key: Key('analytics_tab_prs'), text: 'PR Board'),
              Tab(key: Key('analytics_tab_weekly'), text: 'Weekly'),
            ],
          ),
        ),
        body: TabBarView(
          children: <Widget>[
            _HistoryTab(unitSystem: unitSystem),
            _PrBoardTab(unitSystem: unitSystem),
            _WeeklyTab(unitSystem: unitSystem),
          ],
        ),
      ),
    );
  }
}

class _HistoryTab extends ConsumerWidget {
  const _HistoryTab({required this.unitSystem});

  final UnitSystem unitSystem;

  Future<void> _pickDateRange(
    BuildContext context,
    WidgetRef ref,
    WorkoutHistoryFilter filter,
  ) async {
    final now = DateTime.now();
    final initialRange = (filter.startDate != null && filter.endDate != null)
        ? DateTimeRange(start: filter.startDate!, end: filter.endDate!)
        : DateTimeRange(
            start: now.subtract(const Duration(days: 30)),
            end: now,
          );
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020, 1, 1),
      lastDate: DateTime(now.year + 1, 12, 31),
      initialDateRange: initialRange,
    );
    if (picked == null) return;
    await ref.read(workoutHistoryControllerProvider.notifier).setDateRange(
          startDate: picked.start,
          endDate: picked.end,
        );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(workoutHistoryControllerProvider);
    final controller = ref.read(workoutHistoryControllerProvider.notifier);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final dateFormat = DateFormat.yMMMd();
    final rangeFormat = DateFormat('MMM d');

    final filter = state.filter;
    final dateRangeLabel = (filter.startDate != null && filter.endDate != null)
        ? '${rangeFormat.format(filter.startDate!)} – '
            '${rangeFormat.format(filter.endDate!)}'
        : 'Date Range';

    return Column(
      children: <Widget>[
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Row(
            children: <Widget>[
              ChoiceChip(
                key: const Key('history_filter_env_all'),
                label: const Text('All'),
                selected: filter.environment == null,
                onSelected: (_) => controller.setEnvironment(null),
              ),
              const SizedBox(width: 8),
              ChoiceChip(
                key: const Key('history_filter_env_gym'),
                label: const Text('Gym'),
                selected: filter.environment == TrainingEnvironment.gym,
                onSelected: (_) => controller.setEnvironment(
                  filter.environment == TrainingEnvironment.gym
                      ? null
                      : TrainingEnvironment.gym,
                ),
              ),
              const SizedBox(width: 8),
              ChoiceChip(
                key: const Key('history_filter_env_home'),
                label: const Text('Home'),
                selected: filter.environment == TrainingEnvironment.home,
                onSelected: (_) => controller.setEnvironment(
                  filter.environment == TrainingEnvironment.home
                      ? null
                      : TrainingEnvironment.home,
                ),
              ),
              if (state.availableDayLabels.isNotEmpty) ...<Widget>[
                const SizedBox(width: 8),
                PopupMenuButton<String>(
                  key: const Key('history_filter_day_menu'),
                  tooltip: 'Filter by workout day',
                  onSelected: (String value) {
                    if (value == '__all__') {
                      controller.setDayLabel(null);
                    } else {
                      controller.setDayLabel(value);
                    }
                  },
                  itemBuilder: (BuildContext context) =>
                      <PopupMenuEntry<String>>[
                    const PopupMenuItem<String>(
                      value: '__all__',
                      child: Text('All Days'),
                    ),
                    const PopupMenuDivider(),
                    for (final label in state.availableDayLabels)
                      PopupMenuItem<String>(
                        value: label,
                        child: Text(label),
                      ),
                  ],
                  child: IgnorePointer(
                    child: FilterChip(
                      label: Text(filter.dayLabel ?? 'All Days'),
                      selected: filter.dayLabel != null,
                      avatar: const Icon(Icons.filter_list, size: 16),
                      onSelected: (_) {},
                    ),
                  ),
                ),
              ],
              const SizedBox(width: 8),
              ActionChip(
                key: const Key('history_filter_date_range'),
                avatar: const Icon(Icons.date_range, size: 16),
                label: Text(dateRangeLabel),
                onPressed: () => _pickDateRange(context, ref, filter),
              ),
              if (filter.hasActiveFilters) ...<Widget>[
                const SizedBox(width: 8),
                TextButton(
                  key: const Key('history_filter_clear'),
                  onPressed: controller.clearFilters,
                  child: const Text('Clear'),
                ),
              ],
            ],
          ),
        ),
        const Divider(),
        Expanded(
          child: _buildBody(
            context: context,
            state: state,
            controller: controller,
            dateFormat: dateFormat,
            theme: theme,
            colorScheme: colorScheme,
          ),
        ),
      ],
    );
  }

  Widget _buildBody({
    required BuildContext context,
    required WorkoutHistoryState state,
    required WorkoutHistoryController controller,
    required DateFormat dateFormat,
    required ThemeData theme,
    required ColorScheme colorScheme,
  }) {
    if (state.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (state.error != null && state.items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                'Could not load workout history: ${state.error}',
                textAlign: TextAlign.center,
                style: TextStyle(color: colorScheme.error),
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: controller.refresh,
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    if (state.items.isEmpty) {
      final filtered = state.filter.hasActiveFilters;
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                filtered ? Icons.filter_alt_off_outlined : Icons.history,
                size: 48,
                color: colorScheme.onSurfaceVariant,
              ),
              const SizedBox(height: 12),
              Text(
                filtered
                    ? 'No workouts match your filters.'
                    : 'No completed workouts yet.',
                style: theme.textTheme.titleMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 6),
              Text(
                filtered
                    ? 'Try widening your date range or clearing filters.'
                    : 'Complete a workout session to start building your '
                        'history and personal records.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
              if (filtered) ...<Widget>[
                const SizedBox(height: 16),
                OutlinedButton(
                  key: const Key('history_empty_clear_filters'),
                  onPressed: controller.clearFilters,
                  child: const Text('Clear Filters'),
                ),
              ],
            ],
          ),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      itemCount: state.items.length + 1,
      itemBuilder: (BuildContext context, int index) {
        if (index == state.items.length) {
          return Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Column(
              children: <Widget>[
                Text(
                  'Showing ${state.items.length} of ${state.totalCount}',
                  key: const Key('history_showing_count'),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                if (state.hasMore) ...<Widget>[
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      key: const Key('history_load_more_button'),
                      onPressed: state.isLoadingMore
                          ? null
                          : controller.loadMore,
                      icon: state.isLoadingMore
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.expand_more),
                      label: Text(
                        state.isLoadingMore ? 'Loading…' : 'Load More',
                      ),
                    ),
                  ),
                ],
              ],
            ),
          );
        }

        final summary = state.items[index];
        return Padding(
          padding: EdgeInsets.only(
            bottom: index < state.items.length - 1 ? 10 : 0,
          ),
          child: _HistorySessionCard(
            summary: summary,
            unitSystem: unitSystem,
            dateFormat: dateFormat,
            onTap: () => context.push(
              AppRoutes.sessionDetail(summary.session.id),
            ),
          ),
        );
      },
    );
  }
}

class _HistorySessionCard extends StatelessWidget {
  const _HistorySessionCard({
    required this.summary,
    required this.unitSystem,
    required this.dateFormat,
    required this.onTap,
  });

  final WorkoutSessionSummary summary;
  final UnitSystem unitSystem;
  final DateFormat dateFormat;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final session = summary.session;
    final date = session.completedAt ?? session.startedAt;

    return Card(
      key: Key('history_session_${session.id}'),
      child: InkWell(
        onTap: onTap,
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
                            session.dayLabel,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: colorScheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            session.environmentUsed.label,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${dateFormat.format(date)} · '
                      '${summary.completedSets} sets · '
                      '${UnitConverter.formatWeight(summary.totalVolumeKg, unitSystem)} vol',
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
    );
  }
}

class _PrBoardTab extends ConsumerWidget {
  const _PrBoardTab({required this.unitSystem});

  final UnitSystem unitSystem;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prBoardAsync = ref.watch(prBoardProvider);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final dateFormat = DateFormat.yMMMd();

    return prBoardAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (Object error, StackTrace _) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'Could not load personal records: $error',
            textAlign: TextAlign.center,
            style: TextStyle(color: colorScheme.error),
          ),
        ),
      ),
      data: (List<PrBoardEntry> entries) {
        if (entries.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(
                    Icons.emoji_events_outlined,
                    size: 48,
                    color: colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'No personal records yet.',
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Complete sets in a workout to populate your PR board.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          );
        }

        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          itemCount: entries.length,
          separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (BuildContext context, int index) {
            final entry = entries[index];
            final ex = entry.exercise;
            final metricsText = ex.isBodyweight
                ? (entry.maxWeightKg > 0
                    ? '${entry.maxReps} reps · Max '
                        '${UnitConverter.formatWeight(entry.maxWeightKg, unitSystem)}'
                    : '${entry.maxReps} reps max')
                : 'Max ${UnitConverter.formatWeight(entry.maxWeightKg, unitSystem)}'
                    ' · e1RM '
                    '${UnitConverter.formatWeight(entry.bestE1rmKg, unitSystem)}';

            return Card(
              key: Key('pr_board_item_${ex.id}'),
              child: InkWell(
                onTap: () => context.push(AppRoutes.exerciseProgress(ex.id)),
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
                                    ex.name,
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                if (entry.isRecentPr) ...<Widget>[
                                  const SizedBox(width: 8),
                                  Container(
                                    key: Key('pr_board_recent_${ex.id}'),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: colorScheme.tertiaryContainer,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      'Recent PR',
                                      style:
                                          theme.textTheme.labelSmall?.copyWith(
                                        color: colorScheme.onTertiaryContainer,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              metricsText,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: colorScheme.primary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${ex.primaryMuscle} · '
                              '${dateFormat.format(entry.achievedAt)}',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        Icons.show_chart,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

enum _WeeklyBreakdownMode { muscle, pattern }

class _WeeklyTab extends ConsumerStatefulWidget {
  const _WeeklyTab({required this.unitSystem});

  final UnitSystem unitSystem;

  @override
  ConsumerState<_WeeklyTab> createState() => _WeeklyTabState();
}

class _WeeklyTabState extends ConsumerState<_WeeklyTab> {
  _WeeklyBreakdownMode _mode = _WeeklyBreakdownMode.muscle;

  @override
  Widget build(BuildContext context) {
    final weeklyAsync = ref.watch(weeklyTrainingSummaryProvider);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final weekFormat = DateFormat('MMM d');

    return weeklyAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (Object error, StackTrace _) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'Could not load weekly summary: $error',
            textAlign: TextAlign.center,
            style: TextStyle(color: colorScheme.error),
          ),
        ),
      ),
      data: (WeeklyTrainingSummary summary) {
        final breakdown = _mode == _WeeklyBreakdownMode.muscle
            ? summary.setsByPrimaryMuscle
            : summary.setsByMovementPattern;
        final maxSets = breakdown.isEmpty
            ? 1
            : breakdown
                .map((WeeklySetCount e) => e.sets)
                .reduce((int a, int b) => a > b ? a : b);

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: <Widget>[
            Card(
              key: const Key('weekly_kpi_card'),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'This Week · from '
                      '${weekFormat.format(summary.currentWeekStart)}',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: colorScheme.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: _WeeklyStat(
                            label: 'Workouts',
                            value: '${summary.currentWeekWorkouts}',
                          ),
                        ),
                        Expanded(
                          child: _WeeklyStat(
                            label: 'Sets',
                            value: '${summary.currentWeekSets}',
                          ),
                        ),
                        Expanded(
                          child: _WeeklyStat(
                            label: 'Volume',
                            value: UnitConverter.formatWeight(
                              summary.currentWeekVolumeKg,
                              widget.unitSystem,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Card(
              key: const Key('weekly_breakdown_card'),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Weekly Sets Breakdown',
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<_WeeklyBreakdownMode>(
                        key: const Key('weekly_breakdown_segmented'),
                        segments: const <ButtonSegment<_WeeklyBreakdownMode>>[
                          ButtonSegment<_WeeklyBreakdownMode>(
                            value: _WeeklyBreakdownMode.muscle,
                            label: Text('Muscle'),
                          ),
                          ButtonSegment<_WeeklyBreakdownMode>(
                            value: _WeeklyBreakdownMode.pattern,
                            label: Text('Pattern'),
                          ),
                        ],
                        selected: <_WeeklyBreakdownMode>{_mode},
                        onSelectionChanged:
                            (Set<_WeeklyBreakdownMode> selection) {
                          if (selection.isEmpty) return;
                          setState(() => _mode = selection.first);
                        },
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (breakdown.isEmpty)
                      Text(
                        'No completed sets logged yet this week.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      )
                    else
                      for (var i = 0; i < breakdown.length; i++) ...<Widget>[
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: <Widget>[
                            Expanded(
                              child: Text(
                                breakdown[i].label,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                            Text(
                              '${breakdown[i].sets} '
                              '${breakdown[i].sets == 1 ? 'set' : 'sets'}',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        LinearProgressIndicator(
                          value: (breakdown[i].sets / maxSets).clamp(0.0, 1.0),
                        ),
                        if (i < breakdown.length - 1)
                          const SizedBox(height: 12),
                      ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Card(
              key: const Key('weekly_volume_card'),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Weekly Volume Trend',
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Last ${summary.weeklyVolumeTrend.length} weeks',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 12),
                    WeeklyVolumeChart(
                      weeks: summary.weeklyVolumeTrend,
                      unitSystem: widget.unitSystem,
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _WeeklyStat extends StatelessWidget {
  const _WeeklyStat({required this.label, required this.value});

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
