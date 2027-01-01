import 'dart:math' as math;

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/domain/models/enums.dart';
import '../../../core/domain/unit_converter.dart';
import '../../../core/domain/workout_metrics.dart';

/// Lightweight `CustomPaint` vertical bar chart for weekly training volume.
class WeeklyVolumeChart extends StatelessWidget {
  const WeeklyVolumeChart({
    super.key,
    required this.weeks,
    required this.unitSystem,
    this.height = 180,
  });

  final List<WeeklyVolumePoint> weeks;
  final UnitSystem unitSystem;
  final double height;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final activeWeeks =
        weeks.where((WeeklyVolumePoint w) => w.totalVolumeKg > 0).length;

    if (activeWeeks < 2) {
      return Container(
        key: const Key('weekly_volume_chart_empty'),
        height: height,
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Icon(
              Icons.bar_chart,
              size: 32,
              color: colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 8),
            Text(
              'Complete workouts in at least 2 weeks to view your weekly '
              'volume trend.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      );
    }

    final maxVolumeKg = weeks
        .map((WeeklyVolumePoint w) => w.totalVolumeKg)
        .reduce(math.max);
    final dateFormat = DateFormat('MMM d');

    return Container(
      key: const Key('weekly_volume_chart_populated'),
      height: height,
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: <Widget>[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              Text(
                'Peak week',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              Text(
                UnitConverter.formatWeight(maxVolumeKg, unitSystem),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colorScheme.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Expanded(
            child: CustomPaint(
              painter: _WeeklyVolumeBarPainter(
                volumes: weeks
                    .map((WeeklyVolumePoint w) => w.totalVolumeKg)
                    .toList(growable: false),
                maxVolume: maxVolumeKg,
                barColor: colorScheme.primary,
                currentWeekColor: colorScheme.primary,
                mutedBarColor: colorScheme.primary.withValues(alpha: 0.55),
                trackColor: colorScheme.outlineVariant.withValues(alpha: 0.35),
              ),
              child: const SizedBox.expand(),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              for (var i = 0; i < weeks.length; i++)
                if (i == 0 ||
                    i == weeks.length - 1 ||
                    (weeks.length >= 6 && i == weeks.length ~/ 2))
                  Text(
                    dateFormat.format(weeks[i].weekStart),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                      fontSize: 10,
                    ),
                  ),
            ],
          ),
        ],
      ),
    );
  }
}

class _WeeklyVolumeBarPainter extends CustomPainter {
  const _WeeklyVolumeBarPainter({
    required this.volumes,
    required this.maxVolume,
    required this.barColor,
    required this.currentWeekColor,
    required this.mutedBarColor,
    required this.trackColor,
  });

  final List<double> volumes;
  final double maxVolume;
  final Color barColor;
  final Color currentWeekColor;
  final Color mutedBarColor;
  final Color trackColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (volumes.isEmpty || size.width <= 0 || size.height <= 0) return;

    final count = volumes.length;
    final slotWidth = size.width / count;
    final barWidth = math.max(6.0, slotWidth * 0.58);
    final baselinePaint = Paint()
      ..color = trackColor
      ..strokeWidth = 1;

    canvas.drawLine(
      Offset(0, size.height),
      Offset(size.width, size.height),
      baselinePaint,
    );

    final safeMax = maxVolume <= 0 ? 1.0 : maxVolume;

    for (var i = 0; i < count; i++) {
      final left = i * slotWidth + (slotWidth - barWidth) / 2;
      final normalized = (volumes[i] / safeMax).clamp(0.0, 1.0);
      final barHeight = volumes[i] <= 0
          ? 2.0
          : math.max(6.0, normalized * (size.height - 6));
      final top = size.height - barHeight;

      final isCurrent = i == count - 1;
      final paint = Paint()
        ..color = volumes[i] <= 0
            ? trackColor
            : (isCurrent ? currentWeekColor : mutedBarColor);

      final rect = RRect.fromRectAndCorners(
        Rect.fromLTWH(left, top, barWidth, barHeight),
        topLeft: const Radius.circular(6),
        topRight: const Radius.circular(6),
      );
      canvas.drawRRect(rect, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _WeeklyVolumeBarPainter oldDelegate) {
    return oldDelegate.maxVolume != maxVolume ||
        oldDelegate.barColor != barColor ||
        oldDelegate.currentWeekColor != currentWeekColor ||
        oldDelegate.mutedBarColor != mutedBarColor ||
        oldDelegate.trackColor != trackColor ||
        oldDelegate.volumes.length != volumes.length ||
        !_listEquals(oldDelegate.volumes, volumes);
  }

  bool _listEquals(List<double> a, List<double> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
