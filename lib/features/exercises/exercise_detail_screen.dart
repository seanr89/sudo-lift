import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/domain/models/exercise_item.dart';
import '../../core/router/app_router.dart';
import '../plan/routine_engine.dart';
import 'custom_exercise_form_sheet.dart';
import 'exercise_providers.dart';

/// Displays exercise metadata, required equipment, defaults, form cues, and
/// management actions for custom exercises.
class ExerciseDetailScreen extends ConsumerWidget {
  const ExerciseDetailScreen({super.key, required this.exerciseId});

  final String exerciseId;

  Future<void> _editExercise(
    BuildContext context,
    ExerciseItem exercise,
  ) async {
    final updated = await showCustomExerciseFormSheet(
      context,
      initial: exercise,
    );
    if (updated == null || !context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Updated "${updated.name}".')),
    );
  }

  Future<void> _confirmDeleteOrArchive(
    BuildContext context,
    WidgetRef ref,
    ExerciseItem exercise,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: Text('Remove "${exercise.name}"?'),
          content: const Text(
            'If this exercise is referenced by any workout plan or logged '
            'session, it will be archived to keep your history intact. '
            'Otherwise, it will be permanently deleted.',
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              key: const Key('exercise_detail_confirm_delete_button'),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Confirm'),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !context.mounted) return;

    final deleted = await ref
        .read(exerciseActionsProvider)
        .deleteOrArchiveCustomExercise(exercise.id);
    if (!context.mounted) return;

    if (deleted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Deleted "${exercise.name}".')),
      );
      context.pop();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Archived "${exercise.name}" (referenced by history or plans).',
          ),
        ),
      );
    }
  }

  Future<void> _restoreExercise(
    BuildContext context,
    WidgetRef ref,
    ExerciseItem exercise,
  ) async {
    await ref
        .read(exerciseActionsProvider)
        .unarchiveCustomExercise(exercise.id);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Restored "${exercise.name}".')),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final exerciseAsync = ref.watch(exerciseByIdProvider(exerciseId));

    return Scaffold(
      appBar: AppBar(
        title: Text(exerciseAsync.value?.name ?? 'Exercise Details'),
        actions: <Widget>[
          if (exerciseAsync.value?.isCustom == true)
            IconButton(
              key: const Key('exercise_detail_edit_button'),
              tooltip: 'Edit exercise',
              icon: const Icon(Icons.edit_outlined),
              onPressed: () => _editExercise(context, exerciseAsync.value!),
            ),
        ],
      ),
      body: exerciseAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (Object error, StackTrace _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'Failed to load exercise: $error',
              textAlign: TextAlign.center,
              style: TextStyle(color: colorScheme.error),
            ),
          ),
        ),
        data: (ExerciseItem? exercise) {
          if (exercise == null) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('Exercise not found.'),
              ),
            );
          }

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
            children: <Widget>[
              Text(
                '${exercise.movementPattern.label} · ${exercise.primaryMuscle}',
                style: theme.textTheme.titleMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  if (exercise.isCustom)
                    Chip(
                      label: const Text('Custom'),
                      backgroundColor: colorScheme.tertiaryContainer,
                      labelStyle: TextStyle(
                        color: colorScheme.onTertiaryContainer,
                      ),
                    ),
                  if (exercise.isArchived)
                    Chip(
                      label: const Text('Archived'),
                      backgroundColor: colorScheme.errorContainer,
                      labelStyle: TextStyle(
                        color: colorScheme.onErrorContainer,
                      ),
                    ),
                  Chip(
                    label: Text(
                      exercise.isCompound ? 'Compound' : 'Isolation',
                    ),
                  ),
                  if (exercise.isBodyweight)
                    const Chip(label: Text('Bodyweight')),
                ],
              ),
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        'Default Prescription',
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: <Widget>[
                          const Expanded(
                            child: _MetricTile(
                              label: 'Sets',
                              value: '${RoutineEngine.kDefaultTargetSets}',
                            ),
                          ),
                          Expanded(
                            child: _MetricTile(
                              label: 'Reps',
                              value:
                                  '${exercise.defaultRepMin}–${exercise.defaultRepMax}',
                            ),
                          ),
                          Expanded(
                            child: _MetricTile(
                              label: 'Rest',
                              value: _formatRest(exercise.defaultRestSeconds),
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
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        'Required Equipment',
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: <Widget>[
                          for (final tag in exercise.requiredEquipment)
                            Chip(label: Text(tag.label)),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        'Form Cues',
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        exercise.cues.trim().isEmpty
                            ? 'No form cues added yet.'
                            : exercise.cues,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: exercise.cues.trim().isEmpty
                              ? colorScheme.onSurfaceVariant
                              : null,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                key: const Key('exercise_detail_progress_button'),
                onPressed: () => context.push(
                  AppRoutes.exerciseProgress(exercise.id),
                ),
                icon: const Icon(Icons.show_chart),
                label: const Text('View Progress History'),
              ),
              if (exercise.isCustom) ...<Widget>[
                const SizedBox(height: 10),
                if (exercise.isArchived)
                  OutlinedButton.icon(
                    key: const Key('exercise_detail_restore_button'),
                    onPressed: () => _restoreExercise(context, ref, exercise),
                    icon: const Icon(Icons.unarchive_outlined),
                    label: const Text('Restore Exercise'),
                  )
                else
                  OutlinedButton.icon(
                    key: const Key('exercise_detail_delete_button'),
                    onPressed: () =>
                        _confirmDeleteOrArchive(context, ref, exercise),
                    icon: const Icon(Icons.archive_outlined),
                    label: const Text('Archive / Delete Exercise'),
                  ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({required this.label, required this.value});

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
          style: theme.textTheme.labelMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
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
