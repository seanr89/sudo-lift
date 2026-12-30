import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/database/app_database.dart';
import '../../core/database/daos/nutrition_dao.dart';
import '../../core/domain/models/nutrition_targets.dart';
import 'meal_entry_sheet.dart';
import 'nutrition_providers.dart';

/// Daily calorie & protein tracking screen with date switching, macro target
/// overview, 1-tap Quick Repeat chips, and swipe-to-delete meal log.
class NutritionScreen extends ConsumerWidget {
  const NutritionScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selectedDate = ref.watch(selectedDateProvider);
    final entriesAsync = ref.watch(nutritionEntriesProvider);
    final totalsAsync = ref.watch(nutritionDailyTotalsProvider);
    final targets = ref.watch(nutritionTargetsProvider);
    final quickRepeatAsync = ref.watch(quickRepeatEntriesProvider);

    final entries = entriesAsync.value ?? const <CalorieEntry>[];
    final totals = totalsAsync.value ?? DailyNutritionTotals.zero;
    final quickRepeatItems = quickRepeatAsync.value ?? const <QuickRepeatItem>[];

    final isInitialLoading = entriesAsync.isLoading && !entriesAsync.hasValue;
    final hasError = entriesAsync.hasError && !entriesAsync.hasValue;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Calories'),
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('nutrition_add_fab'),
        onPressed: () => showMealEntrySheet(context, initialDate: selectedDate),
        icon: const Icon(Icons.add),
        label: const Text('Log Meal'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: <Widget>[
          _DateHeader(selectedDate: selectedDate),
          const SizedBox(height: 12),
          _TargetsOverviewCard(
            totals: totals,
            targets: targets,
          ),
          if (quickRepeatItems.isNotEmpty) ...<Widget>[
            const SizedBox(height: 16),
            _QuickRepeatSection(
              items: quickRepeatItems,
              selectedDate: selectedDate,
            ),
          ],
          const SizedBox(height: 20),
          Row(
            children: <Widget>[
              Text(
                'Meals',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(width: 8),
              if (entries.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '${entries.length}',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (isInitialLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (hasError)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Text(
                  'Could not load meals: ${entriesAsync.error}',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Theme.of(context).colorScheme.error,
                      ),
                ),
              ),
            )
          else if (entries.isEmpty)
            _EmptyMealsCard(
              selectedDate: selectedDate,
              hasQuickRepeat: quickRepeatItems.isNotEmpty,
            )
          else
            for (int i = 0; i < entries.length; i++) ...<Widget>[
              _DismissibleMealTile(entry: entries[i]),
              if (i < entries.length - 1) const SizedBox(height: 8),
            ],
        ],
      ),
    );
  }
}

class _DateHeader extends ConsumerWidget {
  const _DateHeader({required this.selectedDate});

  final DateTime selectedDate;

  Future<void> _pickDate(BuildContext context, WidgetRef ref) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(now.year + 1, 12, 31),
    );
    if (picked != null) {
      ref.read(selectedDateProvider.notifier).setDate(picked);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final notifier = ref.read(selectedDateProvider.notifier);

    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
        child: Row(
          children: <Widget>[
            IconButton(
              key: const Key('nutrition_prev_day_button'),
              tooltip: 'Previous day',
              onPressed: notifier.previousDay,
              icon: const Icon(Icons.chevron_left),
            ),
            Expanded(
              child: InkWell(
                key: const Key('nutrition_date_picker_button'),
                borderRadius: BorderRadius.circular(12),
                onTap: () => _pickDate(context, ref),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 12,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      Icon(
                        Icons.calendar_today_outlined,
                        size: 16,
                        color: colors.primary,
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          _formatDisplayDate(selectedDate),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            IconButton(
              key: const Key('nutrition_next_day_button'),
              tooltip: 'Next day',
              onPressed: notifier.nextDay,
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
      ),
    );
  }
}

class _TargetsOverviewCard extends StatelessWidget {
  const _TargetsOverviewCard({
    required this.totals,
    required this.targets,
  });

  final DailyNutritionTotals totals;
  final NutritionTargets? targets;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final activeTargets = targets;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: activeTargets == null
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text('Daily Intake', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 12),
                  Text(
                    '${totals.calories} kcal · ${totals.proteinG}g protein',
                    style: theme.textTheme.titleLarge,
                  ),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  _ProgressMetricRow(
                    progressKey: const Key('nutrition_calories_progress'),
                    label: 'Calories',
                    valueText:
                        '${totals.calories} / ${activeTargets.targetCalories} kcal',
                    statusText: _calorieStatusText(
                      totals.calories,
                      activeTargets.targetCalories,
                    ),
                    progress: _safeRatio(
                      totals.calories,
                      activeTargets.targetCalories,
                    ),
                    color: totals.calories > activeTargets.targetCalories
                        ? colors.error
                        : colors.primary,
                    statusIsAlert:
                        totals.calories > activeTargets.targetCalories,
                  ),
                  const SizedBox(height: 16),
                  _ProgressMetricRow(
                    progressKey: const Key('nutrition_protein_progress'),
                    label: 'Protein',
                    valueText:
                        '${totals.proteinG} / ${activeTargets.proteinG} g',
                    statusText: _proteinStatusText(
                      totals.proteinG,
                      activeTargets.proteinG,
                    ),
                    progress: _safeRatio(
                      totals.proteinG,
                      activeTargets.proteinG,
                    ),
                    color: totals.proteinG >= activeTargets.proteinG
                        ? colors.primary
                        : colors.secondary,
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: <Widget>[
                      _TargetPill(label: 'Fat ${activeTargets.fatG}g'),
                      _TargetPill(label: 'Carbs ${activeTargets.carbsG}g'),
                    ],
                  ),
                ],
              ),
      ),
    );
  }

  static double _safeRatio(int value, int target) {
    if (target <= 0) return 0;
    return math.min(1.0, math.max(0.0, value / target));
  }

  static String _calorieStatusText(int logged, int target) {
    final diff = target - logged;
    if (diff >= 0) return '$diff kcal left';
    return '${-diff} kcal over';
  }

  static String _proteinStatusText(int logged, int target) {
    final diff = target - logged;
    if (diff <= 0) return 'Goal met';
    return '${diff}g left';
  }
}

class _ProgressMetricRow extends StatelessWidget {
  const _ProgressMetricRow({
    required this.progressKey,
    required this.label,
    required this.valueText,
    required this.statusText,
    required this.progress,
    required this.color,
    this.statusIsAlert = false,
  });

  final Key progressKey;
  final String label;
  final String valueText;
  final String statusText;
  final double progress;
  final Color color;
  final bool statusIsAlert;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Text(label, style: theme.textTheme.titleSmall),
            const Spacer(),
            Text(
              valueText,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        LinearProgressIndicator(
          key: progressKey,
          value: progress,
          minHeight: 10,
          color: color,
        ),
        const SizedBox(height: 4),
        Text(
          statusText,
          style: theme.textTheme.labelSmall?.copyWith(
            color: statusIsAlert ? colors.error : colors.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _TargetPill extends StatelessWidget {
  const _TargetPill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Text(
        label,
        style: theme.textTheme.labelMedium?.copyWith(
          color: colors.onSurfaceVariant,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _QuickRepeatSection extends ConsumerWidget {
  const _QuickRepeatSection({
    required this.items,
    required this.selectedDate,
  });

  final List<QuickRepeatItem> items;
  final DateTime selectedDate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Icon(Icons.history, size: 18, color: colors.onSurfaceVariant),
            const SizedBox(width: 6),
            Text('Quick Repeat', style: theme.textTheme.titleSmall),
          ],
        ),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: <Widget>[
              for (int i = 0; i < items.length; i++) ...<Widget>[
                ActionChip(
                  key: Key('quick_repeat_chip_$i'),
                  avatar: Icon(Icons.add, size: 16, color: colors.primary),
                  label: Text(
                    '${items[i].label} · ${items[i].calories} kcal · '
                    '${items[i].proteinG}g',
                  ),
                  onPressed: () async {
                    final item = items[i];
                    await ref
                        .read(nutritionActionsProvider)
                        .quickRepeatMeal(item, selectedDate);
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context)
                      ..hideCurrentSnackBar()
                      ..showSnackBar(
                        SnackBar(
                          content: Text(
                            'Added "${item.label}" (${item.calories} kcal)',
                          ),
                        ),
                      );
                  },
                ),
                if (i < items.length - 1) const SizedBox(width: 8),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _EmptyMealsCard extends StatelessWidget {
  const _EmptyMealsCard({
    required this.selectedDate,
    required this.hasQuickRepeat,
  });

  final DateTime selectedDate;
  final bool hasQuickRepeat;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
        child: Column(
          children: <Widget>[
            Icon(
              Icons.restaurant_outlined,
              size: 36,
              color: colors.onSurfaceVariant,
            ),
            const SizedBox(height: 12),
            Text(
              'No meals logged for ${_formatDisplayDate(selectedDate)}',
              style: theme.textTheme.titleSmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),
            Text(
              hasQuickRepeat
                  ? 'Tap + Log Meal or use a Quick Repeat chip above.'
                  : 'Tap + Log Meal to add your first entry.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _DismissibleMealTile extends ConsumerWidget {
  const _DismissibleMealTile({required this.entry});

  final CalorieEntry entry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final timeLabel = DateFormat('HH:mm').format(entry.createdAt);

    return Dismissible(
      key: ValueKey<int>(entry.id),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        decoration: BoxDecoration(
          color: colors.errorContainer,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Icon(
          Icons.delete_outline,
          color: colors.onErrorContainer,
        ),
      ),
      onDismissed: (_) {
        final actions = ref.read(nutritionActionsProvider);
        final messenger = ScaffoldMessenger.maybeOf(context);
        final deleted = entry;
        actions.deleteMeal(deleted.id);
        messenger
          ?..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text('Deleted "${deleted.label}"'),
              action: SnackBarAction(
                label: 'Undo',
                onPressed: () {
                  actions.restoreMeal(deleted);
                },
              ),
            ),
          );
      },
      child: Card(
        child: InkWell(
          onTap: () => showMealEntrySheet(context, existing: entry),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        entry.label,
                        style: theme.textTheme.titleSmall,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        timeLabel,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: <Widget>[
                    Text(
                      '${entry.calories} kcal',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${entry.proteinG}g protein',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

String _formatDisplayDate(DateTime date) {
  final normalized = normalizeLocalDate(date);
  final today = normalizeLocalDate(DateTime.now());
  final yesterday = DateTime(today.year, today.month, today.day - 1);
  final tomorrow = DateTime(today.year, today.month, today.day + 1);
  final shortDate = DateFormat('d MMM').format(normalized);

  if (normalized == today) return 'Today, $shortDate';
  if (normalized == yesterday) return 'Yesterday, $shortDate';
  if (normalized == tomorrow) return 'Tomorrow, $shortDate';
  if (normalized.year == today.year) {
    return DateFormat('EEE, d MMM').format(normalized);
  }
  return DateFormat('EEE, d MMM yyyy').format(normalized);
}
