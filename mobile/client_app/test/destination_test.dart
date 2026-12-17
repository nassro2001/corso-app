import 'package:corso_client/src/location/location_service.dart';
import 'package:corso_client/src/location/map_pick_screen.dart';
import 'package:corso_client/src/order/order_draft.dart';
import 'package:corso_client/src/router.dart';
import 'package:corso_core/corso_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> open(
    WidgetTester tester, {
    Object? extra,
    OrderDraft? draft,
    LocationService location = const FakeLocationService(),
    RouteService? routes,
  }) async {
    tester.view.physicalSize = const Size(390, 844) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final router = buildRouter(
      auth: FakeAuthService(latency: Duration.zero),
      profiles: FakeProfileService(latency: Duration.zero),
      draft: draft,
      location: location,
      routes: routes,
      initialLocation: '/accueil',
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(theme: corsoTheme(), routerConfig: router),
    );
    await tester.pump(const Duration(milliseconds: 300));
    router.push('/adresse', extra: extra);
    for (var i = 0; i < 15; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('shows saved and recent places', (tester) async {
    await open(tester);
    expect(find.text('Où livrer ?'), findsOneWidget);
    expect(find.text('Entrepôt Yopougon'), findsOneWidget);
    expect(find.text('Riviera 3'), findsOneWidget);
    expect(find.text('Continuer'), findsNothing);
  });

  testWidgets('search, pick, then the panel slides up', (tester) async {
    await open(tester);
    await tester.enterText(find.byKey(const Key('destination-input')), 'vridi');
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Vridi Canal'), findsOneWidget);
    final canal = FakePlaceSearch().byId('canal')!;
    expect(find.text(canal.kmLabel), findsOneWidget);

    await tester.tap(find.text('Vridi Canal'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Continuer'), findsOneWidget);
    expect(find.text(canal.minutesLabel), findsOneWidget);
  });

  testWidgets('the real route replaces the estimate, with the traffic', (
    tester,
  ) async {
    final routes = FakeRouteService(latency: const Duration(milliseconds: 400));
    await open(tester, extra: 'port', routes: routes);
    // Pas encore de trajet réel : l'estimation reste affichée.
    final port = FakePlaceSearch().byId('port')!;
    final route = await FakeRouteService().route(
      defaultPickup,
      port.position!,
    );
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text(route.durationLabel), findsOneWidget);
    expect(find.text(route.kmLabel), findsOneWidget);
    expect(find.text(port.kmLabel), findsNothing);
    if (route.congested) {
      expect(find.byKey(const Key('traffic-note')), findsOneWidget);
      expect(
        find.textContaining('${route.trafficDelayMin} min de bouchons'),
        findsOneWidget,
      );
    }
  });

  testWidgets('without the server, the estimate stays', (tester) async {
    await open(tester, extra: 'port', routes: FakeRouteService(fails: true));
    final port = FakePlaceSearch().byId('port')!;
    expect(find.text(port.kmLabel), findsOneWidget);
    expect(find.text(port.minutesLabel), findsOneWidget);
    expect(find.byKey(const Key('traffic-note')), findsNothing);
    expect(find.text('Continuer'), findsOneWidget);
  });

  testWidgets('no result gives a hint', (tester) async {
    await open(tester);
    await tester.enterText(find.byKey(const Key('destination-input')), 'zzz');
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Aucune adresse trouvée'), findsOneWidget);
  });

  testWidgets('a shortcut opens with the place already chosen', (tester) async {
    await open(tester, extra: 'port');
    expect(find.text('Continuer'), findsOneWidget);
    expect(find.text(FakePlaceSearch().byId('port')!.kmLabel), findsOneWidget);
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('the pickup can be changed to a saved place', (tester) async {
    final draft = OrderDraft();
    await open(tester, extra: 'port', draft: draft);
    await tester.tap(find.text('Modifier'));
    await settle(tester);
    expect(find.text('Où charger ?'), findsOneWidget);
    expect(find.text('Actuellement : Zone 4, Marcory'), findsOneWidget);

    await tester.tap(find.text('Entrepôt Yopougon'));
    await settle(tester);
    expect(find.text('Où livrer ?'), findsOneWidget);
    expect(find.text('Entrepôt Yopougon'), findsOneWidget);
    expect(draft.pickupChosen, isTrue);
    expect(draft.pickup, FakePlaceSearch().byId('ziyop')!.position);
    // Distance recalculée depuis Yopougon.
    final port = FakePlaceSearch().byId('port')!.from(draft.pickup);
    expect(find.text(port.kmLabel), findsOneWidget);
  });

  testWidgets('the pickup can be searched', (tester) async {
    final draft = OrderDraft();
    await open(tester, draft: draft);
    await tester.tap(find.text('Modifier'));
    await settle(tester);
    await tester.enterText(find.byKey(const Key('pickup-input')), 'vridi');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Vridi Canal'));
    await settle(tester);
    expect(draft.pickupLabel, 'Vridi Canal');
  });

  testWidgets('my position, or a message when it is unknown', (tester) async {
    final draft = OrderDraft();
    await open(tester, draft: draft);
    await tester.tap(find.text('Modifier'));
    await settle(tester);
    await tester.tap(find.byKey(const Key('pickup-my-position')));
    await settle(tester);
    expect(find.textContaining('Position introuvable'), findsOneWidget);
    expect(find.text('Où charger ?'), findsOneWidget);
  });

  testWidgets('a chosen pickup is not replaced by the GPS', (tester) async {
    final draft = OrderDraft()..setPickup(FakePlaceSearch().byId('adjame')!);
    final adjame = draft.pickup;
    await open(
      tester,
      draft: draft,
      location: const FakeLocationService(LatLng(5.30, -4.00)),
    );
    expect(draft.pickup, adjame);
    expect(draft.pickupLabel, FakePlaceSearch().byId('adjame')!.name);
  });

  testWidgets('my position replaces a chosen place', (tester) async {
    final draft = OrderDraft()..setPickup(FakePlaceSearch().byId('adjame')!);
    await open(
      tester,
      draft: draft,
      location: const FakeLocationService(LatLng(5.30, -4.00)),
    );
    await tester.tap(find.text('Modifier'));
    await settle(tester);
    await tester.tap(find.byKey(const Key('pickup-my-position')));
    await settle(tester);
    expect(draft.pickupLabel, 'Ma position actuelle');
    expect(draft.pickup, const LatLng(5.30, -4.00));
  });

  testWidgets('the destination can be placed on the map', (tester) async {
    final draft = OrderDraft();
    await open(tester, draft: draft);
    await tester.tap(find.text('Choisir sur la carte'));
    await settle(tester);
    expect(
      find.text('Placez le repère sur le lieu de livraison'),
      findsOneWidget,
    );
    // Le point de départ (Zone 4) est nommé d'après le lieu le plus proche.
    final first = tester
        .widget<Text>(find.byKey(const Key('map-pick-address')))
        .data!;
    expect(first, startsWith('Près de '));

    // La carte glisse : le bouton attend l'adresse du nouveau point.
    await tester.drag(
      find.byKey(const Key('map-pick-surface')),
      const Offset(-300, 400),
    );
    await settle(tester);
    expect(find.text('Livrer ici'), findsOneWidget);
    await tester.tap(find.byKey(const Key('map-pick-confirm')));
    await settle(tester);

    expect(find.text('Où livrer ?'), findsOneWidget);
    expect(find.text('Continuer'), findsOneWidget);
    await tester.tap(find.text('Continuer'));
    await settle(tester);
    expect(draft.destination!.id, startsWith('carte:'));
    expect(draft.destination!.position, isNot(defaultPickup));
  });

  testWidgets('the pickup can be placed on the map', (tester) async {
    final draft = OrderDraft();
    await open(tester, draft: draft);
    await tester.tap(find.text('Modifier'));
    await settle(tester);
    await tester.tap(find.byKey(const Key('pickup-on-map')));
    await settle(tester);
    expect(find.text('Charger ici'), findsOneWidget);
    await tester.drag(
      find.byKey(const Key('map-pick-surface')),
      const Offset(200, -200),
    );
    await settle(tester);
    await tester.tap(find.byKey(const Key('map-pick-confirm')));
    await settle(tester);
    expect(find.text('Où livrer ?'), findsOneWidget);
    expect(draft.pickupChosen, isTrue);
    expect(draft.pickupLabel, startsWith('Près de '));
    expect(draft.pickup, isNot(defaultPickup));
  });

  testWidgets('a map point without address can still be used', (tester) async {
    final draft = OrderDraft();
    tester.view.physicalSize = const Size(390, 844) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final router = buildRouter(
      auth: FakeAuthService(latency: Duration.zero),
      profiles: FakeProfileService(latency: Duration.zero),
      places: _NoAddress(),
      draft: draft,
      initialLocation: '/accueil',
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(theme: corsoTheme(), routerConfig: router),
    );
    await settle(tester);
    router.push(
      '/carte/choisir',
      extra: (MapPickPurpose.destination, defaultPickup),
    );
    await settle(tester);
    expect(find.text('Point choisi sur la carte'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('map-pick-confirm')))
          .onPressed,
      isNotNull,
    );

    // Hors de Côte d'Ivoire : pas de bouton.
    router.pop();
    await settle(tester);
    router.push(
      '/carte/choisir',
      extra: (MapPickPurpose.destination, const LatLng(5.6, -0.19)),
    );
    await settle(tester);
    expect(find.text('Hors zone'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('map-pick-confirm')))
          .onPressed,
      isNull,
    );
  });
}

class _NoAddress extends FakePlaceSearch {
  @override
  Future<Place> reverse(LatLng at) async => throw const ApiException(
    statusCode: 503,
    code: 'RECHERCHE_INDISPONIBLE',
    message: 'Indisponible',
  );
}
