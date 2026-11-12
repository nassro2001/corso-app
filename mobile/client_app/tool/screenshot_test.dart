// Capture d'écran d'un écran de l'appli, avec les vraies polices.
//   flutter test tool/screenshot_test.dart
// Les images sont écrites dans build/screenshots/.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:corso_client/src/order/order_draft.dart';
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
    ('accueil', null, 844.0, null),
    ('accueil-petit', null, 740.0, null),
    ('adresse', '/adresse', 844.0, null),
    ('adresse-choisie', '/adresse', 844.0, 'port'),
    ('devis', '/devis', 844.0, null),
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
        draft: OrderDraft()..setDestination(FakePlaceSearch().byId('port')!),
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
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      if (location != null) router.push(location, extra: extra);
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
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
    });
  }
}
