import 'package:corso_client/src/order/order_draft.dart';
import 'package:corso_client/src/order/trip.dart';
import 'package:corso_client/src/router.dart';
import 'package:corso_core/corso_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late TripController trip;

  Future<void> openOffers(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    trip = TripController(
      searchDuration: const Duration(seconds: 1),
      paymentDuration: const Duration(seconds: 1),
      legDuration: const Duration(seconds: 2),
    );
    addTearDown(trip.dispose);
    final router = buildRouter(
      auth: FakeAuthService(latency: Duration.zero),
      profiles: FakeProfileService(latency: Duration.zero),
      draft: OrderDraft()
        ..setDestination(FakePlaceSearch().byId('port')!)
        ..goods = GoodsType.furniture
        ..vehicle = VehicleCategory.truck3_5t,
      trip: trip,
      initialLocation: '/offres',
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(theme: corsoTheme(), routerConfig: router),
    );
    await tester.pumpAndSettle();
  }

  // La recherche anime la carte en boucle : on avance le temps par pas.
  Future<void> wait(WidgetTester tester, Duration d) async {
    final steps = d.inMilliseconds ~/ 100;
    for (var i = 0; i < steps; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> tapOn(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pump();
    await tester.tap(f);
    await wait(tester, const Duration(milliseconds: 600));
  }

  testWidgets('order: search, carrier, pay at loading, delivered', (
    tester,
  ) async {
    await openOffers(tester);

    // Choisir une offre envoie la demande au transporteur, sans paiement.
    await tapOn(tester, find.text('Koffi Yao'));
    await tapOn(tester, find.byKey(const Key('order-button')));
    expect(find.text('En attente de Koffi…'), findsOneWidget);
    expect(
      find.textContaining('Vous ne payez qu\'au chargement'),
      findsOneWidget,
    );
    expect(trip.phase, TripPhase.searching);

    await wait(tester, const Duration(milliseconds: 1600));
    expect(find.text('Koffi Yao'), findsOneWidget);
    expect(find.textContaining('Arrive dans 25 min'), findsOneWidget);
    expect(trip.deliveryCode, hasLength(4));

    await tapOn(tester, find.byKey(const Key('follow-trip')));
    expect(find.text('Koffi arrive au chargement'), findsOneWidget);

    // Arrivée au chargement : le client paie maintenant.
    await wait(tester, const Duration(milliseconds: 2400));
    expect(find.text('Marchandise chargée ?'), findsOneWidget);
    await tapOn(tester, find.byKey(const Key('operator-mtn')));
    expect(trip.operator, MobileMoney.mtn);

    await tapOn(tester, find.byKey(const Key('pay-button')));
    expect(find.text('Confirmez sur votre téléphone'), findsOneWidget);
    expect(find.text(MobileMoney.mtn.hint), findsOneWidget);

    await wait(tester, const Duration(milliseconds: 1200));
    expect(find.textContaining('payés, sécurisés par CORSO'), findsOneWidget);
    expect(find.text('En route vers Port autonome, Vridi'), findsOneWidget);

    await wait(tester, const Duration(milliseconds: 2400));
    expect(find.textContaining('Livré à'), findsOneWidget);
    expect(trip.phase, TripPhase.delivered);
  });

  testWidgets('demo button jumps to the next step', (tester) async {
    await openOffers(tester);
    await tapOn(tester, find.text('Koffi Yao'));
    await tapOn(tester, find.byKey(const Key('order-button')));
    await wait(tester, const Duration(milliseconds: 1600));
    await tapOn(tester, find.byKey(const Key('follow-trip')));

    await tapOn(tester, find.byKey(const Key('demo-next')));
    expect(trip.phase, TripPhase.loading);
    await tapOn(tester, find.byKey(const Key('demo-next')));
    expect(trip.phase, TripPhase.paying);
    await tapOn(tester, find.byKey(const Key('demo-next')));
    expect(trip.phase, TripPhase.delivering);
    await tapOn(tester, find.byKey(const Key('demo-next')));
    expect(trip.phase, TripPhase.delivered);
  });

  testWidgets('cancelling the search costs nothing and goes back', (
    tester,
  ) async {
    await openOffers(tester);
    await tapOn(tester, find.text('Koffi Yao'));
    await tapOn(tester, find.byKey(const Key('order-button')));
    await tapOn(tester, find.text('Annuler la demande'));
    expect(find.textContaining('rien payé'), findsOneWidget);
    await tapOn(tester, find.widgetWithText(TextButton, 'Annuler la demande'));
    expect(find.text('3 offres'), findsOneWidget);
  });
}
