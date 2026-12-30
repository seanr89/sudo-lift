import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/nutrition/calorie_calculator.dart';
import '../domain/unit_converter.dart';
import '../providers/core_providers.dart';

/// Placeholder `/today` tab screen for Phase 3 until Wave 4 replaces it.
class TodayPlaceholderScreen extends ConsumerWidget {
  const TodayPlaceholderScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(activeProfileProvider).value;
    final theme = Theme.of(context);
    final targets = profile == null
        ? null
        : CalorieCalculator.calculate(
            age: profile.age,
            sex: profile.sex,
            heightCm: profile.heightCm,
            weightKg: profile.weightKg,
            activityLevel: profile.activityLevel,
            goal: profile.goal,
          );

    return Scaffold(
      appBar: AppBar(title: const Text('Today')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text('Today', style: theme.textTheme.headlineSmall),
                  const SizedBox(height: 8),
                  if (profile != null && targets != null) ...<Widget>[
                    Text(
                      'Goal: ${profile.goal.label} • '
                      '${profile.daysPerWeek} days/week • '
                      '${profile.activeEnvironment.label}',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Weight: '
                      '${UnitConverter.formatWeight(profile.weightKg, profile.unitSystem)}',
                      style: theme.textTheme.bodyLarge,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Daily target: ${targets.targetCalories} kcal • '
                      '${targets.proteinG}g protein',
                      style: theme.textTheme.bodyLarge,
                    ),
                  ] else
                    Text(
                      'Ready to train.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Placeholder `/plan` tab screen for Phase 3 until Wave 4 replaces it.
class PlanPlaceholderScreen extends StatelessWidget {
  const PlanPlaceholderScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Plan')),
      body: const Center(child: Text('Plan')),
    );
  }
}

/// Placeholder `/calories` tab screen for Phase 3 until Wave 4 replaces it.
class CaloriesPlaceholderScreen extends StatelessWidget {
  const CaloriesPlaceholderScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Calories')),
      body: const Center(child: Text('Calories')),
    );
  }
}

/// Placeholder `/profile` tab screen for Phase 3 until Wave 4 replaces it.
class ProfilePlaceholderScreen extends StatelessWidget {
  const ProfilePlaceholderScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: const Center(child: Text('Profile')),
    );
  }
}

/// Placeholder `/today/history/:sessionId` screen until Wave 4 replaces it.
class SessionDetailPlaceholderScreen extends StatelessWidget {
  const SessionDetailPlaceholderScreen({
    required this.sessionId,
    super.key,
  });

  final int sessionId;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Session #$sessionId')),
      body: Center(child: Text('Workout history detail #$sessionId')),
    );
  }
}

/// Placeholder full-screen `/workout/:sessionId` route until Wave 4 replaces it.
class WorkoutPlaceholderScreen extends StatelessWidget {
  const WorkoutPlaceholderScreen({
    required this.sessionId,
    super.key,
  });

  final int sessionId;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Active Workout #$sessionId')),
      body: Center(child: Text('Active workout #$sessionId')),
    );
  }
}
