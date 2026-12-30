import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:timezone/data/latest.dart' as tz_data;

import 'app.dart';
import 'core/platform/rest_notification_service.dart';
import 'core/providers/core_providers.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  tz_data.initializeTimeZones();

  final RestNotificationService notificationService =
      createRestNotificationService();
  unawaited(
    notificationService.initialize().catchError((Object error, StackTrace st) {
      debugPrint('Failed to initialize rest notifications: $error\n$st');
    }),
  );

  runApp(
    ProviderScope(
      overrides: [
        restNotificationServiceProvider.overrideWithValue(notificationService),
      ],
      child: const SudoLiftApp(),
    ),
  );
}
