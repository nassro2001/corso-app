import 'package:corso_client/src/auth/welcome_back_screen.dart';
import 'package:corso_client/src/home/pill_nav_bar.dart';
import 'package:corso_client/src/widgets/adaptive.dart';
import 'package:corso_core/corso_core.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Conventions iOS (skill apple-design) : barre d'onglets sans action,
/// alertes au style du téléphone, pas de minuterie avec un lecteur d'écran.
void main() {
  const items = [
    NavItem(icon: Icons.home_rounded, label: 'Accueil'),
    NavItem(icon: Icons.local_shipping_outlined, label: 'Courses'),
    NavItem(icon: Icons.account_balance_wallet_outlined, label: 'Paiements'),
    NavItem(icon: Icons.person_outline_rounded, label: 'Compte'),
  ];

  Widget app(TargetPlatform platform, Widget child) => MaterialApp(
    theme: corsoTheme().copyWith(platform: platform),
    home: Scaffold(body: Center(child: child)),
  );

  for (final (platform, withOrder) in const [
    (TargetPlatform.iOS, false),
    (TargetPlatform.android, true),
  ]) {
    testWidgets('tab bar on ${platform.name}: order button = $withOrder', (
      tester,
    ) async {
      await tester.pumpWidget(
        app(
          platform,
          CommandNavBar(
            items: items,
            currentIndex: 0,
            onTap: (_) {},
            onOrder: () {},
          ),
        ),
      );
      expect(find.text('Compte'), findsOneWidget);
      expect(
        find.byIcon(Icons.add_rounded),
        withOrder ? findsOne : findsNothing,
      );
    });
  }

  testWidgets('tab labels keep their size when text is enlarged', (
    tester,
  ) async {
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(2)),
        child: app(
          TargetPlatform.iOS,
          CommandNavBar(
            items: items,
            currentIndex: 0,
            onTap: (_) {},
            onOrder: () {},
          ),
        ),
      ),
    );
    final scaler = MediaQuery.textScalerOf(
      tester.element(find.text('Accueil')),
    );
    expect(scaler.scale(10), 10);
  });

  testWidgets('confirmation is an iOS alert on iPhone', (tester) async {
    late bool answer;
    await tester.pumpWidget(
      app(
        TargetPlatform.iOS,
        Builder(
          builder: (context) => TextButton(
            onPressed: () async => answer = await confirm(
              context,
              title: 'Se déconnecter ?',
              message: 'Vous devrez recevoir un nouveau code.',
              confirmLabel: 'Se déconnecter',
              destructive: true,
            ),
            child: const Text('ouvrir'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('ouvrir'));
    await tester.pumpAndSettle();
    expect(find.byType(CupertinoAlertDialog), findsOneWidget);
    await tester.tap(find.widgetWithText(CupertinoDialogAction, 'Annuler'));
    await tester.pumpAndSettle();
    expect(answer, isFalse);
  });

  testWidgets('welcome screen waits for the person with a screen reader', (
    tester,
  ) async {
    final profiles = FakeProfileService(latency: Duration.zero)
      ..saved = const CustomerProfile(
        firstName: 'Awa',
        lastName: 'Koné',
        type: CustomerType.individual,
      );
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(accessibleNavigation: true),
        child: MaterialApp(
          theme: corsoTheme(),
          home: WelcomeBackScreen(profiles: profiles),
        ),
      ),
    );
    // Bien plus longtemps que le passage automatique (2,6 s).
    for (var i = 0; i < 50; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Bienvenue, Awa !'), findsOneWidget);
    expect(find.byKey(const Key('welcome-continue')), findsOneWidget);
  });
}
