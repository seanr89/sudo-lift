import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sudo_lift/app.dart';
import 'package:sudo_lift/core/database/app_database.dart';
import 'package:sudo_lift/core/platform/rest_notification_service.dart';
import 'package:sudo_lift/core/platform/wakelock_service.dart';
import 'package:sudo_lift/core/providers/core_providers.dart';

void main() {
  testWidgets('SudoLiftApp redirects new users to onboarding', (
    WidgetTester tester,
  ) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          catalogSyncProvider.overrideWith((Ref ref) async {}),
          restNotificationServiceProvider.overrideWithValue(
            const NoOpRestNotificationService(),
          ),
          wakelockServiceProvider.overrideWithValue(
            const NoOpWakelockService(),
          ),
        ],
        child: const SudoLiftApp(),
      ),
    );

    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      if (find.text('Setup Sudo Lift').evaluate().isNotEmpty) break;
    }

    expect(find.text('Setup Sudo Lift'), findsOneWidget);

    // Unmount ProviderScope and flush Drift's zero-duration stream close timer.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
  });
}
