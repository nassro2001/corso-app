// Vérifie la connexion de l'appli contre un VRAI serveur CORSO lancé en local.
//   1. Serveur : PORT=3002 node dist/main.js > journal.log (dans backend/)
//   2. flutter test tool/live_api_check_test.dart
//        --dart-define=LIVE_API=http://localhost:3002/api
//        --dart-define=LIVE_LOG=C:/dev/tmp/api3002.log
// Le code SMS est relu dans le journal du serveur (mode développement).
// (Hors de test/ : ne tourne pas avec les tests normaux.)
import 'dart:io';

import 'package:corso_core/corso_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

const _api = String.fromEnvironment('LIVE_API');
const _log = String.fromEnvironment('LIVE_LOG');

void main() {
  test('login, /moi, refresh rotation, logout against the real API', () async {
    final api = CorsoApiClient(baseUrl: _api, httpClient: http.Client());
    final store = MemoryTokenStore();
    final session = SessionManager(api: api, store: store);
    final auth = ApiAuthService(api: api, session: session);
    final phone =
        '07${(DateTime.now().millisecondsSinceEpoch % 100000000).toString().padLeft(8, '0')}';

    await auth.requestCode(channel: LoginChannel.sms, destination: phone);
    await Future<void>.delayed(const Duration(milliseconds: 500));
    final code = RegExp(
      r'est (\d{6})',
    ).allMatches(File(_log).readAsStringSync()).last.group(1)!;

    await expectLater(
      auth.verifyCode(
        channel: LoginChannel.sms,
        destination: phone,
        code: code == '000000' ? '111111' : '000000',
      ),
      throwsA(
        isA<InvalidCodeException>().having((e) => e.attemptsLeft, 'left', 4),
      ),
    );

    final result = await auth.verifyCode(
      channel: LoginChannel.sms,
      destination: phone,
      code: code,
    );
    expect(result.isNewUser, isTrue);
    expect(auth.verifiedContact, phone);
    final firstRefresh = store.token;

    final me = await session.authorized((t) => api.get('/moi', bearer: t));
    expect(me['phone'], '+225$phone');
    expect(result.profileComplete, isFalse);

    // Profil : absent, enregistré, relu par un nouvel objet.
    final profiles = ApiProfileService(api: api, session: session);
    expect(await profiles.load(), isNull);
    await profiles.save(
      const CustomerProfile(
        firstName: ' Awa ',
        lastName: 'Koné',
        type: CustomerType.business,
        companyName: 'Ets Koné & Fils',
      ),
    );
    final reread = await ApiProfileService(api: api, session: session).load();
    expect(reread?.firstName, 'Awa');
    expect(reread?.companyName, 'Ets Koné & Fils');
    final meAfter = await session.authorized((t) => api.get('/moi', bearer: t));
    expect(meAfter['profileComplete'], isTrue);

    // Devis : prix fixe calculé par le serveur.
    final quote = await ApiQuoteService(api: api, session: session).quote(
      from: defaultPickup,
      to: FakePlaceSearch().byId('port')!.position!,
      handlers: 1,
    );
    expect(quote.distanceKm, greaterThan(1));
    expect(quote.prices, hasLength(6));
    expect(quote.priceFor(VehicleCategory.truck3_5t) % 500, 0);
    expect(quote.handlingPerPerson[VehicleCategory.truck3_5t], 3000);

    // Recherche d'adresse Google Places relayée par le serveur (si le
    // serveur a une clé Google).
    final places = ApiPlaceSearch(
      api: api,
      session: session,
      origin: () => defaultPickup,
    );
    final found = await places.search('port autonome abidjan');
    expect(found, isNotEmpty);
    final chosen = await places.resolve(found.first);
    expect(chosen.position, isNotNull);
    expect(chosen.km, greaterThan(0));
    expect(places.recent.first.id, chosen.id);

    // Commande au prix du devis, liste, puis annulation.
    final courses = ApiCourseService(api: api, session: session);
    final course = await courses.order(
      quote: quote,
      vehicle: VehicleCategory.truck3_5t,
      pickupLabel: 'Zone 4, Marcory',
      destination: chosen,
      landmark: 'Portail 3',
    );
    expect(course.state, CourseState.searching);
    expect(course.price, quote.priceFor(VehicleCategory.truck3_5t));
    expect(course.deliveryCode, hasLength(4));
    expect((await courses.mine()).first.id, course.id);
    expect((await courses.cancel(course.id)).state, CourseState.cancelled);

    // Nouvelle « ouverture de l'appli » : reprise avec le jeton du coffre.
    final reopened = SessionManager(api: api, store: store);
    expect(await reopened.restore(), isTrue);
    expect(store.token, isNot(firstRefresh), reason: 'rotation');

    await expectLater(
      auth.requestCode(channel: LoginChannel.sms, destination: phone),
      throwsA(isA<ApiException>().having((e) => e.retryAfter, 'retry', 30)),
    );

    await reopened.logout();
    expect(store.token, isNull);
    expect(await SessionManager(api: api, store: store).restore(), isFalse);
  });
}
