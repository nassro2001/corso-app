import 'package:corso_client/src/order/order_draft.dart';
import 'package:corso_client/src/order/trip.dart';
import 'package:corso_client/src/router.dart';
import 'package:corso_client/src/settings/appearance.dart';
import 'package:corso_core/corso_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Mode sombre : l'appli suit le réglage du téléphone, sans interrupteur.
void main() {
  Future<void> wait(WidgetTester tester, [int ms = 600]) async {
    for (var i = 0; i < ms ~/ 100; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  tearDown(() => CorsoPalette.current = CorsoPalette.light);

  testWidgets('les onglets passent en sombre puis reviennent en clair', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

    final trip = TripController();
    final router = buildRouter(
      auth: FakeAuthService(latency: Duration.zero, loggedIn: true),
      profiles: FakeProfileService(latency: Duration.zero)
        ..saved = const CustomerProfile(
          firstName: 'Awa',
          lastName: 'Koné',
          type: CustomerType.individual,
        ),
      places: FakePlaceSearch(),
      draft: OrderDraft(),
      trip: trip,
      initialLocation: '/accueil',
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(
        theme: corsoTheme(),
        darkTheme: corsoTheme(CorsoPalette.dark),
        routerConfig: router,
        builder: (context, child) => CorsoAppearance(child: child!),
      ),
    );
    await wait(tester);

    for (final tab in ['Courses', 'Paiements', 'Compte', 'Accueil']) {
      await tester.tap(find.byKey(ValueKey('tab-$tab')));
      await wait(tester);
      expect(CorsoColors.isDark, isTrue);
      expect(tester.takeException(), isNull);
    }
    expect(
      Theme.of(
        tester.element(find.byType(Scaffold).first),
      ).scaffoldBackgroundColor,
      isIn([CorsoPalette.dark.background, CorsoPalette.dark.surface]),
    );

    // Le téléphone repasse en clair : l'appli suit sans redémarrer.
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    await wait(tester);
    expect(CorsoColors.isDark, isFalse);
    expect(tester.takeException(), isNull);

    trip.dispose();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Compte › Apparence force le mode sombre ou clair', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

    final appearance = AppearanceSettings();
    final trip = TripController();
    final router = buildRouter(
      auth: FakeAuthService(latency: Duration.zero, loggedIn: true),
      profiles: FakeProfileService(latency: Duration.zero)
        ..saved = const CustomerProfile(
          firstName: 'Awa',
          lastName: 'Koné',
          type: CustomerType.individual,
        ),
      places: FakePlaceSearch(),
      draft: OrderDraft(),
      trip: trip,
      initialLocation: '/accueil',
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ListenableBuilder(
        listenable: appearance,
        builder: (context, _) => MaterialApp.router(
          theme: corsoTheme(),
          darkTheme: corsoTheme(CorsoPalette.dark),
          themeMode: appearance.mode,
          routerConfig: router,
          builder: (context, child) => AppearanceScope(
            settings: appearance,
            child: CorsoAppearance(child: child!),
          ),
        ),
      ),
    );
    await wait(tester);
    await tester.tap(find.byKey(const ValueKey('tab-Compte')));
    await wait(tester);

    Future<void> choose(String name) async {
      final row = find.byKey(ValueKey('appearance-$name'));
      await tester.scrollUntilVisible(
        row,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      // La ligne peut être sous la barre d'onglets : on remonte la liste.
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -300));
      await wait(tester, 300);
      await tester.tap(row);
      await wait(tester, 500);
    }

    expect(appearance.mode, ThemeMode.system);
    expect(CorsoColors.isDark, isFalse);

    await choose('dark');
    expect(appearance.mode, ThemeMode.dark);
    expect(CorsoColors.isDark, isTrue);
    expect(tester.takeException(), isNull);

    // Forcé en sombre : le téléphone en clair n'y change rien.
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    await wait(tester);
    expect(CorsoColors.isDark, isTrue);

    await choose('light');
    expect(CorsoColors.isDark, isFalse);

    // Automatique : suit de nouveau le téléphone.
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await choose('system');
    expect(CorsoColors.isDark, isTrue);

    trip.dispose();
    await tester.pumpWidget(const SizedBox());
  });
}
