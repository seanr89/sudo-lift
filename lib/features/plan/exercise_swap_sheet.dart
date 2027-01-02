import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/domain/models/enums.dart';
import '../../core/domain/models/exercise_item.dart';
import '../../core/providers/core_providers.dart';
import 'routine_engine.dart';

/// Opens a modal bottom sheet listing valid swap alternatives matching
/// [movementPattern] and compatible with [availableEquipment].
///
/// Returns the selected [ExerciseItem], or `null` if dismissed.
Future<ExerciseItem?> showExerciseSwapSheet(
  BuildContext context, {
  required MovementPattern movementPattern,
  required String currentExerciseId,
  required Set<EquipmentTag> availableEquipment,
}) {
  return showModalBottomSheet<ExerciseItem>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (BuildContext sheetContext) {
      return FractionallySizedBox(
        heightFactor: 0.78,
        child: ExerciseSwapSheet(
          movementPattern: movementPattern,
          currentExerciseId: currentExerciseId,
          availableEquipment: availableEquipment,
        ),
      );
    },
  );
}

class ExerciseSwapSheet extends ConsumerWidget {
  const ExerciseSwapSheet({
    super.key,
    required this.movementPattern,
    required this.currentExerciseId,
    required this.availableEquipment,
  });

  final MovementPattern movementPattern;
  final String currentExerciseId;
  final Set<EquipmentTag> availableEquipment;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final exercisesAsync = ref.watch(allExercisesProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 12, 12),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Swap Exercise',
                      style: theme.textTheme.titleLarge,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${movementPattern.label} alternatives',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close),
                tooltip: 'Close',
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
        ),
        const Divider(),
        Expanded(
          child: exercisesAsync.when(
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
            data: (List<ExerciseItem> catalog) {
              final candidates = RoutineEngine.listSwapCandidates(
                movementPattern: movementPattern,
                currentExerciseId: currentExerciseId,
                availableEquipment: availableEquipment,
                catalog: catalog,
              );

              if (candidates.isEmpty) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'No compatible ${movementPattern.label.toLowerCase()} '
                      'alternatives available for your current equipment.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                );
              }

              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                itemCount: candidates.length,
                separatorBuilder: (BuildContext _, int _) =>
                    const SizedBox(height: 10),
                itemBuilder: (BuildContext context, int index) {
                  final candidate = candidates[index];
                  return _SwapCandidateCard(
                    candidate: candidate,
                    onTap: () => Navigator.of(context).pop(candidate),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

class _SwapCandidateCard extends StatelessWidget {
  const _SwapCandidateCard({
    required this.candidate,
    required this.onTap,
  });

  final ExerciseItem candidate;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Card(
      key: Key('swap_candidate_${candidate.id}'),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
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
                          candidate.name,
                          style: theme.textTheme.titleMedium,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          candidate.primaryMuscle,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.swap_horiz,
                    color: colorScheme.primary,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: <Widget>[
                  if (candidate.isCustom)
                    _BadgeChip(
                      label: 'Custom',
                      backgroundColor: colorScheme.tertiaryContainer,
                      foregroundColor: colorScheme.onTertiaryContainer,
                    ),
                  if (candidate.isCompound)
                    _BadgeChip(
                      label: 'Compound',
                      backgroundColor: colorScheme.primaryContainer,
                      foregroundColor: colorScheme.onPrimaryContainer,
                    ),
                  if (candidate.isBodyweight)
                    _BadgeChip(
                      label: 'Bodyweight',
                      backgroundColor: colorScheme.secondaryContainer,
                      foregroundColor: colorScheme.onSecondaryContainer,
                    ),
                  for (final tag in candidate.requiredEquipment)
                    if (!(candidate.isBodyweight &&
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
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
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
