import 'package:bbc_student/app/app_container.dart';
import 'package:bbc_student/app/app_store.dart';
import 'package:bbc_student/core/core.dart';
import 'package:bbc_student/data/data.dart';
import 'package:bbc_student/domain/domain.dart';
import 'package:bbc_student/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  setUpAll(() async {
    ZurichTime.ensureInitialized();
    await Future.wait([
      initializeDateFormatting('de_CH'),
      initializeDateFormatting('en_GB'),
    ]);
  });

  testWidgets('BbcStudentApp smoke test', (WidgetTester tester) async {
    final store = AppStore(
      container: AppContainer(
        enablePlatformChannels: false,
        preferencesStore: InMemoryPreferencesStore(
          DisplayPreferences(hasCompletedOnboarding: false, userDisplayName: 'Alex'),
        ),
        tokenStore: InMemorySecureTokenStore(),
        httpClient: HttpClient(client: MockClient((_) async => http.Response('[]', 200))),
      ),
      enablePlatformChannels: false,
    );
    addTearDown(store.dispose);

    await tester.pumpWidget(BbcStudentApp(store: store));
    await tester.pumpAndSettle();
    expect(find.text('Hallo, Alex'), findsOneWidget);
  });
}
