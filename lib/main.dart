import 'dart:async';
import 'dart:ui' show PlatformDispatcher, PluginUtilities;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import 'app/app_container.dart';
import 'app/app_store.dart';
import 'app/root_tab_view.dart';
import 'core/core.dart';
import 'domain/domain.dart';
import 'ui/core/ui_core.dart';

int? _resolveBackgroundCallbackHandle() =>
    PluginUtilities.getCallbackHandle(backgroundRefreshEntrypoint)?.toRawHandle();

/// Native background isolate entrypoint invoked by Android WorkManager / iOS BGAppRefreshTask.
@pragma('vm:entry-point')
Future<void> backgroundRefreshEntrypoint() async {
  WidgetsFlutterBinding.ensureInitialized();
  ZurichTime.ensureInitialized();
  final container = AppContainer(
    backgroundCallbackHandleResolver: _resolveBackgroundCallbackHandle,
  );
  try {
    await container.backgroundRefreshManager.performBackgroundRefresh();
  } catch (_) {
    // Background workers must not crash on transient sync failures.
  } finally {
    container.dispose();
    try {
      await const MethodChannel('ch.bbcag.student/bg_callback')
          .invokeMethod<void>('backgroundRefreshComplete');
    } catch (_) {}
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  FlutterError.onError = (details) {
    if (kDebugMode) {
      FlutterError.presentError(details);
    }
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    if (kDebugMode) {
      debugPrint('Uncaught platform error: $error\n$stack');
    }
    return true;
  };
  ZurichTime.ensureInitialized();
  await Future.wait([
    initializeDateFormatting('de_CH'),
    initializeDateFormatting('en_GB'),
  ]);
  runApp(const BbcStudentApp());
}

/// Root Flutter application bootstrapping [AppStore], lifecycle listeners, theme, and locale.
class BbcStudentApp extends StatefulWidget {
  const BbcStudentApp({
    super.key,
    this.store,
  });

  final AppStore? store;

  @override
  State<BbcStudentApp> createState() => _BbcStudentAppState();
}

class _BbcStudentAppState extends State<BbcStudentApp> {
  late final AppStore _store;
  late final bool _ownsStore;
  late final AppLifecycleListener _lifecycleListener;

  @override
  void initState() {
    super.initState();
    ZurichTime.ensureInitialized();
    _ownsStore = widget.store == null;
    _store = widget.store ??
        AppStore(
          container: AppContainer(
            backgroundCallbackHandleResolver: _resolveBackgroundCallbackHandle,
          ),
        );
    unawaited(_store.bootstrap());

    _lifecycleListener = AppLifecycleListener(
      onResume: () => unawaited(_store.handleAppBecameActive()),
      onPause: () => unawaited(_store.scheduleBackgroundRefreshIfNeeded()),
    );
  }

  @override
  void dispose() {
    _lifecycleListener.dispose();
    if (_ownsStore) {
      _store.dispose();
    }
    super.dispose();
  }

  ThemeMode _themeModeFor(AppearancePreference pref) {
    switch (pref) {
      case AppearancePreference.system:
        return ThemeMode.system;
      case AppearancePreference.light:
        return ThemeMode.light;
      case AppearancePreference.dark:
        return ThemeMode.dark;
    }
  }

  Locale _localeFor(AppLanguage lang) {
    switch (lang) {
      case AppLanguage.german:
        return const Locale('de', 'CH');
      case AppLanguage.english:
        return const Locale('en', 'GB');
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _store,
      builder: (context, _) {
        final surface = (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS)
            ? AppSurfaceStyle.liquidGlass
            : AppSurfaceStyle.material;
        return MaterialApp(
          title: 'BbcStudent',
          debugShowCheckedModeBanner: false,
          theme: BbcTheme.light(surfaceStyle: surface),
          darkTheme: BbcTheme.dark(surfaceStyle: surface),
          themeMode: _themeModeFor(_store.preferences.appearance),
          locale: _localeFor(_store.preferences.language),
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          supportedLocales: const [
            Locale('de', 'CH'),
            Locale('de'),
            Locale('en', 'GB'),
            Locale('en'),
          ],
          home: RootTabView(store: _store),
        );
      },
    );
  }
}
