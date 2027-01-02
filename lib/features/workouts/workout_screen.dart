import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/database/app_database.dart';
import '../../core/database/daos/workout_dao.dart';
import '../../core/domain/models/enums.dart';
import '../../core/domain/models/exercise_item.dart';
import '../../core/domain/models/progression_hint.dart';
import '../../core/domain/unit_converter.dart';
import '../../core/providers/core_providers.dart';
import '../plan/routine_engine.dart';
import 'active_session_controller.dart';
import 'rest_timer_bar.dart';

String _weightUnitLabel(UnitSystem unitSystem) => switch (unitSystem) {
      UnitSystem.metric => 'kg',
      UnitSystem.imperial => 'lbs',
    };

String _formatRestSeconds(int restSeconds) {
  final minutes = restSeconds ~/ 60;
  final seconds = restSeconds % 60;
  if (minutes == 0) return '${seconds}s';
  if (seconds == 0) return '${minutes}m';
  return '${minutes}m ${seconds}s';
}

/// Full-screen active workout logger with progression hints, tabular set rows,
/// immediate Drift persistence, in-session exercise swaps, and rest timer bar.
class WorkoutScreen extends ConsumerStatefulWidget {
  const WorkoutScreen({super.key, required this.sessionId});

  final int sessionId;

  @override
  ConsumerState<WorkoutScreen> createState() => _WorkoutScreenState();
}

class _WorkoutScreenState extends ConsumerState<WorkoutScreen> {
  Future<void> _confirmDiscard(
    BuildContext context,
    ActiveSessionController controller,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('Discard workout?'),
        content: const Text(
          'This session will be marked discarded and won\'t advance your plan rotation.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const Key('confirm_discard_button'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(dialogContext).colorScheme.error,
              foregroundColor: Theme.of(dialogContext).colorScheme.onError,
            ),
            child: const Text('Discard'),
          ),
        ],
      ),
    );

    if (confirmed != true || !context.mounted) return;
    await controller.discardWorkout();
    if (!context.mounted) return;
    context.go('/today');
  }

  Future<void> _finishWorkout(
    BuildContext context,
    ActiveSessionController controller,
    UnitSystem unitSystem,
  ) async {
    final summary = await controller.finishWorkout();
    if (!context.mounted) return;

    final volumeLabel = UnitConverter.formatWeight(
      summary.totalVolumeKg,
      unitSystem,
    );

    await showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        icon: Icon(
          Icons.check_circle_outline,
          color: Theme.of(dialogContext).colorScheme.primary,
          size: 36,
        ),
        title: const Text('Workout Complete'),
        content: Text(
          '${summary.dayLabel} (${summary.environmentUsed.label})\n'
          '${summary.completedSets}/${summary.totalSets} sets completed · '
          '$volumeLabel volume',
          textAlign: TextAlign.center,
        ),
        actions: <Widget>[
          FilledButton(
            key: const Key('finish_summary_done_button'),
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Done'),
          ),
        ],
      ),
    );

    if (!context.mounted) return;
    context.go('/today');
  }

  Future<void> _openSwapSheet(
    BuildContext context,
    ActiveSessionController controller,
    ActiveSessionState state,
    SessionExerciseWithSets item,
  ) async {
    final catalog =
        ref.read(allExercisesProvider).value ??
        await ref.read(exerciseDaoProvider).getAllExercises();
    if (!context.mounted) return;
    final replacement = await showModalBottomSheet<ExerciseItem>(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext sheetContext) => _WorkoutExerciseSwapSheet(
        currentExercise: item.exercise,
        movementPattern: item.sessionExercise.movementPattern,
        availableEquipment: state.availableEquipment,
        catalog: catalog,
        environment: state.sessionDetail?.session.environmentUsed ??
            TrainingEnvironment.gym,
      ),
    );
    if (replacement == null || !context.mounted) return;
    await controller.swapSessionExercise(item.sessionExercise.id, replacement);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Swapped to ${replacement.name} for this session.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = activeSessionControllerProvider(widget.sessionId);
    final state = ref.watch(provider);
    final controller = ref.read(provider.notifier);

    ref.listen<ActiveSessionState>(
      provider,
      (ActiveSessionState? previous, ActiveSessionState next) {
        final prevCount = previous?.restFinishedAlertCount ?? 0;
        if (next.restFinishedAlertCount > prevCount &&
            next.restFinishedMessage != null &&
            context.mounted) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(
                content: Text(next.restFinishedMessage!),
                duration: const Duration(seconds: 4),
              ),
            );
        }
      },
    );

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final detail = state.sessionDetail;
    final session = detail?.session;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: session == null
            ? const Text('Active Workout')
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    session.dayLabel,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  _EnvironmentBadge(environment: session.environmentUsed),
                ],
              ),
        actions: session == null
            ? null
            : <Widget>[
                TextButton(
                  key: const Key('workout_discard_button'),
                  onPressed: state.isActionPending
                      ? null
                      : () => _confirmDiscard(context, controller),
                  style: TextButton.styleFrom(
                    foregroundColor: colorScheme.error,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                  child: const Text('Discard'),
                ),
                const SizedBox(width: 4),
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: FilledButton(
                    key: const Key('workout_finish_button'),
                    onPressed: state.isActionPending
                        ? null
                        : () => _finishWorkout(
                              context,
                              controller,
                              state.unitSystem,
                            ),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 40),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                    ),
                    child: const Text('Finish Workout'),
                  ),
                ),
              ],
      ),
      body: _buildBody(context, state, controller),
      bottomNavigationBar: state.isRestTimerActive
          ? RestTimerBar(
              remainingSeconds: state.restRemainingSeconds,
              progress: state.restProgress,
              onAdjust: (Duration delta) =>
                  unawaited(controller.adjustRestTimer(delta)),
              onSkip: () => unawaited(controller.skipRestTimer()),
            )
          : null,
    );
  }

  Widget _buildBody(
    BuildContext context,
    ActiveSessionState state,
    ActiveSessionController controller,
  ) {
    if (state.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (state.error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'Unable to load workout session: ${state.error}',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    final detail = state.sessionDetail;
    if (detail == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const Text('Workout session not found.'),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => context.go('/today'),
                child: const Text('Back to Today'),
              ),
            ],
          ),
        ),
      );
    }

    final completed = state.completedSets;
    final total = state.totalSets;
    final progress = total == 0 ? 0.0 : completed / total;

    return ListView.builder(
      padding: EdgeInsets.fromLTRB(
        16,
        12,
        16,
        state.isRestTimerActive ? 24 : 32,
      ),
      itemCount: detail.exercises.length + 1,
      itemBuilder: (BuildContext context, int index) {
        if (index == 0) {
          return _SessionProgressHeader(
            completedSets: completed,
            totalSets: total,
            progress: progress,
            totalVolumeKg: state.totalVolumeKg,
            unitSystem: state.unitSystem,
          );
        }

        final item = detail.exercises[index - 1];
        final hint = state.progressionHints[item.sessionExercise.id];

        return Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (hint != null) ...<Widget>[
                _ProgressionHintBanner(
                  key: Key('progression_hint_${item.sessionExercise.id}'),
                  hint: hint,
                ),
                const SizedBox(height: 8),
              ],
              _WorkoutExerciseCard(
                key: ValueKey<int>(item.sessionExercise.id),
                item: item,
                unitSystem: state.unitSystem,
                onSwap: () => _openSwapSheet(context, controller, state, item),
                onUpdateSet: (int setId, {double? weightKg, int? reps}) =>
                    controller.updateSetValues(
                  setId,
                  weightKg: weightKg,
                  reps: reps,
                ),
                onToggleCompleted: (LoggedSet setRow) =>
                    controller.toggleSetCompleted(
                  setRow,
                  item.sessionExercise.restSeconds,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _EnvironmentBadge extends StatelessWidget {
  const _EnvironmentBadge({required this.environment});

  final TrainingEnvironment environment;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final icon = switch (environment) {
      TrainingEnvironment.gym => Icons.fitness_center,
      TrainingEnvironment.home => Icons.home_outlined,
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: colorScheme.secondaryContainer,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icon, size: 12, color: colorScheme.onSecondaryContainer),
          const SizedBox(width: 4),
          Text(
            environment.label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: colorScheme.onSecondaryContainer,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _SessionProgressHeader extends StatelessWidget {
  const _SessionProgressHeader({
    required this.completedSets,
    required this.totalSets,
    required this.progress,
    required this.totalVolumeKg,
    required this.unitSystem,
  });

  final int completedSets;
  final int totalSets;
  final double progress;
  final double totalVolumeKg;
  final UnitSystem unitSystem;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                Text(
                  '$completedSets / $totalSets sets done',
                  style: theme.textTheme.labelLarge,
                ),
                Text(
                  '${UnitConverter.formatWeight(totalVolumeKg, unitSystem)} volume',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    fontFeatures: const <FontFeature>[
                      FontFeature.tabularFigures(),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            LinearProgressIndicator(value: progress.clamp(0.0, 1.0)),
          ],
        ),
      ),
    );
  }
}

class _ProgressionHintBanner extends StatelessWidget {
  const _ProgressionHintBanner({
    super.key,
    required this.hint,
  });

  final ProgressionHint hint;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final ({Color background, Color foreground, IconData icon}) style =
        switch (hint.action) {
      ProgressionAction.increaseWeight => (
          background: colorScheme.primaryContainer,
          foreground: colorScheme.onPrimaryContainer,
          icon: Icons.trending_up,
        ),
      ProgressionAction.increaseReps => (
          background: colorScheme.tertiaryContainer,
          foreground: colorScheme.onTertiaryContainer,
          icon: Icons.add_task,
        ),
      ProgressionAction.maintainAndBeat => (
          background: colorScheme.secondaryContainer,
          foreground: colorScheme.onSecondaryContainer,
          icon: Icons.track_changes,
        ),
      ProgressionAction.initialEntry => (
          background: colorScheme.surfaceContainerHighest,
          foreground: colorScheme.onSurfaceVariant,
          icon: Icons.flag_outlined,
        ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: style.background,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: <Widget>[
          Icon(style.icon, size: 18, color: style.foreground),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              hint.message,
              style: theme.textTheme.labelMedium?.copyWith(
                color: style.foreground,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _WorkoutExerciseCard extends StatefulWidget {
  const _WorkoutExerciseCard({
    super.key,
    required this.item,
    required this.unitSystem,
    required this.onSwap,
    required this.onUpdateSet,
    required this.onToggleCompleted,
  });

  final SessionExerciseWithSets item;
  final UnitSystem unitSystem;
  final VoidCallback onSwap;
  final Future<void> Function(int setId, {double? weightKg, int? reps})
      onUpdateSet;
  final Future<void> Function(LoggedSet setRow) onToggleCompleted;

  @override
  State<_WorkoutExerciseCard> createState() => _WorkoutExerciseCardState();
}

class _WorkoutExerciseCardState extends State<_WorkoutExerciseCard> {
  bool _showCues = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final se = widget.item.sessionExercise;
    final exercise = widget.item.exercise;
    final unitLabel = _weightUnitLabel(widget.unitSystem);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        exercise.name,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: <Widget>[
                          _CompactChip(
                            label: se.movementPattern.label,
                            background: colorScheme.secondaryContainer,
                            foreground: colorScheme.onSecondaryContainer,
                          ),
                          _CompactChip(
                            label: exercise.primaryMuscle,
                            background: colorScheme.surfaceContainerHighest,
                            foreground: colorScheme.onSurfaceVariant,
                          ),
                          _CompactChip(
                            label:
                                '${se.targetSets}×${se.repMin}–${se.repMax} · ${_formatRestSeconds(se.restSeconds)} rest',
                            background: colorScheme.surfaceContainerHighest,
                            foreground: colorScheme.onSurfaceVariant,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                TextButton.icon(
                  key: Key('swap_exercise_${se.id}'),
                  onPressed: widget.onSwap,
                  icon: const Icon(Icons.swap_horiz, size: 18),
                  label: const Text('Swap'),
                  style: TextButton.styleFrom(
                    minimumSize: const Size(48, 44),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                ),
              ],
            ),
            if (exercise.cues.trim().isNotEmpty) ...<Widget>[
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerLeft,
                child: InkWell(
                  key: Key('toggle_cues_${se.id}'),
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => setState(() => _showCues = !_showCues),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(
                          _showCues ? Icons.expand_less : Icons.expand_more,
                          size: 18,
                          color: colorScheme.primary,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          _showCues ? 'Hide form cues' : 'Form cues',
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: colorScheme.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (_showCues) ...<Widget>[
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: colorScheme.surfaceContainerHighest
                        .withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    exercise.cues,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ],
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Row(
                children: <Widget>[
                  SizedBox(
                    width: 40,
                    child: Text(
                      'SET',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      exercise.isBodyweight
                          ? 'WT ($unitLabel / BW)'
                          : 'WEIGHT ($unitLabel)',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 84,
                    child: Text(
                      'REPS',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 48,
                    child: Text(
                      'DONE',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            for (var i = 0; i < widget.item.sets.length; i++) ...<Widget>[
              if (i > 0) const SizedBox(height: 8),
              _SetRowWidget(
                key: ValueKey<int>(widget.item.sets[i].id),
                setRow: widget.item.sets[i],
                isBodyweight: exercise.isBodyweight,
                unitSystem: widget.unitSystem,
                onUpdateSet: widget.onUpdateSet,
                onToggleCompleted: () =>
                    widget.onToggleCompleted(widget.item.sets[i]),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CompactChip extends StatelessWidget {
  const _CompactChip({
    required this.label,
    required this.background,
    required this.foreground,
  });

  final String label;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: foreground,
              fontWeight: FontWeight.w600,
            ),
      ),
    );
  }
}

class _SetRowWidget extends StatefulWidget {
  const _SetRowWidget({
    super.key,
    required this.setRow,
    required this.isBodyweight,
    required this.unitSystem,
    required this.onUpdateSet,
    required this.onToggleCompleted,
  });

  final LoggedSet setRow;
  final bool isBodyweight;
  final UnitSystem unitSystem;
  final Future<void> Function(int setId, {double? weightKg, int? reps})
      onUpdateSet;
  final Future<void> Function() onToggleCompleted;

  @override
  State<_SetRowWidget> createState() => _SetRowWidgetState();
}

class _SetRowWidgetState extends State<_SetRowWidget> {
  late final TextEditingController _weightController;
  late final TextEditingController _repsController;
  late final FocusNode _weightFocus;
  late final FocusNode _repsFocus;

  @override
  void initState() {
    super.initState();
    _weightController = TextEditingController(text: _formatWeightText());
    _repsController =
        TextEditingController(text: widget.setRow.reps.toString());
    _weightFocus = FocusNode();
    _repsFocus = FocusNode();
  }

  @override
  void didUpdateWidget(covariant _SetRowWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    final unitChanged = oldWidget.unitSystem != widget.unitSystem;
    final weightChanged = oldWidget.setRow.weightKg != widget.setRow.weightKg;
    if ((unitChanged || weightChanged) && !_weightFocus.hasFocus) {
      final nextText = _formatWeightText();
      if (_weightController.text != nextText) {
        _weightController.text = nextText;
      }
    }

    if (oldWidget.setRow.reps != widget.setRow.reps && !_repsFocus.hasFocus) {
      final nextReps = widget.setRow.reps.toString();
      if (_repsController.text != nextReps) {
        _repsController.text = nextReps;
      }
    }
  }

  @override
  void dispose() {
    _weightFocus.dispose();
    _repsFocus.dispose();
    _weightController.dispose();
    _repsController.dispose();
    super.dispose();
  }

  String _formatWeightText() {
    if (widget.isBodyweight && widget.setRow.weightKg == 0) {
      return '';
    }
    return UnitConverter.formatWeight(
      widget.setRow.weightKg,
      widget.unitSystem,
      includeUnit: false,
    );
  }

  void _onWeightChanged(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      if (widget.isBodyweight) {
        unawaited(widget.onUpdateSet(widget.setRow.id, weightKg: 0.0));
      }
      return;
    }
    final kg = UnitConverter.parseWeightToKg(trimmed, widget.unitSystem);
    if (kg == null) return;
    unawaited(widget.onUpdateSet(widget.setRow.id, weightKg: kg));
  }

  void _onRepsChanged(String raw) {
    final parsed = int.tryParse(raw.trim());
    if (parsed == null || parsed < 0) return;
    unawaited(widget.onUpdateSet(widget.setRow.id, reps: parsed));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final completed = widget.setRow.isCompleted;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      decoration: BoxDecoration(
        color: completed
            ? colorScheme.primaryContainer.withValues(alpha: 0.35)
            : colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: completed ? colorScheme.primary : colorScheme.outlineVariant,
        ),
      ),
      child: Row(
        children: <Widget>[
          SizedBox(
            width: 34,
            child: Text(
              '${widget.setRow.setNumber}',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
                color: completed
                    ? colorScheme.primary
                    : colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: TextField(
              key: Key('set_weight_${widget.setRow.id}'),
              controller: _weightController,
              focusNode: _weightFocus,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              textInputAction: TextInputAction.next,
              inputFormatters: <TextInputFormatter>[
                FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}$')),
              ],
              onChanged: _onWeightChanged,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              ),
              decoration: InputDecoration(
                isDense: true,
                hintText: widget.isBodyweight ? 'BW' : '0',
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 12,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 84,
            child: TextField(
              key: Key('set_reps_${widget.setRow.id}'),
              controller: _repsController,
              focusNode: _repsFocus,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.done,
              inputFormatters: <TextInputFormatter>[
                FilteringTextInputFormatter.digitsOnly,
              ],
              onChanged: _onRepsChanged,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              ),
              decoration: const InputDecoration(
                isDense: true,
                hintText: '0',
                contentPadding: EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 12,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Semantics(
            button: true,
            checked: completed,
            label: 'Complete set ${widget.setRow.setNumber}',
            child: InkWell(
              key: Key('set_complete_${widget.setRow.id}'),
              borderRadius: BorderRadius.circular(12),
              onTap: () => unawaited(widget.onToggleCompleted()),
              child: Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: completed
                      ? colorScheme.primary
                      : colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: completed
                        ? colorScheme.primary
                        : colorScheme.outlineVariant,
                  ),
                ),
                child: Icon(
                  completed ? Icons.check_rounded : Icons.check,
                  color: completed
                      ? colorScheme.onPrimary
                      : colorScheme.onSurfaceVariant,
                  size: 26,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _WorkoutExerciseSwapSheet extends StatelessWidget {
  const _WorkoutExerciseSwapSheet({
    required this.currentExercise,
    required this.movementPattern,
    required this.availableEquipment,
    required this.catalog,
    required this.environment,
  });

  final ExerciseItem currentExercise;
  final MovementPattern movementPattern;
  final Set<EquipmentTag> availableEquipment;
  final List<ExerciseItem> catalog;
  final TrainingEnvironment environment;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final candidates = RoutineEngine.listSwapCandidates(
      movementPattern: movementPattern,
      currentExerciseId: currentExercise.id,
      availableEquipment: availableEquipment,
      catalog: catalog,
    );

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.7,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'Swap ${currentExercise.name}',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${movementPattern.label} alternatives for ${environment.label} (this session only).',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            if (candidates.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'No compatible alternatives available for this movement pattern.',
                  textAlign: TextAlign.center,
                ),
              )
            else
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: candidates.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (BuildContext context, int index) {
                    final candidate = candidates[index];
                    return ListTile(
                      key: Key('swap_candidate_${candidate.id}'),
                      title: Row(
                        children: <Widget>[
                          Expanded(child: Text(candidate.name)),
                          if (candidate.isCustom) ...<Widget>[
                            const SizedBox(width: 8),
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
                                'Custom',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: colorScheme.onTertiaryContainer,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      subtitle: Text(
                        '${candidate.primaryMuscle} · '
                        '${candidate.requiredEquipment.map((e) => e.label).join(', ')}',
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).pop(candidate),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}
