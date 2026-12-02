// Maquettes à valider (écrans pas encore reliés à l'appli), avec les vraies
// polices et des données d'exemple.
//   flutter test tool/maquettes_test.dart
// Les images sont écrites dans build/screenshots/maquette-*.png.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:corso_client/src/order/goods_screen.dart';
import 'package:corso_client/src/order/offers_screen.dart';
import 'package:corso_core/corso_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _loadFonts() async {
  const dir = '../packages/corso_core/assets/fonts';
  final root = Platform.environment['FLUTTER_ROOT'];
  for (final (family, path) in [
    ('packages/corso_core/Manrope', '$dir/Manrope.ttf'),
    ('packages/corso_core/Saira', '$dir/Saira.ttf'),
    (
      'MaterialIcons',
      '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    ),
  ]) {
    final loader = FontLoader(family)
      ..addFont(Future.value(File(path).readAsBytesSync().buffer.asByteData()));
    await loader.load();
  }
}

// Noms, notes et prix inventés, pour la maquette seulement.
const _offers = [
  CarrierOffer(
    id: 'a',
    firstName: 'Koffi',
    name: 'Koffi Yao',
    rating: 4.8,
    trips: 312,
    vehicle: VehicleCategory.truck3_5t,
    pickupMinutes: 25,
    transport: 23000,
    handling: 6000,
    waitingPer15Min: 1000,
  ),
  CarrierOffer(
    id: 'b',
    firstName: 'Trans Lagune',
    name: 'Trans Lagune',
    rating: 4.9,
    trips: 845,
    vehicle: VehicleCategory.truck5t,
    pickupMinutes: 40,
    transport: 28500,
    handling: 5000,
    waitingPer15Min: 1500,
  ),
  CarrierOffer(
    id: 'c',
    firstName: 'Aminata',
    name: 'Aminata Traoré',
    rating: 4.6,
    trips: 97,
    vehicle: VehicleCategory.truck3_5t,
    pickupMinutes: 15,
    transport: 24500,
    handling: 7000,
    waitingPer15Min: 1000,
  ),
];

void main() {
  const goodsChosen = GoodsScreen(
    initialType: GoodsType.furniture,
    initialWeight: VehicleCategory.truck3_5t,
    initialHelpers: 2,
    photos: [
      ColoredBox(
        color: Color(0xFFD9D2C7),
        child: Icon(Icons.chair_rounded, size: 40, color: Colors.white),
      ),
      ColoredBox(
        color: Color(0xFFC3CCD3),
        child: Icon(Icons.bed_rounded, size: 40, color: Colors.white),
      ),
    ],
  );
  const offersChosen = OffersScreen(
    offers: _offers,
    route: 'Marcory → Port autonome, Vridi',
    summary: 'Meubles · 3,5\u00A0t · maintenant · 2\u00A0personnes',
    initialChoice: 'a',
  );
  const offersOpen = OffersScreen(
    offers: _offers,
    route: 'Marcory → Port autonome, Vridi',
    summary: 'Meubles · 3,5\u00A0t · maintenant · 2\u00A0personnes',
  );

  for (final (name, screen, scale) in const [
    ('marchandise-vide', GoodsScreen(), 1.0),
    ('marchandise', goodsChosen, 1.0),
    ('marchandise-xl', goodsChosen, 2.0),
    ('offres', offersOpen, 1.0),
    ('offres-choisie', offersChosen, 1.0),
    ('offres-xl', offersChosen, 2.0),
  ]) {
    testWidgets('maquette $name', (tester) async {
      await tester.runAsync(_loadFonts);
      // Écran entier (déroulé) pour « Votre demande ».
      final height = name == 'marchandise' ? 1290.0 : 844.0;
      tester.view.physicalSize = Size(390, height) * 2;
      tester.view.devicePixelRatio = 2;
      tester.view.padding = const FakeViewPadding(top: 94, bottom: 68);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        RepaintBoundary(
          key: const Key('shot'),
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: corsoTheme(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: screen,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(const Key('shot')),
      );
      await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 2);
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        File('build/screenshots/maquette-$name.png')
          ..createSync(recursive: true)
          ..writeAsBytesSync(data!.buffer.asUint8List());
      });
    });
  }
}
