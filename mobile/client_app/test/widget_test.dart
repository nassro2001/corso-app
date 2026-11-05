import 'package:corso_client/main.dart';
import 'package:corso_core/corso_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  testWidgets('lists every vehicle category', (tester) async {
    final api = CorsoApiClient(
      baseUrl: 'http://api',
      httpClient: MockClient(
        (_) async => http.Response('{"status":"ok","database":"up"}', 200),
      ),
    );
    await tester.pumpWidget(CorsoClientApp(api: api));
    await tester.pumpAndSettle();

    expect(find.text('Commander une course'), findsOneWidget);
    expect(find.text('Tricycle cargo'), findsOneWidget);
    expect(find.text('Serveur CORSO injoignable'), findsNothing);
  });
}
