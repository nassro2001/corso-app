import 'package:corso_client/src/router.dart';
import 'package:corso_core/corso_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> open(WidgetTester tester, {Object? extra}) async {
    tester.view.physicalSize = const Size(390, 844) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final router = buildRouter(
      auth: FakeAuthService(latency: Duration.zero),
      profiles: FakeProfileService(latency: Duration.zero),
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
    expect(find.text('Voir le prix fixe'), findsNothing);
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
    expect(find.text('Voir le prix fixe'), findsOneWidget);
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
    expect(find.text('Voir le prix fixe'), findsOneWidget);
    expect(find.text(FakePlaceSearch().byId('port')!.kmLabel), findsOneWidget);
  });
}
