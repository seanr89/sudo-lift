import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/domain/models/enums.dart';
import '../../core/domain/models/exercise_item.dart';
import '../../core/providers/core_providers.dart';
import '../../core/router/app_router.dart';
import '../plan/plan_providers.dart';
import '../plan/routine_engine.dart';
import 'custom_exercise_form_sheet.dart';
import 'exercise_providers.dart';

/// Searchable, filterable catalog of seeded and user-defined custom exercises.
class ExerciseLibraryScreen extends ConsumerStatefulWidget {
  const ExerciseLibraryScreen({super.key});

  @override
  ConsumerState<ExerciseLibraryScreen> createState() =>
      _ExerciseLibraryScreenState();
}

class _ExerciseLibraryScreenState extends ConsumerState<ExerciseLibraryScreen> {
  final TextEditingController _searchController = TextEditingController();

  String _query = '';
  MovementPattern? _selectedPattern;
  String? _selectedMuscle;
  EquipmentTag? _selectedEquipment;
  bool _customOnly = false;
  bool _compatibleOnly = false;
  bool _showArchived = false;

  bool get _hasActiveFilters =>
      _query.trim().isNotEmpty ||
      _selectedPattern != null ||
      _selectedMuscle != null ||
      _selectedEquipment != null ||
      _customOnly ||
      _compatibleOnly ||
      _showArchived;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _clearFilters() {
    setState(() {
      _searchController.clear();
      _query = '';
      _selectedPattern = null;
      _selectedMuscle = null;
      _selectedEquipment = null;
      _customOnly = false;
      _compatibleOnly = false;
      _showArchived = false;
    });
  }

  Future<void> _openCreateSheet() async {
    final created = await showCustomExerciseFormSheet(context);
    if (created == null || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Created "${created.name}".')),
    );
  }

  List<ExerciseItem> _applyFilters(
    List<ExerciseItem> exercises,
    Set<EquipmentTag>? profileEquipment,
  ) {
    final normalizedQuery = _query.trim().toLowerCase();
    return exercises.where((ExerciseItem item) {
      if (!_showArchived && item.isArchived) return false;
      if (_customOnly && !item.isCustom) return false;
      if (_selectedPattern != null &&
          item.movementPattern != _selectedPattern) {
        return false;
      }
      if (_selectedMuscle != null && item.primaryMuscle != _selectedMuscle) {
        return false;
      }
      if (_selectedEquipment != null &&
          !item.requiredEquipment.contains(_selectedEquipment)) {
        return false;
      }
      if (_compatibleOnly &&
          profileEquipment != null &&
          !RoutineEngine.isCompatible(item, profileEquipment)) {
        return false;
      }
      if (normalizedQuery.isNotEmpty) {
        final haystack = '${item.name} ${item.primaryMuscle} '
                '${item.movementPattern.label} ${item.cues}'
            .toLowerCase();
        if (!haystack.contains(normalizedQuery)) return false;
      }
      return true;
    }).toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final exercisesAsync = ref.watch(allExercisesIncludingArchivedProvider);
    final profile = ref.watch(activeProfileProvider).value;
    final profileEquipment = profile == null
        ? null
        : equipmentSetForEnvironment(profile, profile.activeEnvironment);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Exercise Library'),
        actions: <Widget>[
          if (_hasActiveFilters)
            TextButton(
              key: const Key('exercise_library_clear_filters'),
              onPressed: _clearFilters,
              child: const Text('Clear'),
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('exercise_library_add_button'),
        onPressed: _openCreateSheet,
        icon: const Icon(Icons.add),
        label: const Text('New Exercise'),
      ),
      body: exercisesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (Object error, StackTrace _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'Failed to load exercises: $error',
              textAlign: TextAlign.center,
              style: TextStyle(color: colorScheme.error),
            ),
          ),
        ),
        data: (List<ExerciseItem> allExercises) {
          final muscles = allExercises
              .map((ExerciseItem e) => e.primaryMuscle)
              .toSet()
              .toList()
            ..sort();
          final filtered = _applyFilters(allExercises, profileEquipment);

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: TextField(
                  key: const Key('exercise_library_search_field'),
                  controller: _searchController,
                  onChanged: (String value) => setState(() => _query = value),
                  decoration: InputDecoration(
                    hintText: 'Search name, muscle, pattern, or cues',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _query.isEmpty
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.clear),
                            tooltip: 'Clear search',
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _query = '');
                            },
                          ),
                    isDense: true,
                  ),
                ),
              ),
              _FilterStrip(
                children: <Widget>[
                  FilterChip(
                    key: const Key('filter_custom_only'),
                    label: const Text('Custom'),
                    selected: _customOnly,
                    onSelected: (bool selected) =>
                        setState(() => _customOnly = selected),
                  ),
                  if (profileEquipment != null)
                    FilterChip(
                      key: const Key('filter_compatible_only'),
                      label: Text('My ${profile!.activeEnvironment.label}'),
                      selected: _compatibleOnly,
                      onSelected: (bool selected) =>
                          setState(() => _compatibleOnly = selected),
                    ),
                  FilterChip(
                    key: const Key('filter_show_archived'),
                    label: const Text('Show Archived'),
                    selected: _showArchived,
                    onSelected: (bool selected) =>
                        setState(() => _showArchived = selected),
                  ),
                ],
              ),
              _FilterStrip(
                children: <Widget>[
                  for (final pattern in MovementPattern.values)
                    ChoiceChip(
                      key: Key('filter_pattern_${pattern.dbValue}'),
                      label: Text(pattern.label),
                      selected: _selectedPattern == pattern,
                      onSelected: (bool selected) => setState(
                        () => _selectedPattern = selected ? pattern : null,
                      ),
                    ),
                ],
              ),
              if (muscles.isNotEmpty)
                _FilterStrip(
                  children: <Widget>[
                    for (final muscle in muscles)
                      ChoiceChip(
                        key: Key('filter_muscle_$muscle'),
                        label: Text(muscle),
                        selected: _selectedMuscle == muscle,
                        onSelected: (bool selected) => setState(
                          () => _selectedMuscle = selected ? muscle : null,
                        ),
                      ),
                  ],
                ),
              _FilterStrip(
                children: <Widget>[
                  for (final tag in EquipmentTag.values)
                    ChoiceChip(
                      key: Key('filter_equipment_${tag.dbValue}'),
                      label: Text(tag.label),
                      selected: _selectedEquipment == tag,
                      onSelected: (bool selected) => setState(
                        () => _selectedEquipment = selected ? tag : null,
                      ),
                    ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
                child: Text(
                  '${filtered.length} '
                  '${filtered.length == 1 ? 'exercise' : 'exercises'}',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: filtered.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Icon(
                                Icons.search_off,
                                size: 40,
                                color: colorScheme.onSurfaceVariant,
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'No exercises match your current filters.',
                                textAlign: TextAlign.center,
                                style: theme.textTheme.bodyLarge?.copyWith(
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                              if (_hasActiveFilters) ...<Widget>[
                                const SizedBox(height: 12),
                                OutlinedButton(
                                  onPressed: _clearFilters,
                                  child: const Text('Clear Filters'),
                                ),
                              ],
                            ],
                          ),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
                        itemCount: filtered.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (BuildContext context, int index) {
                          final exercise = filtered[index];
                          return _ExerciseLibraryCard(
                            exercise: exercise,
                            onTap: () => context.push(
                              AppRoutes.exerciseDetail(exercise.id),
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _FilterStrip extends StatelessWidget {
  const _FilterStrip({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        itemCount: children.length,
        separatorBuilder: (_, _) => const SizedBox(width: 6),
        itemBuilder: (_, int index) => children[index],
      ),
    );
  }
}

class _ExerciseLibraryCard extends StatelessWidget {
  const _ExerciseLibraryCard({
    required this.exercise,
    required this.onTap,
  });

  final ExerciseItem exercise;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Card(
      key: Key('exercise_library_card_${exercise.id}'),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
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
                  Icon(
                    Icons.chevron_right,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: <Widget>[
                  if (exercise.isCustom)
                    _BadgeChip(
                      label: 'Custom',
                      backgroundColor: colorScheme.tertiaryContainer,
                      foregroundColor: colorScheme.onTertiaryContainer,
                    ),
                  if (exercise.isArchived)
                    _BadgeChip(
                      label: 'Archived',
                      backgroundColor: colorScheme.errorContainer,
                      foregroundColor: colorScheme.onErrorContainer,
                    ),
                  if (exercise.isCompound)
                    _BadgeChip(
                      label: 'Compound',
                      backgroundColor: colorScheme.primaryContainer,
                      foregroundColor: colorScheme.onPrimaryContainer,
                    ),
                  if (exercise.isBodyweight)
                    _BadgeChip(
                      label: 'Bodyweight',
                      backgroundColor: colorScheme.secondaryContainer,
                      foregroundColor: colorScheme.onSecondaryContainer,
                    ),
                  for (final tag in exercise.requiredEquipment)
                    if (!(exercise.isBodyweight &&
                        tag == EquipmentTag.bodyweight))
                      _BadgeChip(
                        label: tag.label,
                        backgroundColor: colorScheme.surfaceContainerHighest,
                        foregroundColor: colorScheme.onSurfaceVariant,
                      ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BadgeChip extends StatelessWidget {
  const _BadgeChip({
    required this.label,
    required this.backgroundColor,
    required this.foregroundColor,
  });

  final String label;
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
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: foregroundColor,
              fontWeight: FontWeight.w600,
            ),
      ),
    );
  }
}
