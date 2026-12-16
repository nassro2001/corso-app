import 'package:corso_client/src/location/location_service.dart';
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
  }) async {
    tester.view.physicalSize = const Size(390, 844) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final router = buildRouter(
      auth: FakeAuthService(latency: Duration.zero),
      profiles: FakeProfileService(latency: Duration.zero),
      draft: draft,
      location: location,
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
}
