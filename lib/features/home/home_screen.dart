import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/database/app_database.dart';
import '../../core/database/daos/plan_dao.dart';
import '../../core/database/tables.dart';
import '../../core/domain/models/enums.dart';
import '../../core/domain/unit_converter.dart';
import '../../core/providers/core_providers.dart';
import '../../core/router/app_router.dart';
import '../nutrition/nutrition_providers.dart';
import '../plan/plan_providers.dart';
import '../profile/equipment_editor_sheet.dart';
import '../profile/profile_providers.dart';
import 'home_providers.dart';

/// Base homepage providing a unified view of all previous activities,
/// historical setup runs, release-safe clear/re-setup controls, and quick user
/// settings tweaks.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  static const int _pageSize = 20;

  final TextEditingController _searchController = TextEditingController();
  int _visibleCount = _pageSize;
  bool _isSwitchingEnv = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _switchEnvironment(
    TrainingEnvironment current,
    TrainingEnvironment target,
  ) async {
    if (_isSwitchingEnv || current == target) return;
    setState(() => _isSwitchingEnv = true);
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      await ref.read(planActionsProvider).switchEnvironment(target);
      messenger?.showSnackBar(
        SnackBar(content: Text('Switched active setup to ${target.label}.')),
      );
    } catch (error) {
      messenger?.showSnackBar(
        SnackBar(content: Text('Could not switch environment: $error')),
      );
    } finally {
      if (mounted) setState(() => _isSwitchingEnv = false);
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
      SnackBar(content: Text('${environment.label} equipment updated.')),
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

  Future<void> _openClearDataDialog() async {
    final result = await showDialog<_ClearSelection>(
      context: context,
      builder: (BuildContext dialogContext) => _ClearDataDialog(
        onExportFirst: _exportBackup,
      ),
    );
    if (result == null || !result.hasAnySelection || !mounted) return;

    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      await ref.read(profileControllerProvider.notifier).clearSelectedData(
            workouts: result.workouts,
            nutrition: result.nutrition,
            weights: result.weights,
            setupHistory: result.setupHistory,
          );
      messenger?.showSnackBar(
        const SnackBar(content: Text('Selected data cleared.')),
      );
    } catch (error) {
      messenger?.showSnackBar(
        SnackBar(content: Text('Could not clear data: $error')),
      );
    }
  }

  Future<void> _confirmFullReset() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        final colorScheme = Theme.of(dialogContext).colorScheme;
        return AlertDialog(
          key: const Key('home_full_reset_dialog'),
          title: const Text('Reset All Data?'),
          content: const Text(
            'This will permanently clear your profile, all workout sessions, '
            'nutrition logs, weight history, workout plans, and setup runs, '
            'then return you to the setup wizard.',
          ),
          actions: <Widget>[
            TextButton(
              onPressed: _exportBackup,
              child: const Text('Export Backup First'),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              key: const Key('home_full_reset_confirm_button'),
              style: FilledButton.styleFrom(
                backgroundColor: colorScheme.error,
                foregroundColor: colorScheme.onError,
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Reset All'),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !mounted) return;

    try {
      await ref.read(profileControllerProvider.notifier).resetDatabase();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(content: Text('Reset failed: $error')),
      );
    }
  }

  Future<bool> _confirmDelete({
    required String title,
    required String message,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        final colorScheme = Theme.of(dialogContext).colorScheme;
        return AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              key: const Key('home_confirm_delete_button'),
              style: FilledButton.styleFrom(
                backgroundColor: colorScheme.error,
                foregroundColor: colorScheme.onError,
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );
    return confirmed == true;
  }

  @override
  Widget build(BuildContext context) {
    final profileAsync = ref.watch(activeProfileProvider);
    final setupRunsAsync = ref.watch(setupRunsStreamProvider);
    final feedAsync = ref.watch(unifiedActivityFeedProvider);
    final filter = ref.watch(activityFilterProvider);
    final unitSystem = profileAsync.value?.unitSystem ?? UnitSystem.metric;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Home'),
        actions: <Widget>[
          IconButton(
            key: const Key('home_open_analytics_button'),
            tooltip: 'History & Analytics',
            onPressed: () => context.push(AppRoutes.history),
            icon: const Icon(Icons.insights_outlined),
          ),
          IconButton(
            key: const Key('home_open_profile_button'),
            tooltip: 'Profile & Settings',
            onPressed: () => context.go(AppRoutes.profile),
            icon: const Icon(Icons.settings_outlined),
          ),
        ],
      ),
      body: profileAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (Object error, StackTrace _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text('Could not load home data: $error'),
          ),
        ),
        data: (UserProfile? profile) {
          if (profile == null) {
            return const Center(
              child: Text('No active profile. Complete setup to get started.'),
            );
          }

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
            children: <Widget>[
              _QuickSettingsCard(
                profile: profile,
                isSwitchingEnv: _isSwitchingEnv,
                onSwitchEnvironment: (TrainingEnvironment next) =>
                    _switchEnvironment(profile.activeEnvironment, next),
                onUnitChanged: (UnitSystem next) => ref
                    .read(profileControllerProvider.notifier)
                    .updateUnitSystem(next),
                onThemeChanged: (AppThemeMode next) => ref
                    .read(profileControllerProvider.notifier)
                    .updateThemeMode(next),
                onWakelockChanged: (bool enabled) => ref
                    .read(profileControllerProvider.notifier)
                    .updateWakelockEnabled(enabled),
                onEditGymEquipment: () =>
                    _editEquipment(profile, TrainingEnvironment.gym),
                onEditHomeEquipment: () =>
                    _editEquipment(profile, TrainingEnvironment.home),
                onOpenProfile: () => context.go(AppRoutes.profile),
                onRerunSetup: () => context.push(AppRoutes.setupRerun),
              ),
              const SizedBox(height: 16),
              _SetupRunsCard(
                setupRunsAsync: setupRunsAsync,
                unitSystem: unitSystem,
                onNewSetup: () => context.push(AppRoutes.setupRerun),
                onViewPlan: () => context.go(AppRoutes.plan),
                onActivateRun: (SetupRunWithStatus item) async {
                  final planId = item.setupRun.planId;
                  if (planId == null) return;
                  await ref
                      .read(homeActionsProvider)
                      .activateSetupRunPlan(planId);
                  if (!context.mounted) return;
                  ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                    SnackBar(
                      content: Text(
                        'Reactivated "${item.setupRun.planName}".',
                      ),
                    ),
                  );
                },
                onDeleteRun: (SetupRunWithStatus item) async {
                  final ok = await _confirmDelete(
                    title: 'Delete Setup Run?',
                    message:
                        'Remove "${item.setupRun.planName}" from your setup '
                        'history? Past workout logs are preserved.',
                  );
                  if (!ok) return;
                  await ref
                      .read(homeActionsProvider)
                      .deleteSetupRun(item.setupRun.id);
                },
                onClearArchived: () async {
                  final ok = await _confirmDelete(
                    title: 'Clear Archived Setup Runs?',
                    message:
                        'Delete all inactive setup runs and archived plans? '
                        'Your active plan and workout logs are preserved.',
                  );
                  if (!ok) return;
                  await ref
                      .read(homeActionsProvider)
                      .clearArchivedSetupRuns();
                  if (!context.mounted) return;
                  ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                    const SnackBar(
                      content: Text('Cleared archived setup runs.'),
                    ),
                  );
                },
              ),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  Text(
                    'All Previous Activities',
                    style: theme.textTheme.titleMedium,
                  ),
                  TextButton(
                    key: const Key('home_view_analytics_link'),
                    onPressed: () => context.push(AppRoutes.history),
                    child: const Text('Analytics'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                key: const Key('home_activity_search_field'),
                controller: _searchController,
                decoration: InputDecoration(
                  hintText: 'Search workouts, meals, or weigh-ins…',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _searchController.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear search',
                          icon: const Icon(Icons.close),
                          onPressed: () {
                            _searchController.clear();
                            ref.read(activitySearchProvider.notifier).clear();
                            setState(() => _visibleCount = _pageSize);
                          },
                        ),
                ),
                onChanged: (String value) {
                  ref.read(activitySearchProvider.notifier).setQuery(value);
                  setState(() => _visibleCount = _pageSize);
                },
              ),
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: <Widget>[
                    for (final f in ActivityFilter.values) ...<Widget>[
                      ChoiceChip(
                        key: Key('home_filter_${f.name}'),
                        label: Text(f.label),
                        selected: filter == f,
                        onSelected: (_) {
                          ref.read(activityFilterProvider.notifier).setFilter(f);
                          setState(() => _visibleCount = _pageSize);
                        },
                      ),
                      const SizedBox(width: 8),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 10),
              _ActivitiesSection(
                feedAsync: feedAsync,
                unitSystem: unitSystem,
                visibleCount: _visibleCount,
                onLoadMore: () => setState(() => _visibleCount += _pageSize),
                onOpenWorkout: (WorkoutActivityItem item) {
                  final session = item.summary.session;
                  if (session.status == SessionStatus.inProgress) {
                    context.push(AppRoutes.workout(session.id));
                  } else {
                    context.push(AppRoutes.sessionDetail(session.id));
                  }
                },
                onDeleteWorkout: (WorkoutActivityItem item) async {
                  final ok = await _confirmDelete(
                    title: 'Delete Workout?',
                    message:
                        'Permanently delete "${item.summary.session.dayLabel}" '
                        'and its logged sets?',
                  );
                  if (!ok) return;
                  await ref
                      .read(homeActionsProvider)
                      .deleteWorkoutSession(item.summary.session.id);
                },
                onDeleteWeight: (WeightActivityItem item) async {
                  final ok = await _confirmDelete(
                    title: 'Delete Weight Log?',
                    message: 'Remove this weigh-in entry from your history?',
                  );
                  if (!ok) return;
                  await ref
                      .read(homeActionsProvider)
                      .deleteWeightLog(item.weightLog.id);
                },
                onOpenNutritionDay: (NutritionDayActivityItem item) {
                  ref
                      .read(selectedDateProvider.notifier)
                      .setDate(item.date);
                  context.go(AppRoutes.calories);
                },
                onDeleteNutritionDay: (NutritionDayActivityItem item) async {
                  final ok = await _confirmDelete(
                    title: 'Delete Day Meals?',
                    message:
                        'Remove all ${item.entryCount} logged meals for '
                        '${item.dateIso}?',
                  );
                  if (!ok) return;
                  await ref
                      .read(homeActionsProvider)
                      .deleteNutritionDay(item.dateIso);
                },
              ),
              const SizedBox(height: 20),
              _DataManagementCard(
                onClearSelected: _openClearDataDialog,
                onRerunSetup: () => context.push(AppRoutes.setupRerun),
                onExportBackup: _exportBackup,
                onFullReset: _confirmFullReset,
              ),
            ],
          );
        },
      ),
    );
  }
}

class _QuickSettingsCard extends StatelessWidget {
  const _QuickSettingsCard({
    required this.profile,
    required this.isSwitchingEnv,
    required this.onSwitchEnvironment,
    required this.onUnitChanged,
    required this.onThemeChanged,
    required this.onWakelockChanged,
    required this.onEditGymEquipment,
    required this.onEditHomeEquipment,
    required this.onOpenProfile,
    required this.onRerunSetup,
  });

  final UserProfile profile;
  final bool isSwitchingEnv;
  final ValueChanged<TrainingEnvironment> onSwitchEnvironment;
  final ValueChanged<UnitSystem> onUnitChanged;
  final ValueChanged<AppThemeMode> onThemeChanged;
  final ValueChanged<bool> onWakelockChanged;
  final VoidCallback onEditGymEquipment;
  final VoidCallback onEditHomeEquipment;
  final VoidCallback onOpenProfile;
  final VoidCallback onRerunSetup;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final gymCount = decodeEquipmentTags(profile.gymEquipmentJson).length;
    final homeCount = decodeEquipmentTags(profile.homeEquipmentJson).length;

    return Card(
      key: const Key('home_quick_settings_card'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(Icons.tune, color: colors.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Your Settings',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                TextButton(
                  key: const Key('home_edit_profile_button'),
                  onPressed: onOpenProfile,
                  child: const Text('Edit Profile'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                _InfoBadge(label: profile.goal.label),
                _InfoBadge(label: profile.activityLevel.label),
                _InfoBadge(label: '${profile.daysPerWeek} days/wk'),
                _InfoBadge(
                  label: UnitConverter.formatWeight(
                    profile.weightKg,
                    profile.unitSystem,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              'Active Environment',
              style: theme.textTheme.labelMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 6),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<TrainingEnvironment>(
                key: const Key('home_env_segmented'),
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
                selected: <TrainingEnvironment>{profile.activeEnvironment},
                onSelectionChanged: isSwitchingEnv
                    ? null
                    : (Set<TrainingEnvironment> selection) {
                        if (selection.isEmpty) return;
                        onSwitchEnvironment(selection.first);
                      },
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: <Widget>[
                Expanded(
                  child: OutlinedButton.icon(
                    key: const Key('home_gym_equipment_button'),
                    onPressed: onEditGymEquipment,
                    icon: const Icon(Icons.fitness_center, size: 18),
                    label: Text('Gym ($gymCount)'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    key: const Key('home_home_equipment_button'),
                    onPressed: onEditHomeEquipment,
                    icon: const Icon(Icons.home_outlined, size: 18),
                    label: Text('Home ($homeCount)'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'Units',
              style: theme.textTheme.labelMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 6),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<UnitSystem>(
                key: const Key('home_unit_segmented'),
                segments: UnitSystem.values
                    .map(
                      (UnitSystem u) => ButtonSegment<UnitSystem>(
                        value: u,
                        label: Text(u.label),
                      ),
                    )
                    .toList(growable: false),
                selected: <UnitSystem>{profile.unitSystem},
                onSelectionChanged: (Set<UnitSystem> s) =>
                    onUnitChanged(s.first),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Theme',
              style: theme.textTheme.labelMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 6),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<AppThemeMode>(
                key: const Key('home_theme_segmented'),
                segments: AppThemeMode.values
                    .map(
                      (AppThemeMode m) => ButtonSegment<AppThemeMode>(
                        value: m,
                        label: Text(m.label),
                      ),
                    )
                    .toList(growable: false),
                selected: <AppThemeMode>{profile.themeMode},
                onSelectionChanged: (Set<AppThemeMode> s) =>
                    onThemeChanged(s.first),
              ),
            ),
            const SizedBox(height: 4),
            SwitchListTile(
              key: const Key('home_wakelock_switch'),
              contentPadding: EdgeInsets.zero,
              title: const Text('Keep screen on during workouts'),
              value: profile.wakelockEnabled,
              onChanged: onWakelockChanged,
            ),
            const Divider(),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: FilledButton.tonalIcon(
                key: const Key('home_rerun_setup_top_button'),
                onPressed: onRerunSetup,
                icon: const Icon(Icons.auto_fix_high_outlined),
                label: const Text('Re-run Setup Wizard'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SetupRunsCard extends StatelessWidget {
  const _SetupRunsCard({
    required this.setupRunsAsync,
    required this.unitSystem,
    required this.onNewSetup,
    required this.onViewPlan,
    required this.onActivateRun,
    required this.onDeleteRun,
    required this.onClearArchived,
  });

  final AsyncValue<List<SetupRunWithStatus>> setupRunsAsync;
  final UnitSystem unitSystem;
  final VoidCallback onNewSetup;
  final VoidCallback onViewPlan;
  final ValueChanged<SetupRunWithStatus> onActivateRun;
  final ValueChanged<SetupRunWithStatus> onDeleteRun;
  final VoidCallback onClearArchived;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dateFmt = DateFormat('MMM d, yyyy · HH:mm');

    return Card(
      key: const Key('home_setup_runs_card'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(Icons.history_edu_outlined, color: colors.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Previous Setup Runs',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                TextButton(
                  key: const Key('home_new_setup_button'),
                  onPressed: onNewSetup,
                  child: const Text('+ New'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            setupRunsAsync.when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (Object error, StackTrace _) => Text(
                'Could not load setup runs: $error',
                style: TextStyle(color: colors.error),
              ),
              data: (List<SetupRunWithStatus> runs) {
                if (runs.isEmpty) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        'No setup runs recorded yet. Run the setup wizard to '
                        'capture a snapshot of your plan and nutrition targets.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: onNewSetup,
                        icon: const Icon(Icons.play_arrow_outlined),
                        label: const Text('Start Setup Run'),
                      ),
                    ],
                  );
                }

                final hasArchived =
                    runs.any((SetupRunWithStatus r) => !r.isPlanActive);

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    for (var i = 0; i < runs.length; i++) ...<Widget>[
                      if (i > 0) const Divider(),
                      _SetupRunRow(
                        item: runs[i],
                        unitSystem: unitSystem,
                        dateFmt: dateFmt,
                        onViewPlan: onViewPlan,
                        onActivate: () => onActivateRun(runs[i]),
                        onDelete: () => onDeleteRun(runs[i]),
                      ),
                    ],
                    if (hasArchived) ...<Widget>[
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton.icon(
                          key: const Key('home_clear_archived_runs_button'),
                          onPressed: onClearArchived,
                          style: TextButton.styleFrom(
                            foregroundColor: colors.error,
                          ),
                          icon: const Icon(Icons.delete_sweep_outlined),
                          label: const Text('Clear Archived'),
                        ),
                      ),
                    ],
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _SetupRunRow extends StatelessWidget {
  const _SetupRunRow({
    required this.item,
    required this.unitSystem,
    required this.dateFmt,
    required this.onViewPlan,
    required this.onActivate,
    required this.onDelete,
  });

  final SetupRunWithStatus item;
  final UnitSystem unitSystem;
  final DateFormat dateFmt;
  final VoidCallback onViewPlan;
  final VoidCallback onActivate;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final run = item.setupRun;
    final equipCount = decodeEquipmentTags(run.equipmentJson).length;

    return Padding(
      key: Key('setup_run_row_${run.id}'),
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  run.planName,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: item.isPlanActive
                      ? colors.primaryContainer
                      : colors.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  item.isPlanActive
                      ? 'Active'
                      : (item.hasLinkedPlan ? 'Archived' : 'Snapshot'),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: item.isPlanActive
                        ? colors.onPrimaryContainer
                        : colors.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            '${run.source.label} · ${dateFmt.format(run.createdAt)}',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${run.daysPerWeek}d/wk · ${run.goal.label} · '
            '${run.targetCalories} kcal / ${run.proteinG}g P · '
            '${UnitConverter.formatWeight(run.weightKg, unitSystem)} · '
            '$equipCount items',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 6),
          Row(
            children: <Widget>[
              if (item.isPlanActive)
                TextButton(
                  onPressed: onViewPlan,
                  child: const Text('View Plan'),
                )
              else if (item.hasLinkedPlan)
                TextButton.icon(
                  key: Key('setup_run_activate_${run.id}'),
                  onPressed: onActivate,
                  icon: const Icon(Icons.restore, size: 18),
                  label: const Text('Reactivate'),
                ),
              const Spacer(),
              IconButton(
                key: Key('setup_run_delete_${run.id}'),
                tooltip: 'Delete setup run',
                onPressed: onDelete,
                icon: Icon(
                  Icons.delete_outline,
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ActivitiesSection extends StatelessWidget {
  const _ActivitiesSection({
    required this.feedAsync,
    required this.unitSystem,
    required this.visibleCount,
    required this.onLoadMore,
    required this.onOpenWorkout,
    required this.onDeleteWorkout,
    required this.onDeleteWeight,
    required this.onOpenNutritionDay,
    required this.onDeleteNutritionDay,
  });

  final AsyncValue<List<ActivityFeedItem>> feedAsync;
  final UnitSystem unitSystem;
  final int visibleCount;
  final VoidCallback onLoadMore;
  final ValueChanged<WorkoutActivityItem> onOpenWorkout;
  final ValueChanged<WorkoutActivityItem> onDeleteWorkout;
  final ValueChanged<WeightActivityItem> onDeleteWeight;
  final ValueChanged<NutritionDayActivityItem> onOpenNutritionDay;
  final ValueChanged<NutritionDayActivityItem> onDeleteNutritionDay;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dateFmt = DateFormat.yMMMd();

    return feedAsync.when(
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (Object error, StackTrace _) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            'Could not load activities: $error',
            style: TextStyle(color: colors.error),
          ),
        ),
      ),
      data: (List<ActivityFeedItem> items) {
        if (items.isEmpty) {
          return Card(
            key: const Key('home_activities_empty'),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Text(
                'No matching activities yet. Workouts, weigh-ins, and logged '
                'meals will appear here chronologically.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ),
          );
        }

        final shown = items.take(visibleCount).toList(growable: false);
        final hasMore = items.length > shown.length;

        return Column(
          children: <Widget>[
            for (var i = 0; i < shown.length; i++) ...<Widget>[
              _ActivityTile(
                item: shown[i],
                unitSystem: unitSystem,
                dateFmt: dateFmt,
                onOpenWorkout: onOpenWorkout,
                onDeleteWorkout: onDeleteWorkout,
                onDeleteWeight: onDeleteWeight,
                onOpenNutritionDay: onOpenNutritionDay,
                onDeleteNutritionDay: onDeleteNutritionDay,
              ),
              if (i < shown.length - 1) const SizedBox(height: 8),
            ],
            if (hasMore) ...<Widget>[
              const SizedBox(height: 12),
              OutlinedButton(
                key: const Key('home_load_more_activities_button'),
                onPressed: onLoadMore,
                child: Text(
                  'Load More (${items.length - shown.length} remaining)',
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _ActivityTile extends StatelessWidget {
  const _ActivityTile({
    required this.item,
    required this.unitSystem,
    required this.dateFmt,
    required this.onOpenWorkout,
    required this.onDeleteWorkout,
    required this.onDeleteWeight,
    required this.onOpenNutritionDay,
    required this.onDeleteNutritionDay,
  });

  final ActivityFeedItem item;
  final UnitSystem unitSystem;
  final DateFormat dateFmt;
  final ValueChanged<WorkoutActivityItem> onOpenWorkout;
  final ValueChanged<WorkoutActivityItem> onDeleteWorkout;
  final ValueChanged<WeightActivityItem> onDeleteWeight;
  final ValueChanged<NutritionDayActivityItem> onOpenNutritionDay;
  final ValueChanged<NutritionDayActivityItem> onDeleteNutritionDay;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return switch (item) {
      final WorkoutActivityItem w => Card(
          key: Key('home_activity_workout_${w.summary.session.id}'),
          child: InkWell(
            onTap: () => onOpenWorkout(w),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
              child: Row(
                children: <Widget>[
                  Icon(Icons.fitness_center, color: colors.primary),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            Flexible(
                              child: Text(
                                w.summary.session.dayLabel,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            _InfoBadge(label: w.summary.session.status.label),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${dateFmt.format(w.timestamp)} · '
                          '${w.summary.session.environmentUsed.label} · '
                          '${w.summary.completedSets}/${w.summary.totalSets} sets · '
                          '${UnitConverter.formatWeight(w.summary.totalVolumeKg, unitSystem)}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Delete workout',
                    icon: Icon(
                      Icons.delete_outline,
                      color: colors.onSurfaceVariant,
                    ),
                    onPressed: () => onDeleteWorkout(w),
                  ),
                ],
              ),
            ),
          ),
        ),
      final WeightActivityItem wt => Card(
          key: Key('home_activity_weight_${wt.weightLog.id}'),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
            child: Row(
              children: <Widget>[
                Icon(Icons.monitor_weight_outlined, color: colors.secondary),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        'Weight · ${UnitConverter.formatWeight(wt.weightLog.weightKg, unitSystem)}',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        [
                          dateFmt.format(wt.timestamp),
                          if (wt.weightLog.note != null &&
                              wt.weightLog.note!.trim().isNotEmpty)
                            wt.weightLog.note!.trim(),
                        ].join(' · '),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Delete weight log',
                  icon: Icon(
                    Icons.delete_outline,
                    color: colors.onSurfaceVariant,
                  ),
                  onPressed: () => onDeleteWeight(wt),
                ),
              ],
            ),
          ),
        ),
      final NutritionDayActivityItem n => Card(
          key: Key('home_activity_nutrition_${n.dateIso}'),
          child: InkWell(
            onTap: () => onOpenNutritionDay(n),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
              child: Row(
                children: <Widget>[
                  Icon(
                    Icons.local_fire_department_outlined,
                    color: colors.tertiary,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          'Nutrition · ${n.totalCalories} kcal · '
                          '${n.totalProteinG}g P',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${dateFmt.format(n.date)} · ${n.entryCount} meals'
                          '${n.sampleLabels.isEmpty ? '' : ' · ${n.sampleLabels.join(', ')}'}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Delete day meals',
                    icon: Icon(
                      Icons.delete_outline,
                      color: colors.onSurfaceVariant,
                    ),
                    onPressed: () => onDeleteNutritionDay(n),
                  ),
                ],
              ),
            ),
          ),
        ),
    };
  }
}

class _DataManagementCard extends StatelessWidget {
  const _DataManagementCard({
    required this.onClearSelected,
    required this.onRerunSetup,
    required this.onExportBackup,
    required this.onFullReset,
  });

  final VoidCallback onClearSelected;
  final VoidCallback onRerunSetup;
  final VoidCallback onExportBackup;
  final VoidCallback onFullReset;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Card(
      key: const Key('home_data_management_card'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(Icons.cleaning_services_outlined, color: colors.primary),
                const SizedBox(width: 8),
                Text(
                  'Clear Down & Reset',
                  style: theme.textTheme.titleMedium,
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Selectively clear past activities or setup runs, re-run setup, '
              'or reset all local data. Export a JSON backup anytime first.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton.tonalIcon(
                key: const Key('home_clear_data_button'),
                onPressed: onClearSelected,
                icon: const Icon(Icons.delete_sweep_outlined),
                label: const Text('Clear Selected Data…'),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: <Widget>[
                Expanded(
                  child: OutlinedButton.icon(
                    key: const Key('home_export_backup_button'),
                    onPressed: onExportBackup,
                    icon: const Icon(Icons.upload_file_outlined, size: 18),
                    label: const Text('Export Backup'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    key: const Key('home_rerun_setup_bottom_button'),
                    onPressed: onRerunSetup,
                    icon: const Icon(Icons.restart_alt, size: 18),
                    label: const Text('Re-run Setup'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                key: const Key('home_full_reset_button'),
                onPressed: onFullReset,
                style: OutlinedButton.styleFrom(
                  foregroundColor: colors.error,
                  side: BorderSide(color: colors.error),
                ),
                icon: const Icon(Icons.warning_amber_rounded),
                label: const Text('Reset All Data'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

final class _ClearSelection {
  const _ClearSelection({
    required this.workouts,
    required this.nutrition,
    required this.weights,
    required this.setupHistory,
  });

  final bool workouts;
  final bool nutrition;
  final bool weights;
  final bool setupHistory;

  bool get hasAnySelection => workouts || nutrition || weights || setupHistory;
}

class _ClearDataDialog extends StatefulWidget {
  const _ClearDataDialog({required this.onExportFirst});

  final VoidCallback onExportFirst;

  @override
  State<_ClearDataDialog> createState() => _ClearDataDialogState();
}

class _ClearDataDialogState extends State<_ClearDataDialog> {
  bool _workouts = false;
  bool _nutrition = false;
  bool _weights = false;
  bool _setupHistory = false;

  @override
  Widget build(BuildContext context) {
    final hasSelection = _workouts || _nutrition || _weights || _setupHistory;
    final colors = Theme.of(context).colorScheme;

    return AlertDialog(
      key: const Key('home_clear_data_dialog'),
      title: const Text('Clear Selected Data'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            CheckboxListTile(
              key: const Key('clear_option_workouts'),
              contentPadding: EdgeInsets.zero,
              title: const Text('Workouts & logged sets'),
              value: _workouts,
              onChanged: (bool? v) => setState(() => _workouts = v ?? false),
            ),
            CheckboxListTile(
              key: const Key('clear_option_nutrition'),
              contentPadding: EdgeInsets.zero,
              title: const Text('Nutrition / calorie entries'),
              value: _nutrition,
              onChanged: (bool? v) => setState(() => _nutrition = v ?? false),
            ),
            CheckboxListTile(
              key: const Key('clear_option_weights'),
              contentPadding: EdgeInsets.zero,
              title: const Text('Body-weight logs'),
              value: _weights,
              onChanged: (bool? v) => setState(() => _weights = v ?? false),
            ),
            CheckboxListTile(
              key: const Key('clear_option_setup'),
              contentPadding: EdgeInsets.zero,
              title: const Text('Setup runs & archived plans'),
              subtitle: const Text('Keeps your active plan intact'),
              value: _setupHistory,
              onChanged: (bool? v) =>
                  setState(() => _setupHistory = v ?? false),
            ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: widget.onExportFirst,
          child: const Text('Export Backup'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('home_clear_data_confirm_button'),
          style: FilledButton.styleFrom(
            backgroundColor: colors.error,
            foregroundColor: colors.onError,
          ),
          onPressed: !hasSelection
              ? null
              : () => Navigator.of(context).pop(
                    _ClearSelection(
                      workouts: _workouts,
                      nutrition: _nutrition,
                      weights: _weights,
                      setupHistory: _setupHistory,
                    ),
                  ),
          child: const Text('Clear Selected'),
        ),
      ],
    );
  }
}

class _InfoBadge extends StatelessWidget {
  const _InfoBadge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: theme.textTheme.labelSmall?.copyWith(
          color: colors.onSurfaceVariant,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
