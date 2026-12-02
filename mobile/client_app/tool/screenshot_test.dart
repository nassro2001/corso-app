// Capture d'écran d'un écran de l'appli, avec les vraies polices.
//   flutter test tool/screenshot_test.dart
// Les images sont écrites dans build/screenshots/.
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:corso_client/src/auth/code_screen.dart';
import 'package:corso_client/src/order/order_draft.dart';
import 'package:corso_client/src/order/trip.dart';
import 'package:corso_client/src/router.dart';
import 'package:corso_core/corso_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _loadFonts() async {
  const dir = '../packages/corso_core/assets/fonts';
  for (final (family, file) in const [
    ('packages/corso_core/Manrope', 'Manrope.ttf'),
    ('packages/corso_core/Saira', 'Saira.ttf'),
    ('packages/corso_core/SairaItalic', 'Saira-Italic.ttf'),
    ('MaterialIcons', null),
  ]) {
    final loader = FontLoader(family);
    final path = file == null
        ? '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf'
        : '$dir/$file';
    loader.addFont(
      Future.value(File(path).readAsBytesSync().buffer.asByteData()),
    );
    await loader.load();
  }
}

void main() {
  // (nom, écran ouvert par-dessus l'Accueil, hauteur, `extra`)
  for (final (name, location, height, extra) in const [
    // Grand texte (réglage Accessibilité de l'iPhone, 200 %).
    ('accueil-texte-xl', null, 844.0, 'xl'),
    ('demande-texte-xl', '/demande', 844.0, 'xl'),
    ('offres-texte-xl', '/offres', 844.0, 'xl'),
    ('connexion-texte-xl', '/connexion', 844.0, 'xl'),
    ('accueil', null, 844.0, null),
    ('accueil-petit', null, 740.0, null),
    ('adresse', '/adresse', 844.0, null),
    ('adresse-choisie', '/adresse', 844.0, 'port'),
    ('demande', '/demande', 1200.0, null),
    ('offres', '/offres', 844.0, null),
    ('bon-retour', '/bon-retour', 844.0, null),
    ('connexion', '/connexion', 844.0, null),
    ('code', '/code', 844.0, 'code'),
  ]) {
    testWidgets('screenshot $name', (tester) async {
      await tester.runAsync(_loadFonts);
      tester.view.physicalSize = Size(390, height) * 2;
      tester.view.devicePixelRatio = 2;
      tester.view.padding = const FakeViewPadding(top: 48, bottom: 32);
      addTearDown(tester.view.reset);
      final profiles = FakeProfileService(latency: Duration.zero)
        ..saved = const CustomerProfile(
          firstName: 'Awa',
          lastName: 'Koné',
          type: CustomerType.individual,
        );
      final router = buildRouter(
        auth: FakeAuthService(latency: Duration.zero)
          ..verifiedContact = '0708123456',
        draft: OrderDraft()
          ..setDestination(FakePlaceSearch().byId('port')!)
          ..goods = GoodsType.furniture
          ..vehicle = VehicleCategory.truck3_5t,
        profiles: profiles,
        initialLocation: '/accueil',
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        RepaintBoundary(
          key: const Key('shot'),
          child: MaterialApp.router(
            debugShowCheckedModeBanner: false,
            theme: corsoTheme(),
            routerConfig: router,
            builder: extra == 'xl'
                ? (context, child) => MediaQuery(
                    data: MediaQuery.of(
                      context,
                    ).copyWith(textScaler: const TextScaler.linear(2.0)),
                    child: child!,
                  )
                : null,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      if (location != null) {
        router.push(
          location,
          extra: extra == 'code'
              ? const CodeRequest(
                  channel: LoginChannel.sms,
                  destination: '0708123456',
                )
              : extra == 'xl'
              ? null
              : extra,
        );
      }
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await _capture(tester, name);
    });
  }

  // Course : recherche, transporteur trouvé, puis chaque étape du suivi.
  testWidgets('screenshot course', (tester) async {
    await tester.runAsync(_loadFonts);
    tester.view.physicalSize = const Size(390, 844) * 2;
    tester.view.devicePixelRatio = 2;
    tester.view.padding = const FakeViewPadding(top: 48, bottom: 32);
    addTearDown(tester.view.reset);
    final draft = OrderDraft()
      ..setDestination(FakePlaceSearch().byId('port')!)
      ..goods = GoodsType.furniture
      ..vehicle = VehicleCategory.truck3_5t;
    final trip = TripController(
      searchDuration: const Duration(minutes: 5),
      legDuration: const Duration(minutes: 5),
      paymentDuration: const Duration(minutes: 5),
      random: math.Random(4729),
    );
    addTearDown(trip.dispose);
    final router = buildRouter(
      auth: FakeAuthService(latency: Duration.zero),
      profiles: FakeProfileService(latency: Duration.zero),
      draft: draft,
      trip: trip,
      initialLocation: '/accueil',
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      RepaintBoundary(
        key: const Key('shot'),
        child: MaterialApp.router(
          debugShowCheckedModeBanner: false,
          theme: corsoTheme(),
          routerConfig: router,
        ),
      ),
    );
    Future<void> settle() async {
      for (var i = 0; i < 15; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    trip.start(
      draft,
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
    router.push('/recherche');
    await settle();
    await _capture(tester, 'recherche');
    trip.skip();
    await settle();
    await _capture(tester, 'recherche-trouve');
    router.push('/suivi');
    await settle();
    await _capture(tester, 'suivi');
    for (final name in ['suivi-paiement', 'suivi-confirmation']) {
      trip.skip();
      await settle();
      await _capture(tester, name);
    }
    trip.skip();
    await settle();
    await _capture(tester, 'suivi-livraison');
    trip.skip();
    await settle();
    await _capture(tester, 'suivi-livre');
    router.push('/notation');
    await settle();
    await _capture(tester, 'notation');
    for (final finder in [
      find.byKey(const Key('star-5')),
      find.text('Ponctuel'),
      find.byKey(const Key('tip-1000')),
    ]) {
      await tester.ensureVisible(finder);
      await settle();
      await tester.tap(finder);
      await settle();
    }
    await _capture(tester, 'notation-5');
    await tester.tap(find.byKey(const Key('send-rating')));
    await settle();
    await _capture(tester, 'notation-merci');
  });
}

Future<void> _capture(WidgetTester tester, String name) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(const Key('shot')),
  );
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 2);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    File('build/screenshots/$name.png')
      ..parent.createSync(recursive: true)
      ..writeAsBytesSync(png!.buffer.asUint8List());
  });
}
