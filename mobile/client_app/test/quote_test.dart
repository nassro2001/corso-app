import 'package:corso_client/src/order/order_draft.dart';
import 'package:corso_client/src/order/trip.dart';
import 'package:corso_client/src/router.dart';
import 'package:corso_core/corso_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late OrderDraft draft;
  // Prix attendus : même grille et même estimation que le faux devis.
  final grid = FakeQuoteService();
  final km = FakePlaceSearch().byId('port')!.km!;
  int expected(VehicleCategory v, {int handlers = 0}) =>
      grid.price(v, km, handlers: handlers);

  Future<void> open(
    WidgetTester tester, {
    QuoteService? quotes,
    TripController? trip,
  }) async {
    tester.view.physicalSize = const Size(390, 844) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    draft = OrderDraft()..setDestination(FakePlaceSearch().byId('port')!);
    final auth = FakeAuthService(latency: Duration.zero)
      ..verifiedContact = '0708123456';
    final router = buildRouter(
      auth: auth,
      profiles: FakeProfileService(latency: Duration.zero),
      draft: draft,
      quotes: quotes,
      trip: trip,
      initialLocation: '/devis',
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(theme: corsoTheme(), routerConfig: router),
    );
    await tester.pumpAndSettle();
  }

  // La liste est construite au fil du défilement : on fait défiler jusqu'à
  // l'élément avant de le chercher.
  Future<void> reveal(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(
      finder,
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
  }

  String total(WidgetTester tester) {
    final texts = tester
        .widgetList<Text>(
          find.descendant(
            of: find.byKey(const Key('order-button')),
            matching: find.byType(Text),
          ),
        )
        .map((t) => t.data)
        .toList();
    return texts.last!;
  }

  testWidgets('lists the 6 vehicles with their price', (tester) async {
    await open(tester);
    expect(find.text('Votre prix fixe'), findsOneWidget);
    expect(find.text('Port autonome, Vridi'), findsOneWidget);
    await reveal(tester, find.text('Camion 3,5 t · bâché'));
    expect(find.text('Camion 3,5 t · bâché'), findsOneWidget);
    expect(find.text('CONSEILLÉ'), findsOneWidget);
    expect(total(tester), formatFcfa(expected(VehicleCategory.truck3_5t)));
    expect(find.text('Mobile Money · 07 •• •• 56'), findsOneWidget);
  });

  testWidgets('choosing another vehicle updates the total', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const Key('quote-TRICYCLE')));
    await tester.pumpAndSettle();
    expect(draft.vehicle, VehicleCategory.tricycle);
    expect(total(tester), formatFcfa(expected(VehicleCategory.tricycle)));
  });

  testWidgets('handlers add 3 000 FCFA each, up to 4', (tester) async {
    await open(tester);
    final plus = find.byTooltip('Ajouter un manutentionnaire');
    await reveal(tester, plus);
    for (var i = 0; i < 5; i++) {
      await tester.tap(plus);
      await tester.pumpAndSettle();
    }
    expect(draft.handlers, 4);
    expect(
      total(tester),
      formatFcfa(expected(VehicleCategory.truck3_5t, handlers: 4)),
    );
  });

  testWidgets('programmer shows tomorrow 08:00', (tester) async {
    await open(tester);
    await reveal(tester, find.text('Programmer'));
    await tester.tap(find.text('Programmer'));
    await tester.pumpAndSettle();
    expect(find.text('Demain · 08:00'), findsOneWidget);
    await tester.tap(find.text('Maintenant'));
    await tester.pumpAndSettle();
    expect(draft.scheduledAt, isNull);
  });

  testWidgets('a failed quote shows the error and can be retried', (
    tester,
  ) async {
    final quotes = _FlakyQuotes();
    await open(tester, quotes: quotes);
    expect(find.textContaining('Pas de connexion au serveur'), findsOneWidget);
    final order = tester.widget<FilledButton>(
      find.byKey(const Key('order-button')),
    );
    expect(order.onPressed, isNull, reason: 'pas de prix, pas de commande');

    await tester.tap(find.byKey(const Key('quote-retry')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('quote-retry')), findsNothing);
    expect(total(tester), formatFcfa(expected(VehicleCategory.truck3_5t)));
  });

  testWidgets('ordering keeps the server quote id', (tester) async {
    final trip = TripController();
    await open(tester, trip: trip);
    await tester.tap(find.byKey(const Key('order-button')));
    // La commande part au serveur (faux service) avant la recherche.
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(draft.quoteId, startsWith('devis-'));
    expect(trip.courseId, startsWith('course-'));
    // Arrête la recherche simulée (minuteries).
    trip.dispose();
    await tester.pumpWidget(const SizedBox());
  });
}

/// Premier devis en échec (réseau), les suivants réussissent.
class _FlakyQuotes implements QuoteService {
  final _ok = FakeQuoteService();
  var _calls = 0;

  @override
  Future<Quote> quote({
    required LatLng from,
    required LatLng to,
    int handlers = 0,
  }) async {
    if (_calls++ == 0) throw const ApiException.network();
    return _ok.quote(from: from, to: to, handlers: handlers);
  }
}
