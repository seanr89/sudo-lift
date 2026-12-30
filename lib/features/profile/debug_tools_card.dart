import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'profile_providers.dart';

/// Debug-only utility card exposing **Seed Demo Data** and **Reset Database**.
///
/// Hidden automatically in release/profile builds unless [forceShow] is set
/// to `true` (useful in tests).
class DebugToolsCard extends ConsumerWidget {
  const DebugToolsCard({
    super.key,
    this.forceShow = false,
  });

  final bool forceShow;

  Future<void> _seedDemo(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      await ref.read(profileControllerProvider.notifier).seedDemoData();
      messenger?.showSnackBar(
        const SnackBar(content: Text('Demo data seeded')),
      );
    } catch (error) {
      messenger?.showSnackBar(
        SnackBar(content: Text('Failed to seed demo data: $error')),
      );
    }
  }

  Future<void> _confirmReset(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text('Reset Database?'),
          content: const Text(
            'This will permanently delete your profile, workout plans, logged '
            'sessions, weight history, and calorie entries. You will be '
            'returned to onboarding.',
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              key: const Key('debug_reset_confirm_button'),
              style: FilledButton.styleFrom(
                backgroundColor: Theme.of(dialogContext).colorScheme.error,
                foregroundColor: Theme.of(dialogContext).colorScheme.onError,
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Reset Database'),
            ),
          ],
        );
      },
    );

    if (confirmed != true) return;
    try {
      await ref.read(profileControllerProvider.notifier).resetDatabase();
      messenger?.showSnackBar(
        const SnackBar(content: Text('Database reset')),
      );
    } catch (error) {
      messenger?.showSnackBar(
        SnackBar(content: Text('Failed to reset database: $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!kDebugMode && !forceShow) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final controllerState = ref.watch(profileControllerProvider);

    return Card(
      color: theme.colorScheme.errorContainer.withValues(alpha: 0.25),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(
                  Icons.bug_report_outlined,
                  color: theme.colorScheme.error,
                ),
                const SizedBox(width: 8),
                Text(
                  'Debug Tools',
                  style: theme.textTheme.titleMedium,
                ),
                const Spacer(),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.errorContainer,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'kDebugMode',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onErrorContainer,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Populate sample history for quick testing or wipe all user '
              'tables back to onboarding.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: <Widget>[
                Expanded(
                  child: OutlinedButton.icon(
                    key: const Key('debug_seed_demo_button'),
                    onPressed: controllerState.isBusy
                        ? null
                        : () => _seedDemo(context, ref),
                    icon: controllerState.isSeeding
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.auto_awesome_outlined),
                    label: const Text('Seed Demo Data'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton.icon(
                    key: const Key('debug_reset_db_button'),
                    style: FilledButton.styleFrom(
                      backgroundColor: theme.colorScheme.error,
                      foregroundColor: theme.colorScheme.onError,
                    ),
                    onPressed: controllerState.isBusy
                        ? null
                        : () => _confirmReset(context, ref),
                    icon: controllerState.isResetting
                        ? SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: theme.colorScheme.onError,
                            ),
                          )
                        : const Icon(Icons.delete_forever_outlined),
                    label: const Text('Reset Database'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
