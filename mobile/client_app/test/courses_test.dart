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
}
