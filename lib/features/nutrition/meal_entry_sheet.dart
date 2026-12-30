import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/database/app_database.dart';
import 'nutrition_providers.dart';

/// Opens a fast modal bottom sheet to add a new meal or edit an existing one.
///
/// Cross-feature contract: also invoked by `TodayScreen`'s `+ Quick Log` button.
Future<void> showMealEntrySheet(
  BuildContext context, {
  DateTime? initialDate,
  CalorieEntry? existing,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (BuildContext sheetContext) {
      return _MealEntrySheet(
        initialDate: initialDate,
        existing: existing,
      );
    },
  );
}

class _MealEntrySheet extends ConsumerStatefulWidget {
  const _MealEntrySheet({
    this.initialDate,
    this.existing,
  });

  final DateTime? initialDate;
  final CalorieEntry? existing;

  @override
  ConsumerState<_MealEntrySheet> createState() => _MealEntrySheetState();
}

class _MealEntrySheetState extends ConsumerState<_MealEntrySheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _labelController;
  late final TextEditingController _caloriesController;
  late final TextEditingController _proteinController;

  bool _isSaving = false;

  bool get _isEditing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _labelController = TextEditingController(text: existing?.label ?? '');
    _caloriesController = TextEditingController(
      text: existing == null ? '' : existing.calories.toString(),
    );
    _proteinController = TextEditingController(
      text: existing == null ? '' : existing.proteinG.toString(),
    );
  }

  @override
  void dispose() {
    _labelController.dispose();
    _caloriesController.dispose();
    _proteinController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_isSaving) return;
    final form = _formKey.currentState;
    if (form == null || !form.validate()) return;

    final label = _labelController.text.trim();
    final calories = int.parse(_caloriesController.text.trim());
    final proteinText = _proteinController.text.trim();
    final proteinG = proteinText.isEmpty ? 0 : int.parse(proteinText);

    setState(() => _isSaving = true);
    final actions = ref.read(nutritionActionsProvider);
    final existing = widget.existing;

    try {
      if (existing != null) {
        await actions.updateMeal(
          id: existing.id,
          label: label,
          calories: calories,
          proteinG: proteinG,
        );
      } else {
        final targetDateIso = widget.initialDate != null
            ? formatDateIso(widget.initialDate!)
            : ref.read(selectedDateIsoProvider);
        await actions.addMealForIsoDate(
          dateIso: targetDateIso,
          label: label,
          calories: calories,
          proteinG: proteinG,
        );
      }
      if (mounted) {
        Navigator.of(context).pop();
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  Future<void> _delete() async {
    final existing = widget.existing;
    if (existing == null || _isSaving) return;

    setState(() => _isSaving = true);
    final actions = ref.read(nutritionActionsProvider);
    final messenger = ScaffoldMessenger.maybeOf(context);
    final navigator = Navigator.of(context);

    try {
      await actions.deleteMeal(existing.id);
      navigator.pop();
      messenger
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('Deleted "${existing.label}"'),
            action: SnackBarAction(
              label: 'Undo',
              onPressed: () {
                actions.restoreMeal(existing);
              },
            ),
          ),
        );
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  String? _validateLabel(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Enter a meal name.';
    }
    return null;
  }

  String? _validateCalories(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return 'Enter calories.';
    }
    final parsed = int.tryParse(trimmed);
    if (parsed == null || parsed < 0) {
      return 'Enter a valid number (0 or more).';
    }
    return null;
  }

  String? _validateProtein(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return null;
    final parsed = int.tryParse(trimmed);
    if (parsed == null || parsed < 0) {
      return 'Enter a valid number (0 or more).';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                _isEditing ? 'Edit Meal' : 'Log Meal',
                style: theme.textTheme.titleLarge,
              ),
              const SizedBox(height: 16),
              TextFormField(
                key: const Key('meal_sheet_label_field'),
                controller: _labelController,
                autofocus: !_isEditing,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Meal name',
                  hintText: 'e.g. Chicken & rice bowl',
                ),
                validator: _validateLabel,
              ),
              const SizedBox(height: 14),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(
                    child: TextFormField(
                      key: const Key('meal_sheet_calories_field'),
                      controller: _caloriesController,
                      keyboardType: TextInputType.number,
                      inputFormatters: <TextInputFormatter>[
                        FilteringTextInputFormatter.digitsOnly,
                      ],
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'Calories',
                        suffixText: 'kcal',
                      ),
                      validator: _validateCalories,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      key: const Key('meal_sheet_protein_field'),
                      controller: _proteinController,
                      keyboardType: TextInputType.number,
                      inputFormatters: <TextInputFormatter>[
                        FilteringTextInputFormatter.digitsOnly,
                      ],
                      textInputAction: TextInputAction.done,
                      decoration: const InputDecoration(
                        labelText: 'Protein',
                        hintText: '0',
                        suffixText: 'g',
                      ),
                      validator: _validateProtein,
                      onFieldSubmitted: (_) => _save(),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              FilledButton(
                key: const Key('meal_sheet_save_button'),
                onPressed: _isSaving ? null : _save,
                child: _isSaving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(_isEditing ? 'Save Changes' : 'Save'),
              ),
              if (_isEditing) ...<Widget>[
                const SizedBox(height: 8),
                TextButton.icon(
                  key: const Key('meal_sheet_delete_button'),
                  onPressed: _isSaving ? null : _delete,
                  style: TextButton.styleFrom(
                    foregroundColor: theme.colorScheme.error,
                  ),
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Delete Meal'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
