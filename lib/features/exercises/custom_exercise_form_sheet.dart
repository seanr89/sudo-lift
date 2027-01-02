import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/domain/models/enums.dart';
import '../../core/domain/models/exercise_item.dart';
import 'exercise_providers.dart';

const List<String> _kSuggestedMuscles = <String>[
  'Chest',
  'Lats',
  'Upper Back',
  'Mid Back',
  'Shoulders',
  'Biceps',
  'Triceps',
  'Quads',
  'Hamstrings',
  'Glutes',
  'Posterior Chain',
  'Core',
  'Abs',
  'Obliques',
];

/// Opens a modal bottom sheet to create a new custom exercise or edit
/// [initial]. Returns the saved [ExerciseItem], or `null` if cancelled.
Future<ExerciseItem?> showCustomExerciseFormSheet(
  BuildContext context, {
  ExerciseItem? initial,
}) {
  return showModalBottomSheet<ExerciseItem>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (BuildContext sheetContext) {
      return Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(sheetContext).bottom,
        ),
        child: FractionallySizedBox(
          heightFactor: 0.9,
          child: CustomExerciseFormSheet(initial: initial),
        ),
      );
    },
  );
}

class CustomExerciseFormSheet extends ConsumerStatefulWidget {
  const CustomExerciseFormSheet({super.key, this.initial});

  final ExerciseItem? initial;

  @override
  ConsumerState<CustomExerciseFormSheet> createState() =>
      _CustomExerciseFormSheetState();
}

class _CustomExerciseFormSheetState
    extends ConsumerState<CustomExerciseFormSheet> {
  late final TextEditingController _nameController;
  late final TextEditingController _muscleController;
  late final TextEditingController _repMinController;
  late final TextEditingController _repMaxController;
  late final TextEditingController _restController;
  late final TextEditingController _cuesController;

  late MovementPattern _movementPattern;
  late Set<EquipmentTag> _selectedEquipment;
  late bool _isCompound;
  late bool _isBodyweight;

  bool _isSaving = false;
  Map<String, String> _errors = const <String, String>{};

  bool get _isEditing => widget.initial != null;

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    _nameController = TextEditingController(text: initial?.name ?? '');
    _muscleController =
        TextEditingController(text: initial?.primaryMuscle ?? '');
    _repMinController = TextEditingController(
      text: (initial?.defaultRepMin ?? 8).toString(),
    );
    _repMaxController = TextEditingController(
      text: (initial?.defaultRepMax ?? 12).toString(),
    );
    _restController = TextEditingController(
      text: (initial?.defaultRestSeconds ?? 90).toString(),
    );
    _cuesController = TextEditingController(text: initial?.cues ?? '');

    _movementPattern =
        initial?.movementPattern ?? MovementPattern.horizontalPush;
    _selectedEquipment = initial == null
        ? <EquipmentTag>{EquipmentTag.dumbbells}
        : initial.requiredEquipment.toSet();
    _isCompound = initial?.isCompound ?? true;
    _isBodyweight = initial?.isBodyweight ?? false;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _muscleController.dispose();
    _repMinController.dispose();
    _repMaxController.dispose();
    _restController.dispose();
    _cuesController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_isSaving) return;

    final errors = <String, String>{};
    final name = _nameController.text.trim();
    final muscle = _muscleController.text.trim();
    final repMin = int.tryParse(_repMinController.text.trim());
    final repMax = int.tryParse(_repMaxController.text.trim());
    final restSeconds = int.tryParse(_restController.text.trim());

    if (name.isEmpty) {
      errors['name'] = 'Enter an exercise name.';
    }
    if (muscle.isEmpty) {
      errors['muscle'] = 'Enter a primary muscle group.';
    }
    if (_selectedEquipment.isEmpty) {
      errors['equipment'] = 'Select at least one equipment tag.';
    }
    if (repMin == null || repMin < 1) {
      errors['repMin'] = 'Enter >= 1.';
    }
    if (repMax == null || repMax < 1) {
      errors['repMax'] = 'Enter >= 1.';
    } else if (repMin != null && repMax < repMin) {
      errors['repMax'] = 'Must be >= min.';
    }
    if (restSeconds == null || restSeconds < 0) {
      errors['rest'] = 'Enter >= 0 seconds.';
    }

    if (errors.isNotEmpty) {
      setState(() => _errors = errors);
      return;
    }

    setState(() {
      _errors = const <String, String>{};
      _isSaving = true;
    });

    try {
      final actions = ref.read(exerciseActionsProvider);
      final equipmentList = EquipmentTag.values
          .where(_selectedEquipment.contains)
          .toList(growable: false);

      final ExerciseItem saved;
      if (_isEditing) {
        saved = widget.initial!.copyWith(
          name: name,
          movementPattern: _movementPattern,
          primaryMuscle: muscle,
          requiredEquipment: List<EquipmentTag>.unmodifiable(equipmentList),
          isCompound: _isCompound,
          isBodyweight: _isBodyweight,
          defaultRepMin: repMin!,
          defaultRepMax: repMax!,
          defaultRestSeconds: restSeconds!,
          cues: _cuesController.text.trim(),
          isCustom: true,
        );
        await actions.updateCustomExercise(saved);
      } else {
        saved = await actions.createCustomExercise(
          name: name,
          movementPattern: _movementPattern,
          primaryMuscle: muscle,
          requiredEquipment: equipmentList,
          isCompound: _isCompound,
          isBodyweight: _isBodyweight,
          defaultRepMin: repMin!,
          defaultRepMax: repMax!,
          defaultRestSeconds: restSeconds!,
          cues: _cuesController.text.trim(),
        );
      }

      if (mounted) {
        Navigator.of(context).pop(saved);
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not save exercise: $error')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 12, 12),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  _isEditing ? 'Edit Custom Exercise' : 'New Custom Exercise',
                  style: theme.textTheme.titleLarge,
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
        const Divider(height: 1),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            children: <Widget>[
              TextField(
                key: const Key('custom_exercise_name_field'),
                controller: _nameController,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(
                  labelText: 'Exercise Name',
                  hintText: 'e.g. Cable Lateral Raise',
                  errorText: _errors['name'],
                ),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<MovementPattern>(
                key: const Key('custom_exercise_pattern_dropdown'),
                initialValue: _movementPattern,
                decoration: const InputDecoration(
                  labelText: 'Movement Pattern',
                ),
                items: MovementPattern.values
                    .map(
                      (MovementPattern pattern) =>
                          DropdownMenuItem<MovementPattern>(
                        value: pattern,
                        child: Text(pattern.label),
                      ),
                    )
                    .toList(growable: false),
                onChanged: (MovementPattern? value) {
                  if (value == null) return;
                  setState(() => _movementPattern = value);
                },
              ),
              const SizedBox(height: 16),
              TextField(
                key: const Key('custom_exercise_muscle_field'),
                controller: _muscleController,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(
                  labelText: 'Primary Muscle',
                  hintText: 'e.g. Shoulders',
                  errorText: _errors['muscle'],
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: <Widget>[
                  for (final muscle in _kSuggestedMuscles)
                    ActionChip(
                      label: Text(muscle),
                      visualDensity: VisualDensity.compact,
                      onPressed: () {
                        setState(() {
                          _muscleController.text = muscle;
                          _errors = <String, String>{
                            ..._errors,
                          }..remove('muscle');
                        });
                      },
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                'Required Equipment',
                style: theme.textTheme.labelLarge,
              ),
              if (_errors['equipment'] != null) ...<Widget>[
                const SizedBox(height: 4),
                Text(
                  _errors['equipment']!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.error,
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  for (final tag in EquipmentTag.values)
                    FilterChip(
                      key: Key('custom_exercise_equipment_${tag.dbValue}'),
                      label: Text(tag.label),
                      selected: _selectedEquipment.contains(tag),
                      onSelected: (bool selected) {
                        setState(() {
                          if (selected) {
                            _selectedEquipment.add(tag);
                          } else {
                            _selectedEquipment.remove(tag);
                          }
                          _errors = <String, String>{
                            ..._errors,
                          }..remove('equipment');
                        });
                      },
                    ),
                ],
              ),
              const SizedBox(height: 12),
              SwitchListTile(
                key: const Key('custom_exercise_compound_switch'),
                contentPadding: EdgeInsets.zero,
                title: const Text('Compound Movement'),
                subtitle: const Text('Works multiple joints and muscle groups'),
                value: _isCompound,
                onChanged: (bool value) => setState(() => _isCompound = value),
              ),
              SwitchListTile(
                key: const Key('custom_exercise_bodyweight_switch'),
                contentPadding: EdgeInsets.zero,
                title: const Text('Bodyweight Exercise'),
                subtitle: const Text('Uses bodyweight as primary resistance'),
                value: _isBodyweight,
                onChanged: (bool value) {
                  setState(() {
                    _isBodyweight = value;
                    if (value && _selectedEquipment.isEmpty) {
                      _selectedEquipment.add(EquipmentTag.bodyweight);
                    }
                  });
                },
              ),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(
                    child: TextField(
                      key: const Key('custom_exercise_rep_min_field'),
                      controller: _repMinController,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: 'Min Reps',
                        errorText: _errors['repMin'],
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      key: const Key('custom_exercise_rep_max_field'),
                      controller: _repMaxController,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: 'Max Reps',
                        errorText: _errors['repMax'],
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      key: const Key('custom_exercise_rest_field'),
                      controller: _restController,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: 'Rest (sec)',
                        errorText: _errors['rest'],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              TextField(
                key: const Key('custom_exercise_cues_field'),
                controller: _cuesController,
                maxLines: 3,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Form Cues',
                  hintText: 'Personal setup tips, tempo, or range of motion...',
                  alignLabelWithHint: true,
                ),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
          child: FilledButton.icon(
            key: const Key('custom_exercise_save_button'),
            onPressed: _isSaving ? null : _save,
            icon: _isSaving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.check),
            label: Text(_isEditing ? 'Save Changes' : 'Create Exercise'),
          ),
        ),
      ],
    );
  }
}
