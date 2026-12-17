import 'package:corso_client/src/order/order_draft.dart';
import 'package:corso_client/src/order/trip.dart';
import 'package:corso_client/src/router.dart';
import 'package:corso_core/corso_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// « Demander un devis » : depuis les offres, puis la demande dans Courses.
void main() {
  late OrderDraft draft;
  late FakeQuoteService quotes;
  late TripController trip;

  // L'accueil a des cartes animées en boucle : on avance le temps par pas.
  Future<void> wait(WidgetTester tester, [int ms = 600]) async {
    for (var i = 0; i < ms ~/ 100; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> open(
    WidgetTester tester,
    String location, {
    double textScale = 1,
  }) async {
    tester.view.physicalSize = const Size(390, 844) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    draft = OrderDraft()
      ..setDestination(FakePlaceSearch().byId('port')!)
      ..goods = GoodsType.furniture
      ..vehicle = VehicleCategory.truck5t
      ..handlers = 2;
    trip = TripController();
    final router = buildRouter(
      auth: FakeAuthService(latency: Duration.zero, loggedIn: true),
      profiles: FakeProfileService(latency: Duration.zero)
        ..saved = const CustomerProfile(
          firstName: 'Awa',
          lastName: 'Koné',
          type: CustomerType.individual,
        ),
      draft: draft,
      quotes: quotes,
      trip: trip,
      initialLocation: location,
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(
        theme: corsoTheme(),
        routerConfig: router,
        builder: (context, child) => MediaQuery.withClampedTextScaling(
          minScaleFactor: textScale,
          child: child!,
        ),
      ),
    );
    await wait(tester);
  }

  Future<void> stop(WidgetTester tester) async {
    trip.dispose();
    await tester.pumpWidget(const SizedBox());
  }

  Future<void> tapOn(WidgetTester tester, Finder f) async {
    await tester.scrollUntilVisible(
      f,
      120,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  FilledButton send(WidgetTester tester) =>
      tester.widget<FilledButton>(find.byKey(const Key('quote-send')));

  setUp(() => quotes = FakeQuoteService());

  testWidgets('from the offers: describe, two trips, any vehicle, sent', (
    tester,
  ) async {
    await open(tester, '/offres');
    await tapOn(tester, find.byKey(const Key('ask-quote')));
    expect(find.text('Demander un devis'), findsOneWidget);
    // Le trajet et la demande sont repris, rien à retaper.
    expect(find.text('Port autonome, Vridi'), findsOneWidget);
    expect(find.textContaining('Meubles · '), findsOneWidget);

    expect(send(tester).onPressed, isNull);
    await tester.enterText(find.byKey(const Key('quote-description')), 'Frigo');
    await tester.pump();
    expect(send(tester).onPressed, isNull, reason: '10 caractères au moins');
    await tester.enterText(
      find.byKey(const Key('quote-description')),
      'Déménagement 3 pièces, 20 cartons',
    );
    await tester.pump();
    expect(send(tester).onPressed, isNotNull);

    await tapOn(tester, find.byKey(const Key('quote-trips-more')));
    expect(find.text('2 trajets'), findsOneWidget);
    await tapOn(tester, find.byKey(const Key('quote-vehicle-any')));

    await tester.tap(find.byKey(const Key('quote-send')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('quote-sent')), findsOneWidget);
    final sent = quotes.last!;
    expect(sent.trips, 2);
    expect(sent.vehicle, isNull);
    expect(sent.goods, GoodsType.furniture);
    expect(sent.handlers, 2);
    expect(sent.description, 'Déménagement 3 pièces, 20 cartons');

    await tester.tap(find.byKey(const Key('quote-done')));
    await wait(tester);
    expect(draft.destination, isNull, reason: 'nouvelle commande ensuite');
    await stop(tester);
  });

  testWidgets('a refusal is explained above the button', (tester) async {
    quotes.failWith = 'TROP_DE_DEVIS';
    await open(tester, '/devis');
    await tester.enterText(
      find.byKey(const Key('quote-description')),
      'Machine de 2 tonnes à déplacer',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('quote-send')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('quote-error')), findsOneWidget);
    expect(find.byKey(const Key('quote-sent')), findsNothing);
    await stop(tester);
  });

  testWidgets('the open request is listed in Courses and can be withdrawn', (
    tester,
  ) async {
    // Hors du temps simulé du test : le faux service attend un minuteur.
    await tester.runAsync(
      () => quotes.request(
        QuoteDraft(
          pickupLabel: 'Zone 4, Marcory',
          pickup: defaultPickup,
          dropoff: FakePlaceSearch().byId('port')!,
          goods: GoodsType.furniture,
          trips: 3,
          description: 'Déménagement 3 pièces',
        ),
      ),
    );
    await open(tester, '/accueil');
    await tester.tap(find.byKey(const ValueKey('tab-Courses')));
    await wait(tester);
    expect(find.textContaining('Devis demandé'), findsOneWidget);
    expect(find.textContaining('3 trajets'), findsOneWidget);
    expect(find.text('Aucune commande pour l\'instant'), findsNothing);

    await tester.tap(find.byKey(const Key('quote-withdraw-devis-1')));
    await wait(tester);
    await tester.tap(find.text('Retirer'));
    await wait(tester);
    expect(find.textContaining('Devis demandé'), findsNothing);
    final mine = await tester.runAsync(quotes.mine);
    expect(mine!.single.state, QuoteState.cancelled);
    await stop(tester);
  });

  testWidgets('holds at 200 % text', (tester) async {
    await open(tester, '/devis', textScale: 2);
    await tapOn(tester, find.byKey(const Key('quote-vehicle-any')));
    expect(tester.takeException(), isNull);
    await stop(tester);
  });
}
