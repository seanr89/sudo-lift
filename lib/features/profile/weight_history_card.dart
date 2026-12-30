import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/database/app_database.dart';
import '../../core/domain/models/enums.dart';
import '../../core/domain/unit_converter.dart';
import 'profile_providers.dart';

/// Card displaying quick "+ Log Weight" entry, a lightweight sparkline trend,
/// and recent body-weight log entries with delete actions.
class WeightHistoryCard extends ConsumerStatefulWidget {
  const WeightHistoryCard({
    super.key,
    required this.unitSystem,
    required this.currentWeightKg,
  });

  final UnitSystem unitSystem;
  final double currentWeightKg;

  @override
  ConsumerState<WeightHistoryCard> createState() => _WeightHistoryCardState();
}

class _WeightHistoryCardState extends ConsumerState<WeightHistoryCard> {
  final TextEditingController _weightController = TextEditingController();
  final TextEditingController _noteController = TextEditingController();
  String? _errorText;

  @override
  void dispose() {
    _weightController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _submitWeight() async {
    final raw = _weightController.text;
    final parsedKg = UnitConverter.parseWeightToKg(raw, widget.unitSystem);
    if (parsedKg == null ||
        parsedKg < ProfileController.minWeightKg ||
        parsedKg > ProfileController.maxWeightKg) {
      setState(() {
        _errorText = widget.unitSystem == UnitSystem.metric
            ? 'Enter 30–300 kg.'
            : 'Enter 66–661 lbs.';
      });
      return;
    }

    setState(() => _errorText = null);

    try {
      await ref.read(profileControllerProvider.notifier).logWeight(
            weightKg: parsedKg,
            note: _noteController.text,
          );
      if (!mounted) return;
      _weightController.clear();
      _noteController.clear();
      FocusScope.of(context).unfocus();
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: Text(
            'Logged ${UnitConverter.formatWeight(parsedKg, widget.unitSystem)}',
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _errorText = 'Could not save weight: $error');
    }
  }

  Future<void> _deleteEntry(WeightLog log) async {
    await ref.read(profileControllerProvider.notifier).deleteWeightLog(log.id);
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      const SnackBar(content: Text('Weight entry deleted')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final logsAsync = ref.watch(weightLogsProvider);
    final isLogging = ref.watch(
      profileControllerProvider.select((s) => s.isLoggingWeight),
    );
    final unitLabel = widget.unitSystem == UnitSystem.metric ? 'kg' : 'lbs';

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(
                  Icons.monitor_weight_outlined,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Weight History',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                Text(
                  UnitConverter.formatWeight(
                    widget.currentWeightKg,
                    widget.unitSystem,
                  ),
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(
                  flex: 2,
                  child: TextField(
                    key: const Key('weight_log_value_field'),
                    controller: _weightController,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    textInputAction: TextInputAction.next,
                    decoration: InputDecoration(
                      labelText: 'Weight ($unitLabel)',
                      hintText: UnitConverter.formatWeight(
                        widget.currentWeightKg,
                        widget.unitSystem,
                        includeUnit: false,
                      ),
                      errorText: _errorText,
                    ),
                    onChanged: (_) {
                      if (_errorText != null) {
                        setState(() => _errorText = null);
                      }
                    },
                    onSubmitted: (_) => _submitWeight(),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 3,
                  child: TextField(
                    key: const Key('weight_log_note_field'),
                    controller: _noteController,
                    textInputAction: TextInputAction.done,
                    decoration: const InputDecoration(
                      labelText: 'Note (optional)',
                      hintText: 'Morning weigh-in',
                    ),
                    onSubmitted: (_) => _submitWeight(),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: FilledButton.tonalIcon(
                key: const Key('weight_log_submit_button'),
                onPressed: isLogging ? null : _submitWeight,
                icon: isLogging
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.add),
                label: const Text('+ Log Weight'),
              ),
            ),
            const SizedBox(height: 16),
            logsAsync.when(
              loading: () => const Center(
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: CircularProgressIndicator(),
                ),
              ),
              error: (Object error, _) => Text(
                'Unable to load weight history: $error',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
              data: (List<WeightLog> logs) {
                if (logs.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      'No weigh-ins logged yet. Add your first weight above '
                      'to track trends and update targets automatically.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  );
                }

                // Sparkline renders oldest -> newest left-to-right.
                final sparklineLogs = logs.take(14).toList().reversed.toList();
                final recentLogs = logs.take(7).toList(growable: false);
                final dateFormat = DateFormat('MMM d');

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    _WeightSparkline(
                      logs: sparklineLogs,
                      unitSystem: widget.unitSystem,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Recent Entries',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 4),
                    ...recentLogs.map((WeightLog log) {
                      final note = log.note?.trim();
                      final subtitleParts = <String>[
                        dateFormat.format(log.recordedAt),
                        if (note != null && note.isNotEmpty) note,
                      ];
                      return ListTile(
                        key: Key('weight_log_row_${log.id}'),
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          UnitConverter.formatWeight(
                            log.weightKg,
                            widget.unitSystem,
                          ),
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(subtitleParts.join(' · ')),
                        trailing: IconButton(
                          key: Key('weight_log_delete_${log.id}'),
                          tooltip: 'Delete entry',
                          icon: Icon(
                            Icons.delete_outline,
                            size: 20,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          onPressed: () => _deleteEntry(log),
                        ),
                      );
                    }),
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

class _WeightSparkline extends StatelessWidget {
  const _WeightSparkline({
    required this.logs,
    required this.unitSystem,
  });

  final List<WeightLog> logs;
  final UnitSystem unitSystem;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final values = logs
        .map((WeightLog l) => UnitConverter.kgToDisplayValue(l.weightKg, unitSystem))
        .toList(growable: false);
    final minVal = values.reduce(math.min);
    final maxVal = values.reduce(math.max);
    final delta = values.last - values.first;
    final unitSuffix = unitSystem == UnitSystem.metric ? 'kg' : 'lbs';
    final deltaText = delta.abs() < 0.05
        ? 'Flat'
        : '${delta > 0 ? '+' : ''}${delta.toStringAsFixed(1)} $unitSuffix';

    return Container(
      height: 88,
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: <Widget>[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              Text(
                '${UnitConverter.formatWeight(logs.first.weightKg, unitSystem)} → '
                '${UnitConverter.formatWeight(logs.last.weightKg, unitSystem)}',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              Text(
                logs.length == 1 ? '1 entry' : deltaText,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Expanded(
            child: CustomPaint(
              painter: _SparklinePainter(
                values: values,
                minVal: minVal,
                maxVal: maxVal,
                lineColor: theme.colorScheme.primary,
                fillColor: theme.colorScheme.primary.withValues(alpha: 0.14),
                dotColor: theme.colorScheme.primary,
              ),
              child: const SizedBox.expand(),
            ),
          ),
        ],
      ),
    );
  }
}

class _SparklinePainter extends CustomPainter {
  const _SparklinePainter({
    required this.values,
    required this.minVal,
    required this.maxVal,
    required this.lineColor,
    required this.fillColor,
    required this.dotColor,
  });

  final List<double> values;
  final double minVal;
  final double maxVal;
  final Color lineColor;
  final Color fillColor;
  final Color dotColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty || size.width <= 0 || size.height <= 0) return;

    const padX = 4.0;
    const padY = 6.0;
    final usableWidth = math.max(1.0, size.width - padX * 2);
    final usableHeight = math.max(1.0, size.height - padY * 2);
    final range = maxVal - minVal;

    Offset pointFor(int index) {
      final x = values.length == 1
          ? size.width / 2
          : padX + (index / (values.length - 1)) * usableWidth;
      final normalizedY = range <= 0.001 ? 0.5 : (values[index] - minVal) / range;
      final y = padY + (1.0 - normalizedY) * usableHeight;
      return Offset(x, y);
    }

    final points = List<Offset>.generate(values.length, pointFor);
    final dotPaint = Paint()..color = dotColor;

    if (points.length == 1) {
      canvas.drawCircle(points.first, 4, dotPaint);
      return;
    }

    final linePath = Path()..moveTo(points.first.dx, points.first.dy);
    for (var i = 1; i < points.length; i++) {
      linePath.lineTo(points[i].dx, points[i].dy);
    }

    final fillPath = Path.from(linePath)
      ..lineTo(points.last.dx, size.height)
      ..lineTo(points.first.dx, size.height)
      ..close();

    canvas.drawPath(fillPath, Paint()..color = fillColor);
    canvas.drawPath(
      linePath,
      Paint()
        ..color = lineColor
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke,
    );

    canvas.drawCircle(points.last, 4, dotPaint);
    for (var i = 0; i < points.length - 1; i++) {
      canvas.drawCircle(points[i], 2.5, dotPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _SparklinePainter oldDelegate) {
    return oldDelegate.minVal != minVal ||
        oldDelegate.maxVal != maxVal ||
        oldDelegate.lineColor != lineColor ||
        oldDelegate.values.length != values.length ||
        !_listEquals(oldDelegate.values, values);
  }

  bool _listEquals(List<double> a, List<double> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
