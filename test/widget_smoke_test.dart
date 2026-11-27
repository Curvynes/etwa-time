import 'dart:io';

import 'package:bbc_student/app/app_container.dart';
import 'package:bbc_student/app/app_store.dart';
import 'package:bbc_student/app/root_tab_view.dart';
import 'package:bbc_student/core/core.dart';
import 'package:bbc_student/data/data.dart';
import 'package:bbc_student/domain/domain.dart';
import 'package:bbc_student/ui/core/ui_core.dart';
import 'package:bbc_student/ui/features/dashboard/add_exam_sheet.dart';
import 'package:bbc_student/ui/features/dashboard/add_reminder_sheet.dart';
import 'package:bbc_student/ui/features/grades/grades_view.dart';
import 'package:bbc_student/ui/features/onboarding/onboarding_view.dart';
import 'package:bbc_student/ui/features/settings/settings_view.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

AppStore _createTestStore({
  DisplayPreferences? preferences,
  bool isShowingOnboarding = false,
}) {
  final prefs = preferences ??
      DisplayPreferences(
        hasCompletedOnboarding: !isShowingOnboarding,
      );
  final tempCacheDir = Directory.systemTemp.createTempSync('bbc_widget_smoke_');
  final store = AppStore(
    container: AppContainer(
      enablePlatformChannels: false,
      cacheStore: LocalCacheStore(
        directory: tempCacheDir,
        enablePlatformChannels: false,
      ),
      preferencesStore: InMemoryPreferencesStore(prefs),
      tokenStore: InMemorySecureTokenStore(),
      httpClient: HttpClient(
        client: MockClient((request) async {
          if (request.url.path.contains('/api/person/v1/person/')) {
            return http.Response('{"pid":"1","forename":"Alex","surname":"Test"}', 200);
          }
          if (request.url.path.endsWith('/config.json')) {
            return http.Response('{}', 200);
          }
          return http.Response('[]', 200);
        }),
      ),
    ),
    enablePlatformChannels: false,
  );
  store.updatePreferences((p) {
    p.language = prefs.language;
    p.appearance = prefs.appearance;
    p.userDisplayName = prefs.userDisplayName;
    p.hasCompletedOnboarding = prefs.hasCompletedOnboarding;
    p.showBMSTab = prefs.showBMSTab;
    p.manualGrades = prefs.manualGrades;
    p.manualExams = prefs.manualExams;
    p.weather = prefs.weather;
    p.commute = prefs.commute;
  });
  store.isShowingOnboarding = isShowingOnboarding;
  return store;
}

Widget _wrapWithApp(Widget child, {AppLanguage language = AppLanguage.german}) {
  return MaterialApp(
    theme: BbcTheme.light(),
    darkTheme: BbcTheme.dark(),
    locale: language == AppLanguage.german
        ? const Locale('de', 'CH')
        : const Locale('en', 'GB'),
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    supportedLocales: const [
      Locale('de', 'CH'),
      Locale('de'),
      Locale('en', 'GB'),
      Locale('en'),
    ],
    home: child,
  );
}

void main() {
  setUpAll(() async {
    ZurichTime.ensureInitialized();
    await Future.wait([
      initializeDateFormatting('de_CH'),
      initializeDateFormatting('en_GB'),
    ]);
  });

  group('OnboardingView smoke test', () {
    testWidgets('renders 4 steps, updates "Hallo, Alex" greeting, and advances without overflow', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final store = _createTestStore(isShowingOnboarding: true);
      addTearDown(store.dispose);

      await tester.pumpWidget(_wrapWithApp(OnboardingView(store: store)));
      await tester.pumpAndSettle();

      expect(find.text('1 / 4'), findsOneWidget);
      expect(find.text('Hallo'), findsOneWidget);

      await tester.enterText(find.byType(TextField).first, 'Alex');
      await tester.pump();
      expect(find.text('Hallo, Alex'), findsOneWidget);

      // Step 2
      await tester.tap(find.text('Weiter'));
      await tester.pumpAndSettle();
      expect(find.text('2 / 4'), findsOneWidget);

      // Step 3
      await tester.tap(find.text('Weiter'));
      await tester.pumpAndSettle();
      expect(find.text('3 / 4'), findsOneWidget);

      // Step 4
      await tester.tap(find.text('Weiter'));
      await tester.pumpAndSettle();
      expect(find.text('4 / 4'), findsOneWidget);
      expect(find.text('Einrichtung abschliessen'), findsOneWidget);

      expect(tester.takeException(), isNull);
    });
  });

  group('RootTabView 5 tabs & Grades/Calendar invariants', () {
    testWidgets('navigates all 5 tabs, checks centered Noten header, TAM shortcut on Berufsschule & BMS, and Calendar without TAM widget', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final store = _createTestStore(
        preferences: DisplayPreferences(
          hasCompletedOnboarding: true,
          userDisplayName: 'Alex',
          showBMSTab: true,
          weather: WeatherPreferences(homePlace: BBCCampus.zurich.weatherPlace),
        ),
      );
      addTearDown(store.dispose);

      await tester.pumpWidget(_wrapWithApp(RootTabView(store: store)));
      await tester.pumpAndSettle();

      // 1. Dashboard tab
      expect(find.text('Hallo, Alex'), findsOneWidget);
      expect(find.byType(NavigationDestination), findsNWidgets(5));
      final dashboardScrollable = find.byType(Scrollable).first;
      await tester.scrollUntilVisible(
        find.text('Übersicht anpassen'),
        200,
        scrollable: dashboardScrollable,
      );
      expect(find.text('Übersicht anpassen'), findsOneWidget);

      // 2. Grades tab
      await tester.tap(find.text('Noten').last);
      await tester.pumpAndSettle();

      // Verify centered Noten header in AppBar
      final gradesAppBar = find.descendant(
        of: find.byType(GradesView),
        matching: find.byType(AppBar),
      );
      final appBar = tester.widget<AppBar>(gradesAppBar);
      expect(appBar.centerTitle, isTrue);
      expect(find.descendant(of: gradesAppBar, matching: find.text('Noten')), findsOneWidget);

      final gradesScrollable = find.descendant(
        of: find.byType(GradesView),
        matching: find.byType(Scrollable),
      ).first;

      // Verify Berufsschule CTA & TAM Settings shortcut
      expect(find.text('TAM Berufsschule verbinden'), findsOneWidget);
      expect(find.textContaining('Verbinden '), findsNothing);
      await tester.scrollUntilVisible(
        find.text('TAM in Einstellungen verwalten').last,
        200,
        scrollable: gradesScrollable,
      );
      expect(find.text('TAM in Einstellungen verwalten'), findsAtLeastNWidgets(1));

      // Switch to BMS tab and verify BMS CTA & TAM Settings shortcut
      await tester.scrollUntilVisible(
        find.text('BMS'),
        -200,
        scrollable: gradesScrollable,
      );
      await tester.tap(find.text('BMS'));
      await tester.pumpAndSettle();
      expect(find.text('TAM BMS verbinden'), findsOneWidget);
      expect(find.textContaining('Verbinden '), findsNothing);
      await tester.scrollUntilVisible(
        find.text('TAM in Einstellungen verwalten').last,
        200,
        scrollable: gradesScrollable,
      );
      expect(find.text('TAM in Einstellungen verwalten'), findsAtLeastNWidgets(1));

      // 3. Hours tab
      await tester.tap(find.text('Arbeitszeit').last);
      await tester.pumpAndSettle();
      expect(find.text('Extranet Nicht verbunden'), findsOneWidget);
      expect(find.text('Extranet verbinden'), findsOneWidget);
      expect(find.textContaining('Verbinden '), findsNothing);

      // 4. Calendar tab (must NOT embed TAM login/setup widget or Extranet schedule hint)
      await tester.tap(find.text('Kalender').last);
      await tester.pumpAndSettle();
      expect(find.text('Kalender'), findsWidgets);
      expect(
        find.textContaining('Das Extranet bietet keine Stundenplan-API'),
        findsNothing,
      );
      expect(find.byIcon(Icons.event_note_outlined), findsOneWidget);
      expect(find.text('In TAM anmelden & synchronisieren'), findsNothing);
      expect(find.text('TAM-Schule wählen'), findsNothing);

      // 5. Courses tab
      await tester.tap(find.text('Kurse').last);
      await tester.pumpAndSettle();
      expect(find.text('Kurse'), findsWidgets);
      expect(find.text('Moodle verbinden'), findsOneWidget);
      expect(find.textContaining('Verbinden '), findsNothing);

      expect(tester.takeException(), isNull);
    });

    testWidgets('RootTabView Android back navigation (didPopRoute) returns from Noten to Übersicht', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final store = _createTestStore(
        preferences: DisplayPreferences(
          hasCompletedOnboarding: true,
          userDisplayName: 'Alex',
          weather: WeatherPreferences(homePlace: BBCCampus.zurich.weatherPlace),
        ),
      );
      addTearDown(store.dispose);

      await tester.pumpWidget(_wrapWithApp(RootTabView(store: store)));
      await tester.pumpAndSettle();

      expect(store.selectedTab, AppTab.dashboard);
      await tester.tap(find.text('Noten').last);
      await tester.pumpAndSettle();
      expect(store.selectedTab, AppTab.grades);

      final handled = await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(handled, isTrue);
      expect(store.selectedTab, AppTab.dashboard);
      expect(find.text('Hallo, Alex'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Sheets & SettingsView smoke tests', () {
    testWidgets('AddExamSheet & AddReminderSheet render cleanly and save entries', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final store = _createTestStore();
      addTearDown(store.dispose);

      // AddExamSheet via modal bottom sheet so Navigator.pop() pops back cleanly
      await tester.pumpWidget(
        _wrapWithApp(
          Scaffold(
            body: Builder(
              builder: (ctx) => Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ElevatedButton(
                      onPressed: () => showModalBottomSheet<void>(
                        context: ctx,
                        isScrollControlled: true,
                        builder: (_) => AddExamSheet(store: store),
                      ),
                      child: const Text('open_exam'),
                    ),
                    ElevatedButton(
                      onPressed: () => showModalBottomSheet<void>(
                        context: ctx,
                        isScrollControlled: true,
                        builder: (_) => AddReminderSheet(store: store),
                      ),
                      child: const Text('open_reminder'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('open_exam'));
      await tester.pumpAndSettle();
      expect(find.text('Neue Prüfung'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, 'LB2 Netzwerke');
      await tester.pump();
      await tester.tap(find.text('Speichern').first);
      await tester.pumpAndSettle();
      expect(store.preferences.manualExams.length, 1);
      expect(store.preferences.manualExams.first.title, 'LB2 Netzwerke');

      // AddReminderSheet
      await tester.tap(find.text('open_reminder'));
      await tester.pumpAndSettle();
      expect(find.text('Neue Erinnerung'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, 'Notenauszug abgeben');
      await tester.pump();
      await tester.tap(find.text('Speichern').first);
      await tester.pumpAndSettle();
      expect(store.preferences.reminders.length, 1);
      expect(store.preferences.reminders.first.title, 'Notenauszug abgeben');

      expect(tester.takeException(), isNull);
    });

    testWidgets('SettingsView renders 3 tabs without Übersicht and uses neutral sign-out buttons', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final store = _createTestStore();
      addTearDown(store.dispose);

      // Seed connected Extranet token so sign-out buttons appear in Connections tab
      await tester.runAsync(() async {
        await store.container.tokenStore.saveJson(
          'extranet.oauth.token',
          ExtranetToken(
            accessToken: 'abc',
            refreshToken: 'def',
            tokenType: 'Bearer',
            scope: 'openid',
            expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
          ),
          (t) => t.toJson(),
        );
        await store.bootstrap();
      });

      await tester.pumpWidget(_wrapWithApp(SettingsView(store: store)));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'Settings Connections tab');

      // Verify exactly 3 tab pills exist and Übersicht tab pill is absent
      expect(find.text('Übersicht'), findsNothing);
      expect(find.text('Verbindungen'), findsOneWidget);
      expect(find.text('Mitteilungen'), findsAtLeastNWidgets(1));
      expect(find.text('Allgemein'), findsOneWidget);
      expect(store.selectedSettingsTab, SettingsTab.connections);

      // Connections tab is initial and uses neutral OutlinedButton sign-out buttons
      final signOutButton = find.ancestor(
        of: find.text('Abmelden'),
        matching: find.byType(OutlinedButton),
      );
      expect(signOutButton, findsOneWidget);
      expect(find.text('Alle Konten abmelden'), findsNothing);

      // Switch to Notifications & General tabs
      await tester.tap(find.text('Mitteilungen').first);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'Settings Notifications tab');
      expect(find.text('Neue Noten'), findsOneWidget);

      await tester.tap(find.text('Allgemein'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'Settings General tab');
      expect(find.text('Oberfläche'), findsNothing);
      await tester.scrollUntilVisible(
        find.text('Daten als JSON herunterladen'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Daten als JSON herunterladen'), findsOneWidget);
      expect(find.text('Alle lokalen Daten löschen'), findsOneWidget);
      final dataCard = find.ancestor(
        of: find.text('Daten als JSON herunterladen'),
        matching: find.byType(BbcCard),
      ).first;
      expect(
        find.descendant(
          of: dataCard,
          matching: find.text('Alle lokalen Daten löschen'),
        ),
        findsOneWidget,
      );
      expect(find.textContaining('100% Lokal'), findsNothing);
      await tester.scrollUntilVisible(
        find.text('1.0.0-beta.13 (13)'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('1.0.0-beta.13 (13)'), findsOneWidget);

      expect(tester.takeException(), isNull);
    });
  });
}
