import 'package:corso_client/src/order/order_draft.dart';
import 'package:corso_client/src/order/rating_screen.dart';
import 'package:corso_client/src/order/trip.dart';
import 'package:corso_core/corso_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

void main() {
  TripRating? sent;

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    sent = null;
    final trip = TripController(searchDuration: const Duration(minutes: 9));
    addTearDown(trip.dispose);
    trip.start(
      OrderDraft()..setDestination(FakePlaceSearch().byId('port')!),
      const CarrierOffer(
        id: 'o1',
        name: 'Koffi Yao',
        shortName: 'Koffi',
        rating: 4.8,
        trips: 312,
        vehicle: VehicleCategory.truck3_5t,
        pickupMinutes: 25,
        transport: 32500,
        handling: 6000,
        price: 38500,
        waitingPer15Min: 1000,
      ),
    );
    trip
      ..skip() // trouvé
      ..skip() // arrivé
      ..skip() // paiement
      ..skip() // livraison
      ..skip(); // livré
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) =>
              RatingScreen(trip: trip, onSend: (r) => sent = r),
        ),
        GoRoute(
          path: '/accueil',
          builder: (context, state) => const Scaffold(body: Text('accueil')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(theme: corsoTheme(), routerConfig: router),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tapOn(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  testWidgets('needs a rating before sending', (tester) async {
    await open(tester);
    expect(
      find.text('Comment s\'est passée la course avec Koffi ?'),
      findsOneWidget,
    );
    final button = tester.widget<FilledButton>(
      find.byKey(const Key('send-rating')),
    );
    expect(button.onPressed, isNull);
    expect(find.text('Choisissez une note'), findsOneWidget);
  });

  testWidgets('5 stars, tags and a tip', (tester) async {
    await open(tester);
    await tapOn(tester, find.byKey(const Key('star-5')));
    expect(find.text('Excellent !'), findsOneWidget);
    expect(find.text('Qu\'avez-vous apprécié ?'), findsOneWidget);

    await tapOn(tester, find.text('Ponctuel'));
    await tapOn(tester, find.byKey(const Key('tip-1000')));
    expect(
      find.text('Envoyer + pourboire ${formatFcfa(1000)}'),
      findsOneWidget,
    );

    await tapOn(tester, find.byKey(const Key('send-rating')));
    expect(find.text('Merci !'), findsOneWidget);
    expect(sent!.stars, 5);
    expect(sent!.tags, ['Ponctuel']);
    expect(sent!.tip, 1000);
  });

  testWidgets('a low rating asks what went wrong, no tip', (tester) async {
    await open(tester);
    await tapOn(tester, find.byKey(const Key('star-2')));
    expect(find.text('Qu\'est-ce qui n\'a pas été ?'), findsOneWidget);
    expect(find.text('Marchandise abîmée'), findsOneWidget);
    expect(find.byKey(const Key('tip-500')), findsNothing);

    await tapOn(tester, find.byKey(const Key('send-rating')));
    expect(find.textContaining('Notre équipe va examiner'), findsOneWidget);
  });

  testWidgets('"Plus tard" goes home', (tester) async {
    await open(tester);
    await tapOn(tester, find.text('Plus tard'));
    expect(find.text('accueil'), findsOneWidget);
  });
}
