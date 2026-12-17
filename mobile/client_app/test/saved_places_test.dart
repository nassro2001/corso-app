import 'package:corso_client/src/order/order_draft.dart';
import 'package:corso_client/src/order/trip.dart';
import 'package:corso_client/src/router.dart';
import 'package:corso_core/corso_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Compte › Adresses enregistrées : ajouter, renommer, supprimer.
void main() {
  late FakePlaceSearch places;
  late TripController trip;

  // L'accueil a des cartes animées en boucle : on avance le temps par pas.
  Future<void> wait(WidgetTester tester, [int ms = 600]) async {
    for (var i = 0; i < ms ~/ 100; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> openAccount(WidgetTester tester, {double textScale = 1}) async {
    tester.view.physicalSize = const Size(390, 844) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    places = FakePlaceSearch();
    trip = TripController();
    final router = buildRouter(
      auth: FakeAuthService(latency: Duration.zero, loggedIn: true),
      profiles: FakeProfileService(latency: Duration.zero)
        ..saved = const CustomerProfile(
          firstName: 'Awa',
          lastName: 'Koné',
          type: CustomerType.individual,
        ),
      places: places,
      draft: OrderDraft(),
      trip: trip,
      initialLocation: '/accueil',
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
    await tester.tap(find.byKey(const ValueKey('tab-Compte')));
    await wait(tester);
  }

  Future<void> stop(WidgetTester tester) async {
    trip.dispose();
    await tester.pumpWidget(const SizedBox());
  }

  Future<void> tapOn(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await wait(tester, 300);
    await tester.tap(f);
    await wait(tester);
  }

  testWidgets('adds an address found by search, named in one tap', (
    tester,
  ) async {
    await openAccount(tester);
    expect(find.text('Entrepôt Yopougon'), findsOneWidget);
    await tapOn(tester, find.byKey(const Key('add-saved-place')));
    expect(find.text('Nouvelle adresse'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('saved-search')), 'riviera');
    await wait(tester);
    await tester.tap(find.byKey(const Key('saved-result-riviera')));
    await wait(tester);
    expect(find.byKey(const Key('saved-place-name')), findsOneWidget);
    final save = find.byKey(const Key('saved-save'));
    expect(tester.widget<FilledButton>(save).onPressed, isNull);

    await tester.tap(find.byKey(const Key('saved-name-Maison')));
    await wait(tester, 200);
    await tester.tap(save);
    await wait(tester);
    expect(find.text('Compte'), findsOneWidget);
    expect(places.saved.last.label, 'Maison');
    expect(places.saved.last.position, isNotNull);
    expect(find.text('Maison'), findsOneWidget);
    await stop(tester);
  });

  testWidgets('renames, then deletes after confirmation', (tester) async {
    await openAccount(tester);
    await tapOn(tester, find.byKey(const Key('saved-ziyop')));
    await tester.tap(find.byKey(const Key('saved-rename')));
    await wait(tester);
    await tester.enterText(
      find.byKey(const Key('saved-rename-field')),
      'Dépôt',
    );
    await tester.tap(find.text('Enregistrer'));
    await wait(tester);
    expect(find.text('Dépôt'), findsOneWidget);
    expect(find.text('Entrepôt Yopougon'), findsNothing);

    await tapOn(tester, find.byKey(const Key('saved-ziyop')));
    await tester.tap(find.byKey(const Key('saved-delete')));
    await wait(tester);
    // Annuler ne supprime rien.
    await tester.tap(find.text('Annuler'));
    await wait(tester);
    expect(places.saved, hasLength(2));

    await tapOn(tester, find.byKey(const Key('saved-ziyop')));
    await tester.tap(find.byKey(const Key('saved-delete')));
    await wait(tester);
    await tester.tap(find.text('Supprimer').last);
    await wait(tester);
    expect(find.text('Dépôt'), findsNothing);
    expect(places.saved.map((p) => p.id), ['port']);
    await stop(tester);
  });

  testWidgets('holds at 200 % text', (tester) async {
    await openAccount(tester, textScale: 2);
    await tapOn(tester, find.byKey(const Key('add-saved-place')));
    await tester.enterText(find.byKey(const Key('saved-search')), 'riviera');
    await wait(tester);
    await tester.tap(find.byKey(const Key('saved-result-riviera')));
    await wait(tester);
    expect(tester.takeException(), isNull);
    await stop(tester);
  });
}
