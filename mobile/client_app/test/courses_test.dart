import 'package:corso_client/src/order/order_draft.dart';
import 'package:corso_client/src/order/trip.dart';
import 'package:corso_client/src/router.dart';
import 'package:corso_core/corso_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Commande réelle (faux serveur) : « Commander » crée la course, l'onglet
/// Courses la liste, « Annuler la demande » l'annule sur le serveur.
void main() {
  late FakeCourseService courses;
  late TripController trip;

  // Cartes animées en boucle : on avance le temps par pas.
  Future<void> wait(WidgetTester tester, [int ms = 600]) async {
    for (var i = 0; i < ms ~/ 100; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> open(WidgetTester tester, String location) async {
    tester.view.physicalSize = const Size(390, 844) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    trip = TripController(
      searchDuration: const Duration(minutes: 5),
      paymentDuration: const Duration(seconds: 1),
      legDuration: const Duration(seconds: 2),
    );
    final router = buildRouter(
      auth: FakeAuthService(latency: Duration.zero, loggedIn: true),
      profiles: FakeProfileService(latency: Duration.zero)
        ..saved = const CustomerProfile(
          firstName: 'Awa',
          lastName: 'Koné',
          type: CustomerType.individual,
        ),
      courses: courses,
      draft: OrderDraft()
        ..setDestination(FakePlaceSearch().byId('port')!)
        ..goods = GoodsType.furniture
        ..vehicle = VehicleCategory.truck3_5t,
      trip: trip,
      initialLocation: location,
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(theme: corsoTheme(), routerConfig: router),
    );
    await wait(tester, 600);
  }

  Future<void> stop(WidgetTester tester) async {
    trip.dispose();
    await tester.pumpWidget(const SizedBox());
  }

  setUp(() => courses = FakeCourseService());

  testWidgets('empty Courses tab invites to order', (tester) async {
    await open(tester, '/accueil');
    await tester.tap(find.byKey(const ValueKey('tab-Courses')));
    await wait(tester);
    expect(find.text('Aucune commande pour l\'instant'), findsOneWidget);
    expect(find.byKey(const Key('courses-order')), findsOneWidget);
    await stop(tester);
  });

  testWidgets('ordering creates the course, listed with its code', (
    tester,
  ) async {
    await open(tester, '/offres');
    await tester.tap(find.text('Koffi Yao'));
    await wait(tester);
    await tester.tap(find.byKey(const Key('order-button')));
    await wait(tester);
    final mine = await courses.mine();
    expect(mine, hasLength(1));
    expect(mine.single.state, CourseState.searching);
    expect(trip.courseId, mine.single.id);
    expect(trip.deliveryCode, mine.single.deliveryCode);
    await stop(tester);

    await open(tester, '/accueil');
    await tester.tap(find.byKey(const ValueKey('tab-Courses')));
    await wait(tester);
    expect(find.text('Port autonome, Vridi'), findsWidgets);
    expect(find.textContaining('Koffi Yao · '), findsOneWidget);
    expect(find.text('En attente du transporteur'), findsOneWidget);
    expect(
      find.textContaining(mine.single.deliveryCode, findRichText: true),
      findsOneWidget,
    );
    await stop(tester);
  });

  testWidgets('cancelling the search cancels the course on the server', (
    tester,
  ) async {
    await open(tester, '/offres');
    await tester.tap(find.text('Koffi Yao'));
    await wait(tester);
    await tester.tap(find.byKey(const Key('order-button')));
    await wait(tester);
    await tester.tap(find.text('Annuler la demande'));
    await wait(tester, 400);
    await tester.tap(find.widgetWithText(TextButton, 'Annuler la demande'));
    await wait(tester);
    expect((await courses.mine()).single.state, CourseState.cancelled);
    await stop(tester);
  });

  testWidgets(
    'a course opens its detail, with its code, and can be cancelled',
    (tester) async {
      await open(tester, '/offres');
      await tester.tap(find.text('Koffi Yao'));
      await wait(tester);
      await tester.tap(find.byKey(const Key('order-button')));
      await wait(tester);
      final course = (await courses.mine()).single;
      await stop(tester);

      // Appli rouverte : l'Accueil rappelle la course en cours.
      await open(tester, '/accueil');
      expect(find.byKey(const Key('active-course')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('tab-Courses')));
      await wait(tester);
      await tester.tap(find.byKey(Key('course-${course.id}')));
      await wait(tester);
      expect(find.byKey(Key('course-sheet-${course.id}')), findsOneWidget);
      expect(find.text('Code de livraison'), findsOneWidget);
      expect(find.text('Koffi Yao · Camion 3,5 t'), findsOneWidget);

      await tester.tap(find.byKey(const Key('course-cancel')));
      await wait(tester, 400);
      await tester.tap(find.widgetWithText(TextButton, 'Annuler la course'));
      await wait(tester);
      expect((await courses.mine()).single.state, CourseState.cancelled);
      expect(find.byKey(Key('course-sheet-${course.id}')), findsNothing);
      expect(find.text('Annulée'), findsOneWidget);
      await stop(tester);
    },
  );

  testWidgets(
    'after paying, back goes home and the course cannot be cancelled',
    (tester) async {
      await open(tester, '/offres');
      await tester.tap(find.text('Koffi Yao'));
      await wait(tester);
      await tester.tap(find.byKey(const Key('order-button')));
      await wait(tester);
      trip.skip(); // transporteur trouvé
      await wait(tester);
      await tester.tap(find.byKey(const Key('follow-trip')));
      await wait(tester);
      trip.skip(); // arrivé au chargement
      await wait(tester);
      await tester.tap(find.byKey(const Key('pay-button')));
      await wait(tester);
      expect(trip.canCancel, isFalse);

      // Retour système depuis le suivi : l'Accueil, pas l'écran de commande.
      await tester.binding.handlePopRoute();
      await wait(tester);
      expect(
        find.text('Qu\'est-ce qu\'on transporte aujourd\'hui ?'),
        findsOneWidget,
      );
      expect(find.text('Annuler la course'), findsNothing);

      // Depuis le bandeau : on revoit la course, sans pouvoir l'annuler.
      await tester.tap(find.byKey(const Key('active-course')));
      await wait(tester);
      expect(find.byKey(const Key('course-follow')), findsOneWidget);
      expect(find.byKey(const Key('course-cancel')), findsNothing);
      await stop(tester);
    },
  );

  testWidgets('ongoing courses come first in the list', (tester) async {
    CarrierOffer offer(String name) => CarrierOffer.fromJson({
      'id': name,
      'carrier': {'name': name, 'shortName': name, 'rating': 4.5, 'trips': 9},
      'vehicle': 'PICKUP',
      'pickupMinutes': 12,
      'transport': 9000,
      'handling': 0,
      'price': 9000,
      'waitingPer15Min': 500,
    });
    final port = FakePlaceSearch().byId('port')!;
    await courses.order(
      offer: offer('Awa'),
      pickupLabel: 'A',
      destination: port,
    );
    final newer = await courses.order(
      offer: offer('Bakary'),
      pickupLabel: 'B',
      destination: port,
    );
    await courses.cancel(newer.id);

    await open(tester, '/accueil');
    await tester.tap(find.byKey(const ValueKey('tab-Courses')));
    await wait(tester);
    // La course annulée est la plus récente, mais celle en cours passe devant.
    final ongoing = tester.getTopLeft(find.textContaining('Awa'));
    final cancelled = tester.getTopLeft(find.textContaining('Bakary'));
    expect(ongoing.dy, lessThan(cancelled.dy));
    await stop(tester);
  });

  testWidgets(
    'Payments lists what is still to pay, Account edits the profile',
    (tester) async {
      await courses.order(
        offer: CarrierOffer.fromJson({
          'id': 'o',
          'carrier': {
            'name': 'Awa',
            'shortName': 'Awa',
            'rating': 4.5,
            'trips': 9,
          },
          'vehicle': 'PICKUP',
          'pickupMinutes': 12,
          'transport': 9000,
          'handling': 0,
          'price': 9000,
          'waitingPer15Min': 500,
        }),
        pickupLabel: 'A',
        destination: FakePlaceSearch().byId('port')!,
      );
      await open(tester, '/accueil');

      await tester.tap(find.byKey(const ValueKey('tab-Paiements')));
      await wait(tester);
      expect(find.text('À payer au chargement'), findsOneWidget);
      expect(find.text(formatFcfa(0)), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('tab-Compte')));
      await wait(tester);
      expect(find.text('Awa Koné'), findsOneWidget);
      await tester.tap(find.byKey(const Key('profile-edit')));
      await wait(tester);
      await tester.enterText(find.widgetWithText(TextField, 'Prénom'), 'Aya');
      await tester.tap(find.byKey(const Key('profile-save')));
      await wait(tester);
      expect(find.text('Aya Koné'), findsOneWidget);
      await stop(tester);
    },
  );
}
