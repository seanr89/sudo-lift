import 'package:flutter/foundation.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

/// Platform adapter for keeping the screen awake during active workouts.
abstract interface class WakelockService {
  /// Enables screen wakelock.
  Future<void> enable();

  /// Disables screen wakelock.
  Future<void> disable();

  /// Enables or disables screen wakelock based on [enabled].
  Future<void> setEnabled(bool enabled);
}

/// Platform implementation delegating to [WakelockPlus] with safe error
/// handling so wakelock failures never disrupt a workout.
final class PlatformWakelockService implements WakelockService {
  const PlatformWakelockService();

  @override
  Future<void> enable() async {
    try {
      await WakelockPlus.enable();
    } catch (error) {
      debugPrint('WakelockService.enable failed: $error');
    }
  }

  @override
  Future<void> disable() async {
    try {
      await WakelockPlus.disable();
    } catch (error) {
      debugPrint('WakelockService.disable failed: $error');
    }
  }

  @override
  Future<void> setEnabled(bool enabled) async {
    try {
      await WakelockPlus.toggle(enable: enabled);
    } catch (error) {
      debugPrint('WakelockService.setEnabled($enabled) failed: $error');
    }
  }
}

/// No-op implementation for Web and automated tests.
final class NoOpWakelockService implements WakelockService {
  const NoOpWakelockService();

  @override
  Future<void> enable() async {}

  @override
  Future<void> disable() async {}

  @override
  Future<void> setEnabled(bool enabled) async {}
}

/// Creates the appropriate [WakelockService] for the current runtime.
WakelockService createWakelockService() {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
    return const NoOpWakelockService();
  }
  return const PlatformWakelockService();
}
