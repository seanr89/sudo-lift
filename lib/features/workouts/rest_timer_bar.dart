import 'package:material_ui/material_ui.dart';

/// Sticky bottom rest-timer bar with formatted `MM:SS` countdown, progress bar,
/// and gym-friendly 48dp touch targets for `-15s`, `+15s`, and `Skip`.
class RestTimerBar extends StatelessWidget {
  const RestTimerBar({
    super.key,
    required this.remainingSeconds,
    required this.progress,
    required this.onAdjust,
    required this.onSkip,
  });

  final int remainingSeconds;
  final double progress;
  final ValueChanged<Duration> onAdjust;
  final VoidCallback onSkip;

  static String formatCountdown(int totalSeconds) {
    final clamped = totalSeconds < 0 ? 0 : totalSeconds;
    final minutes = clamped ~/ 60;
    final seconds = clamped % 60;
    final mm = minutes.toString().padLeft(2, '0');
    final ss = seconds.toString().padLeft(2, '0');
    return '$mm:$ss';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final formatted = formatCountdown(remainingSeconds);

    return Material(
      color: colorScheme.surfaceContainerHigh,
      elevation: 8,
      shadowColor: colorScheme.shadow.withValues(alpha: 0.25),
      child: SafeArea(
        top: false,
        child: Container(
          decoration: BoxDecoration(
            border: Border(
              top: BorderSide(color: colorScheme.outlineVariant),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              LinearProgressIndicator(
                key: const Key('rest_timer_progress'),
                value: progress.clamp(0.0, 1.0),
                minHeight: 4,
                backgroundColor: colorScheme.surfaceContainerHighest,
                color: colorScheme.primary,
                borderRadius: BorderRadius.zero,
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: Row(
                  children: <Widget>[
                    Icon(
                      Icons.timer_outlined,
                      color: colorScheme.primary,
                      size: 22,
                    ),
                    const SizedBox(width: 8),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          'REST',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                            letterSpacing: 0.8,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          formatted,
                          key: const Key('rest_timer_countdown'),
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                            fontFeatures: const <FontFeature>[
                              FontFeature.tabularFigures(),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const Spacer(),
                    OutlinedButton(
                      key: const Key('rest_timer_minus_15'),
                      onPressed: () => onAdjust(const Duration(seconds: -15)),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(56, 48),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                      child: const Text('-15s'),
                    ),
                    const SizedBox(width: 6),
                    OutlinedButton(
                      key: const Key('rest_timer_plus_15'),
                      onPressed: () => onAdjust(const Duration(seconds: 15)),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(56, 48),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                      child: const Text('+15s'),
                    ),
                    const SizedBox(width: 6),
                    FilledButton.tonal(
                      key: const Key('rest_timer_skip'),
                      onPressed: onSkip,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(60, 48),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                      ),
                      child: const Text('Skip'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
