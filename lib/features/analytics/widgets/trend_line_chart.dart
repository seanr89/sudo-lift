import 'dart:math' as math;

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

/// A single chronological point rendered by [TrendLineChart].
typedef TrendPoint = ({DateTime date, double value});

/// Lightweight `CustomPaint` trend line chart styled like `WeightHistoryCard`.
///
/// Renders an empty state when fewer than 2 points are available.
class TrendLineChart extends StatelessWidget {
  const TrendLineChart({
    super.key,
    required this.points,
    required this.valueFormatter,
    required this.lineColor,
    this.emptyMessage = 'Log at least 2 sessions to view a trend chart.',
    this.height = 180,
  });

  final List<TrendPoint> points;
  final String Function(double value) valueFormatter;
  final Color lineColor;
  final String emptyMessage;
  final double height;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    if (points.length < 2) {
      return Container(
        key: const Key('trend_line_chart_empty'),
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
              Icons.show_chart,
              size: 32,
              color: colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 8),
            Text(
              emptyMessage,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      );
    }

    final values = points.map((TrendPoint p) => p.value).toList(growable: false);
    final minVal = values.reduce(math.min);
    final maxVal = values.reduce(math.max);
    final delta = values.last - values.first;
    final dateFormat = DateFormat('MMM d');

    final String deltaText;
    if (delta.abs() < 0.05) {
      deltaText = 'Flat';
    } else {
      final sign = delta > 0 ? '+' : '-';
      deltaText = '$sign${valueFormatter(delta.abs())}';
    }

    final deltaBg = delta > 0.05
        ? lineColor.withValues(alpha: 0.14)
        : colorScheme.surfaceContainerHighest;
    final deltaFg = delta > 0.05 ? lineColor : colorScheme.onSurfaceVariant;

    return Container(
      key: const Key('trend_line_chart_populated'),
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
            children: <Widget>[
              Expanded(
                child: Text(
                  '${valueFormatter(values.first)} → '
                  '${valueFormatter(values.last)}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: deltaBg,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  deltaText,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: deltaFg,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Expanded(
            child: Row(
              children: <Widget>[
                Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: <Widget>[
                    Text(
                      valueFormatter(maxVal),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        fontSize: 10,
                      ),
                    ),
                    Text(
                      valueFormatter(minVal),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: CustomPaint(
                    painter: _TrendLinePainter(
                      values: values,
                      minVal: minVal,
                      maxVal: maxVal,
                      lineColor: lineColor,
                      fillColor: lineColor.withValues(alpha: 0.14),
                      gridColor: colorScheme.outlineVariant,
                    ),
                    child: const SizedBox.expand(),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              Text(
                dateFormat.format(points.first.date),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  fontSize: 10,
                ),
              ),
              Text(
                dateFormat.format(points.last.date),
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

class _TrendLinePainter extends CustomPainter {
  const _TrendLinePainter({
    required this.values,
    required this.minVal,
    required this.maxVal,
    required this.lineColor,
    required this.fillColor,
    required this.gridColor,
  });

  final List<double> values;
  final double minVal;
  final double maxVal;
  final Color lineColor;
  final Color fillColor;
  final Color gridColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2 || size.width <= 0 || size.height <= 0) return;

    const padX = 5.0;
    const padY = 6.0;
    final usableWidth = math.max(1.0, size.width - padX * 2);
    final usableHeight = math.max(1.0, size.height - padY * 2);
    final range = maxVal - minVal;

    // Subtle horizontal gridlines at top, middle, and bottom.
    final gridPaint = Paint()
      ..color = gridColor.withValues(alpha: 0.45)
      ..strokeWidth = 1;
    for (final fraction in const <double>[0.0, 0.5, 1.0]) {
      final y = padY + fraction * usableHeight;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    Offset pointFor(int index) {
      final x = padX + (index / (values.length - 1)) * usableWidth;
      final normalizedY =
          range <= 0.001 ? 0.5 : (values[index] - minVal) / range;
      final y = padY + (1.0 - normalizedY) * usableHeight;
      return Offset(x, y);
    }

    final points = List<Offset>.generate(values.length, pointFor);
    final linePath = Path()..moveTo(points.first.dx, points.first.dy);
    for (var i = 1; i < points.length; i++) {
      linePath.lineTo(points[i].dx, points[i].dy);
    }

    final fillPath = Path.from(linePath)
      ..lineTo(points.last.dx, size.height - padY)
      ..lineTo(points.first.dx, size.height - padY)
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

    final dotPaint = Paint()..color = lineColor;
    for (var i = 0; i < points.length - 1; i++) {
      canvas.drawCircle(points[i], 3, dotPaint);
    }
    canvas.drawCircle(points.last, 4.5, dotPaint);
  }

  @override
  bool shouldRepaint(covariant _TrendLinePainter oldDelegate) {
    return oldDelegate.minVal != minVal ||
        oldDelegate.maxVal != maxVal ||
        oldDelegate.lineColor != lineColor ||
        oldDelegate.gridColor != gridColor ||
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
