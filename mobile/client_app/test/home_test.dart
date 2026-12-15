import 'package:corso_client/src/location/location_service.dart';
import 'package:corso_client/src/router.dart';
import 'package:corso_core/corso_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> openHome(WidgetTester tester, {LatLng? gps}) async {
    tester.view.physicalSize = const Size(390, 844) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final profiles = FakeProfileService(latency: Duration.zero)
      ..saved = const CustomerProfile(
        firstName: 'Awa',
        lastName: 'Koné',
        type: CustomerType.individual,
      );
    final router = buildRouter(
      auth: FakeAuthService(latency: Duration.zero),
      profiles: profiles,
      location: FakeLocationService(gps),
      initialLocation: '/accueil',
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(theme: corsoTheme(), routerConfig: router),
    );
    // La carte anime en boucle la position : pas de pumpAndSettle, on avance
    // image par image le temps que les entrées animées se terminent.
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('greets the customer and asks where to deliver', (tester) async {
    await openHome(tester);
    expect(find.text('Awa'), findsOneWidget);
    expect(find.text('AK'), findsOneWidget);
    expect(find.text('Où livrer ?'), findsOneWidget);
    // Le véhicule se choisit avec le poids, dans la demande.
    expect(find.text('Choisir un véhicule'), findsNothing);
  });

  testWidgets('pill bar switches tabs', (tester) async {
    await openHome(tester);
    await tester.tap(find.byKey(const ValueKey('tab-Courses')));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Vos courses'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('tab-Accueil')));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Où livrer ?'), findsOneWidget);
  });

  testWidgets('the map opens full screen and uses the GPS position', (
    tester,
  ) async {
    // Yopougon.
    await openHome(tester, gps: const LatLng(5.3364, -4.079));
    expect(find.text('Ma position actuelle'), findsOneWidget);

    await tester.tap(find.byKey(const Key('map-expand')));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byTooltip('Fermer la carte'), findsOneWidget);
    expect(find.text('Ma position actuelle'), findsOneWidget);
    expect(find.text('Où livrer ?'), findsOneWidget);

    await tester.tap(find.byTooltip('Fermer la carte'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byKey(const Key('map-expand')), findsOneWidget);
  });
}
