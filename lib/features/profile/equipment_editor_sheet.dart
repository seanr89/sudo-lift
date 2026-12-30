import 'package:material_ui/material_ui.dart';

import '../../core/domain/models/enums.dart';

/// Opens a modal bottom sheet to edit the equipment checklist for [environment].
///
/// Returns the updated equipment list when saved, or `null` if dismissed.
/// [EquipmentTag.bodyweight] is always checked and locked because it serves as
/// the guaranteed fallback for every movement pattern.
Future<List<EquipmentTag>?> showEquipmentEditorSheet(
  BuildContext context, {
  required TrainingEnvironment environment,
  required List<EquipmentTag> initialSelection,
}) {
  return showModalBottomSheet<List<EquipmentTag>>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (BuildContext sheetContext) {
      return _EquipmentEditorSheet(
        environment: environment,
        initialSelection: initialSelection,
      );
    },
  );
}

class _EquipmentEditorSheet extends StatefulWidget {
  const _EquipmentEditorSheet({
    required this.environment,
    required this.initialSelection,
  });

  final TrainingEnvironment environment;
  final List<EquipmentTag> initialSelection;

  @override
  State<_EquipmentEditorSheet> createState() => _EquipmentEditorSheetState();
}

class _EquipmentEditorSheetState extends State<_EquipmentEditorSheet> {
  late Set<EquipmentTag> _selected;

  @override
  void initState() {
    super.initState();
    _selected = <EquipmentTag>{
      EquipmentTag.bodyweight,
      ...widget.initialSelection,
    };
  }

  void _toggle(EquipmentTag tag) {
    if (tag == EquipmentTag.bodyweight) return;
    setState(() {
      if (!_selected.remove(tag)) {
        _selected.add(tag);
      }
    });
  }

  void _save() {
    final ordered = EquipmentTag.values
        .where((EquipmentTag tag) => _selected.contains(tag))
        .toList(growable: false);
    Navigator.of(context).pop(ordered);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final maxHeight = MediaQuery.sizeOf(context).height * 0.8;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        '${widget.environment.label} Equipment',
                        style: theme.textTheme.titleLarge,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Used when generating plans or switching locations.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          ),
          const Divider(),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.symmetric(vertical: 8),
              children: EquipmentTag.values.map((EquipmentTag tag) {
                final isBodyweight = tag == EquipmentTag.bodyweight;
                final isChecked = isBodyweight || _selected.contains(tag);
                return CheckboxListTile(
                  key: Key('equipment_sheet_tile_${tag.dbValue}'),
                  value: isChecked,
                  onChanged: isBodyweight ? null : (_) => _toggle(tag),
                  title: Text(tag.label),
                  subtitle: isBodyweight
                      ? const Text(
                          'Always available as a guaranteed fallback',
                        )
                      : null,
                  controlAffinity: ListTileControlAffinity.leading,
                );
              }).toList(growable: false),
            ),
          ),
          const Divider(),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    key: const Key('equipment_sheet_save_button'),
                    onPressed: _save,
                    child: const Text('Save'),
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
