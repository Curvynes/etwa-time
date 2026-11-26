import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';

import '../core/core.dart';
import '../ui/core/ui_core.dart';
import '../ui/core/ui_sheets.dart';
import '../ui/features/calendar/calendar_view.dart';
import '../ui/features/courses/courses_list_view.dart';
import '../ui/features/dashboard/dashboard_view.dart';
import '../ui/features/grades/grades_view.dart';
import '../ui/features/onboarding/connection_setup_sheet.dart';
import '../ui/features/onboarding/onboarding_view.dart';
import '../ui/features/settings/settings_view.dart';
import '../ui/features/working_hours/working_hours_view.dart';
import 'app_store.dart';

/// Primary native 5-tab navigation shell (`Dashboard`, `Grades`, `Hours`, `Calendar`, `Courses`)
/// with serialized modal route listeners so AppStore sheets never collide on the Navigator.
class RootTabView extends StatefulWidget {
  const RootTabView({
    super.key,
    required this.store,
  });

  final AppStore store;

  @override
  State<RootTabView> createState() => _RootTabViewState();
}

class _RootTabViewState extends State<RootTabView> {
  Route<dynamic>? _onboardingRoute;
  Route<dynamic>? _settingsRoute;
  Route<dynamic>? _connectionRoute;
  Route<dynamic>? _tamSyncRoute;
  Route<dynamic>? _outlookRoute;
  Route<dynamic>? _extranetAuthRoute;
  Route<dynamic>? _moodleSSORoute;
  Route<dynamic>? _webRoute;

  bool _isSyncingModals = false;
  bool _resyncNeeded = false;

  AppStore get _store => widget.store;

  @override
  void initState() {
    super.initState();
    _store.addListener(_scheduleModalSync);
    _scheduleModalSync();
  }

  @override
  void didUpdateWidget(covariant RootTabView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.store != widget.store) {
      oldWidget.store.removeListener(_scheduleModalSync);
      widget.store.addListener(_scheduleModalSync);
      _scheduleModalSync();
    }
  }

  @override
  void dispose() {
    _store.removeListener(_scheduleModalSync);
    super.dispose();
  }

  void _scheduleModalSync() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(_processModalQueue());
      }
    });
  }

  Future<void> _closeRouteIfNeeded(
    NavigatorState navigator,
    Route<dynamic>? route,
  ) async {
    if (route == null || !route.isActive) return;
    if (route.isCurrent) {
      navigator.pop();
    } else {
      navigator.removeRoute(route);
    }
    await route.popped;
  }

  ModalBottomSheetRoute<void> _buildSheetRoute({
    required WidgetBuilder builder,
    bool isDismissible = true,
    bool enableDrag = true,
  }) {
    final c = context.bbcColors;
    return ModalBottomSheetRoute<void>(
      builder: (sheetContext) => ClipRRect(
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(BbcRadius.container),
        ),
        child: builder(sheetContext),
      ),
      isScrollControlled: true,
      useSafeArea: true,
      isDismissible: isDismissible,
      enableDrag: enableDrag,
      backgroundColor: c.canvas,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(BbcRadius.container),
        ),
      ),
    );
  }

  Future<void> _processModalQueue() async {
    if (!mounted) return;
    if (_isSyncingModals) {
      _resyncNeeded = true;
      return;
    }

    _isSyncingModals = true;
    try {
      final navigator = Navigator.of(context, rootNavigator: true);

      // 1. Close any active routes whose store flag was cleared.
      if (_webRoute != null && _store.activeWebDestination == null) {
        await _closeRouteIfNeeded(navigator, _webRoute);
      }
      if (_moodleSSORoute != null &&
          (!_store.isShowingMoodleSSOSheet ||
              _store.activeMoodleLaunchRequest == null)) {
        await _closeRouteIfNeeded(navigator, _moodleSSORoute);
      }
      if (_extranetAuthRoute != null &&
          _store.activeExtranetAuthRequest == null) {
        await _closeRouteIfNeeded(navigator, _extranetAuthRoute);
      }
      if (_tamSyncRoute != null && !_store.isShowingTAMSyncSheet) {
        await _closeRouteIfNeeded(navigator, _tamSyncRoute);
      }
      if (_outlookRoute != null && !_store.isShowingOutlookSheet) {
        await _closeRouteIfNeeded(navigator, _outlookRoute);
      }
      if (_connectionRoute != null && !_store.isShowingConnectionSheet) {
        await _closeRouteIfNeeded(navigator, _connectionRoute);
      }
      if (_settingsRoute != null && !_store.isShowingSettingsSheet) {
        await _closeRouteIfNeeded(navigator, _settingsRoute);
      }
      if (_onboardingRoute != null && !_store.isShowingOnboarding) {
        await _closeRouteIfNeeded(navigator, _onboardingRoute);
      }

      if (!mounted) return;

      // 2. Push one pending modal at a time in deterministic priority order.
      if (_store.isShowingOnboarding && _onboardingRoute == null) {
        final route = MaterialPageRoute<void>(
          fullscreenDialog: true,
          builder: (_) => PopScope(
            canPop: false,
            child: OnboardingView(store: _store),
          ),
        );
        _onboardingRoute = route;
        unawaited(
          navigator.push(route).whenComplete(() {
            if (_onboardingRoute == route) {
              _onboardingRoute = null;
            }
            if (mounted) _scheduleModalSync();
          }),
        );
        return;
      }

      if (_store.isShowingSettingsSheet && _settingsRoute == null) {
        final route = _buildSheetRoute(
          builder: (_) => SettingsView(store: _store),
        );
        _settingsRoute = route;
        unawaited(
          navigator.push(route).whenComplete(() {
            if (_settingsRoute == route) {
              _settingsRoute = null;
            }
            if (_store.isShowingSettingsSheet) {
              _store.isShowingSettingsSheet = false;
            }
            _store.consumePendingSheetAfterSettingsDismiss();
            if (mounted) _scheduleModalSync();
          }),
        );
        return;
      }

      if (_store.isShowingConnectionSheet && _connectionRoute == null) {
        final route = _buildSheetRoute(
          builder: (_) => ConnectionSetupSheet(store: _store),
        );
        _connectionRoute = route;
        unawaited(
          navigator.push(route).whenComplete(() {
            if (_connectionRoute == route) {
              _connectionRoute = null;
            }
            if (_store.isShowingConnectionSheet) {
              _store.isShowingConnectionSheet = false;
            }
            if (mounted) _scheduleModalSync();
          }),
        );
        return;
      }

      if (_store.isShowingTAMSyncSheet && _tamSyncRoute == null) {
        final route = _buildSheetRoute(
          builder: (_) => TAMLoginAndSyncSheet(store: _store),
        );
        _tamSyncRoute = route;
        unawaited(
          navigator.push(route).whenComplete(() {
            if (_tamSyncRoute == route) {
              _tamSyncRoute = null;
            }
            if (_store.isShowingTAMSyncSheet) {
              _store.isShowingTAMSyncSheet = false;
            }
            if (mounted) _scheduleModalSync();
          }),
        );
        return;
      }

      if (_store.isShowingOutlookSheet && _outlookRoute == null) {
        final route = _buildSheetRoute(
          builder: (_) => OutlookLoginSheet(
            store: _store,
            autoSyncSelected: _store.outlookAutoSyncSelected,
          ),
        );
        _outlookRoute = route;
        unawaited(
          navigator.push(route).whenComplete(() {
            if (_outlookRoute == route) {
              _outlookRoute = null;
            }
            if (_store.isShowingOutlookSheet) {
              _store.isShowingOutlookSheet = false;
            }
            if (mounted) _scheduleModalSync();
          }),
        );
        return;
      }

      final extranetRequest = _store.activeExtranetAuthRequest;
      if (extranetRequest != null && _extranetAuthRoute == null) {
        final route = _buildSheetRoute(
          builder: (_) => ExtranetOAuthSheet(
            store: _store,
            request: extranetRequest,
          ),
        );
        _extranetAuthRoute = route;
        unawaited(
          navigator.push(route).whenComplete(() {
            if (_extranetAuthRoute == route) {
              _extranetAuthRoute = null;
            }
            if (_store.activeExtranetAuthRequest != null) {
              unawaited(_store.cancelExtranetSignIn());
            } else {
              unawaited(_store.handleExtranetOAuthSheetDismissed());
            }
            if (mounted) _scheduleModalSync();
          }),
        );
        return;
      }

      final moodleRequest = _store.activeMoodleLaunchRequest;
      if (_store.isShowingMoodleSSOSheet &&
          moodleRequest != null &&
          _moodleSSORoute == null) {
        final route = _buildSheetRoute(
          builder: (_) => MoodleSSOSheet(
            store: _store,
            request: moodleRequest,
          ),
        );
        _moodleSSORoute = route;
        unawaited(
          navigator.push(route).whenComplete(() {
            if (_moodleSSORoute == route) {
              _moodleSSORoute = null;
            }
            if (_store.isShowingMoodleSSOSheet) {
              unawaited(_store.cancelMoodleSSOSignIn());
            }
            if (mounted) _scheduleModalSync();
          }),
        );
        return;
      }

      final webDest = _store.activeWebDestination;
      if (webDest != null && _webRoute == null) {
        final l10n = L10n(_store.preferences.language);
        final route = _buildSheetRoute(
          builder: (_) => AuthenticatedWebViewSheet(
            destination: webDest,
            doneTitle: l10n.done,
            retryTitle: l10n.retry,
          ),
        );
        _webRoute = route;
        unawaited(
          navigator.push(route).whenComplete(() {
            if (_webRoute == route) {
              _webRoute = null;
            }
            if (_store.activeWebDestination == webDest) {
              _store.activeWebDestination = null;
            }
            if (mounted) _scheduleModalSync();
          }),
        );
      }
    } finally {
      _isSyncingModals = false;
      if (_resyncNeeded && mounted) {
        _resyncNeeded = false;
        _scheduleModalSync();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _store,
      builder: (context, _) {
        final c = context.bbcColors;
        final l10n = L10n(_store.preferences.language);
        final selectedIndex = _store.selectedTab.index;

        final navBar = NavigationBar(
          selectedIndex: selectedIndex,
          backgroundColor: c.isLiquidGlass ? Colors.transparent : null,
          onDestinationSelected: (index) {
            _store.selectedTab = AppTab.values[index];
          },
          destinations: [
            NavigationDestination(
              icon: const Icon(Icons.dashboard_outlined),
              selectedIcon: const Icon(Icons.dashboard_rounded),
              label: l10n.tabDashboard,
            ),
            NavigationDestination(
              icon: const Icon(Icons.school_outlined),
              selectedIcon: const Icon(Icons.school_rounded),
              label: l10n.tabGrades,
            ),
            NavigationDestination(
              icon: const Icon(Icons.schedule_outlined),
              selectedIcon: const Icon(Icons.schedule_rounded),
              label: l10n.tabHours,
            ),
            NavigationDestination(
              icon: const Icon(Icons.calendar_today_outlined),
              selectedIcon: const Icon(Icons.calendar_today_rounded),
              label: l10n.tabCalendar,
            ),
            NavigationDestination(
              icon: const Icon(Icons.menu_book_outlined),
              selectedIcon: const Icon(Icons.menu_book_rounded),
              label: l10n.tabCourses,
            ),
          ],
        );

        final scaffold = Scaffold(
          backgroundColor: c.isLiquidGlass ? Colors.transparent : null,
          body: IndexedStack(
            index: selectedIndex,
            children: [
              DashboardView(store: _store),
              GradesView(store: _store),
              WorkingHoursView(store: _store),
              CalendarView(store: _store),
              CoursesListView(store: _store),
            ],
          ),
          bottomNavigationBar: c.isLiquidGlass
              ? ClipRect(
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: c.glassSurface,
                        border: Border(
                          top: BorderSide(
                            color: c.glassBorder,
                            width: BbcBorder.hairline,
                          ),
                        ),
                      ),
                      child: navBar,
                    ),
                  ),
                )
              : navBar,
        );

        if (!c.isLiquidGlass) {
          return scaffold;
        }

        return Stack(
          fit: StackFit.expand,
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [c.ambientTop, c.canvas, c.ambientBottom],
                      stops: const [0.0, 0.48, 1.0],
                    ),
                  ),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        center: Alignment.topRight,
                        radius: 1.15,
                        colors: [
                          c.brandPrimary.withValues(alpha: 0.14),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            scaffold,
          ],
        );
      },
    );
  }
}
