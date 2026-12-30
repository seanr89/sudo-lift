import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

/// Notification channel and ID constants for Android rest-timer alerts.
const String kRestTimerChannelId = 'rest_timer_channel';
const String kRestTimerChannelName = 'Rest Timer';
const String kRestTimerChannelDescription =
    'Alerts when your workout rest timer finishes.';
const int kRestTimerNotificationId = 1001;

/// Platform adapter for scheduling and cancelling rest-timer notifications.
abstract interface class RestNotificationService {
  /// Initializes notification channels and timezone data.
  Future<void> initialize();

  /// Requests notification permission lazily when starting a workout.
  ///
  /// Returns `true` if notifications are enabled/granted, `false` otherwise.
  Future<bool> requestPermissionIfNeeded();

  /// Schedules a rest-finished notification for [endTime].
  Future<void> scheduleRestFinished({
    required int sessionId,
    required DateTime endTime,
    String? title,
    String? body,
  });

  /// Cancels any pending rest-timer notification.
  Future<void> cancelRestNotification();
}

/// Android implementation backed by `flutter_local_notifications` v23 and
/// `timezone`.
///
/// Uses `AndroidScheduleMode.exactAllowWhileIdle` only when exact alarms are
/// permitted, falling back cleanly to `AndroidScheduleMode.inexactAllowWhileIdle`
/// without redirecting users to system Settings.
final class AndroidRestNotificationService implements RestNotificationService {
  AndroidRestNotificationService({FlutterLocalNotificationsPlugin? plugin})
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  bool _initialized = false;
  bool _permissionRequested = false;

  static const AndroidNotificationChannel _channel = AndroidNotificationChannel(
    kRestTimerChannelId,
    kRestTimerChannelName,
    description: kRestTimerChannelDescription,
    importance: Importance.high,
    playSound: true,
    enableVibration: true,
  );

  static const NotificationDetails _notificationDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      kRestTimerChannelId,
      kRestTimerChannelName,
      channelDescription: kRestTimerChannelDescription,
      importance: Importance.high,
      priority: Priority.high,
      playSound: true,
      enableVibration: true,
      category: AndroidNotificationCategory.alarm,
      visibility: NotificationVisibility.public,
      autoCancel: true,
    ),
  );

  @override
  Future<void> initialize() async {
    if (_initialized) return;
    try {
      tz_data.initializeTimeZones();

      const InitializationSettings settings = InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      );
      await _plugin.initialize(settings: settings);

      final AndroidFlutterLocalNotificationsPlugin? androidPlugin = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      await androidPlugin?.createNotificationChannel(_channel);
      _initialized = true;
    } catch (error, stackTrace) {
      debugPrint(
        'RestNotificationService.initialize failed: $error\n$stackTrace',
      );
    }
  }

  @override
  Future<bool> requestPermissionIfNeeded() async {
    await initialize();
    if (!_initialized) return false;

    try {
      final AndroidFlutterLocalNotificationsPlugin? androidPlugin = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      if (androidPlugin == null) return false;

      final bool? alreadyEnabled = await androidPlugin
          .areNotificationsEnabled();
      if (alreadyEnabled == true) {
        return true;
      }

      if (_permissionRequested) {
        return false;
      }

      _permissionRequested = true;
      final bool? granted = await androidPlugin
          .requestNotificationsPermission();
      return granted ?? false;
    } catch (error, stackTrace) {
      debugPrint(
        'RestNotificationService.requestPermissionIfNeeded failed: '
        '$error\n$stackTrace',
      );
      return false;
    }
  }

  @override
  Future<void> scheduleRestFinished({
    required int sessionId,
    required DateTime endTime,
    String? title,
    String? body,
  }) async {
    if (!endTime.isAfter(DateTime.now())) {
      await cancelRestNotification();
      return;
    }

    await initialize();
    if (!_initialized) return;

    await cancelRestNotification();

    final tz.TZDateTime scheduledDate = tz.TZDateTime.fromMillisecondsSinceEpoch(
      tz.UTC,
      endTime.millisecondsSinceEpoch,
    );
    final String resolvedTitle = title ?? 'Rest Finished';
    final String resolvedBody = body ?? 'Time for your next set.';
    final String payload = 'workout:$sessionId';

    final AndroidFlutterLocalNotificationsPlugin? androidPlugin = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();

    bool canUseExact = false;
    try {
      canUseExact = await androidPlugin?.canScheduleExactNotifications() ?? false;
    } catch (error) {
      debugPrint('canScheduleExactNotifications check failed: $error');
    }

    if (canUseExact) {
      try {
        await _plugin.zonedSchedule(
          id: kRestTimerNotificationId,
          title: resolvedTitle,
          body: resolvedBody,
          scheduledDate: scheduledDate,
          notificationDetails: _notificationDetails,
          androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
          payload: payload,
        );
        return;
      } catch (error) {
        debugPrint(
          'Exact rest notification failed, falling back to inexact: $error',
        );
      }
    }

    try {
      await _plugin.zonedSchedule(
        id: kRestTimerNotificationId,
        title: resolvedTitle,
        body: resolvedBody,
        scheduledDate: scheduledDate,
        notificationDetails: _notificationDetails,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        payload: payload,
      );
    } catch (error, stackTrace) {
      debugPrint(
        'RestNotificationService.scheduleRestFinished failed: '
        '$error\n$stackTrace',
      );
    }
  }

  @override
  Future<void> cancelRestNotification() async {
    if (!_initialized) return;
    try {
      await _plugin.cancel(id: kRestTimerNotificationId);
    } catch (error, stackTrace) {
      debugPrint(
        'RestNotificationService.cancelRestNotification failed: '
        '$error\n$stackTrace',
      );
    }
  }
}

/// No-op implementation for Web, non-Android platforms, and automated tests.
final class NoOpRestNotificationService implements RestNotificationService {
  const NoOpRestNotificationService();

  @override
  Future<void> initialize() async {}

  @override
  Future<bool> requestPermissionIfNeeded() async => false;

  @override
  Future<void> scheduleRestFinished({
    required int sessionId,
    required DateTime endTime,
    String? title,
    String? body,
  }) async {}

  @override
  Future<void> cancelRestNotification() async {}
}

/// Creates the appropriate [RestNotificationService] for the current runtime.
RestNotificationService createRestNotificationService() {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
    return const NoOpRestNotificationService();
  }
  return AndroidRestNotificationService();
}
