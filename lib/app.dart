import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/domain/models/enums.dart';
import 'core/providers/core_providers.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';

/// Root widget for Sudo Lift wiring Material 3 dynamic theming, startup
/// catalog sync, and `go_router` navigation.
class SudoLiftApp extends ConsumerWidget {
  const SudoLiftApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalogSync = ref.watch(catalogSyncProvider);
    final profileAsync = ref.watch(activeProfileProvider);
    final profileExists = ref.watch(profileExistsProvider);
    final router = ref.watch(appRouterProvider);

    final themeMode = resolveThemeMode(
      profileAsync.value?.themeMode ?? AppThemeMode.system,
    );

    return DynamicColorBuilder(
      builder: (ColorScheme? lightDynamic, ColorScheme? darkDynamic) {
        final lightTheme = AppTheme.light(dynamicScheme: lightDynamic);
        final darkTheme = AppTheme.dark(dynamicScheme: darkDynamic);

        if (catalogSync.hasError || profileExists.hasError) {
          final errorMessage = catalogSync.hasError
              ? catalogSync.error.toString()
              : profileExists.error.toString();
          return MaterialApp(
            title: 'Sudo Lift',
            debugShowCheckedModeBanner: false,
            theme: lightTheme,
            darkTheme: darkTheme,
            themeMode: themeMode,
            home: _StartupErrorScreen(
              message: errorMessage,
              onRetry: () {
                if (catalogSync.hasError) {
                  ref.invalidate(catalogSyncProvider);
                }
                if (profileExists.hasError) {
                  ref.invalidate(activeProfileProvider);
                }
              },
            ),
          );
        }

        final isInitializing =
            (catalogSync.isLoading && !catalogSync.hasValue) ||
                (profileExists.isLoading && !profileExists.hasValue);

        if (isInitializing) {
          return MaterialApp(
            title: 'Sudo Lift',
            debugShowCheckedModeBanner: false,
            theme: lightTheme,
            darkTheme: darkTheme,
            themeMode: themeMode,
            home: const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            ),
          );
        }

        return MaterialApp.router(
          title: 'Sudo Lift',
          debugShowCheckedModeBanner: false,
          theme: lightTheme,
          darkTheme: darkTheme,
          themeMode: themeMode,
          routerConfig: router,
        );
      },
    );
  }
}

class _StartupErrorScreen extends StatelessWidget {
  const _StartupErrorScreen({
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(
                  Icons.error_outline,
                  size: 48,
                  color: theme.colorScheme.error,
                ),
                const SizedBox(height: 16),
                Text(
                  'Unable to start Sudo Lift',
                  style: theme.textTheme.titleLarge,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  message,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: onRetry,
                  child: const Text('Retry'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
