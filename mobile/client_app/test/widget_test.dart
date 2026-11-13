import 'package:corso_client/main.dart';
import 'package:corso_core/corso_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> openApp(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      CorsoClientApp(
        auth: FakeAuthService(latency: Duration.zero),
        profiles: FakeProfileService(latency: Duration.zero),
      ),
    );
    await tester.pumpAndSettle();
  }

  // Les polices de test sont plus larges : on fait défiler avant de toucher.
  Future<void> tapOn(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
  }

  FilledButton button(WidgetTester tester, String label) =>
      tester.widget<FilledButton>(find.widgetWithText(FilledButton, label));

  testWidgets('launch screen shows the logo, then welcome', (tester) async {
    tester.view.physicalSize = const Size(390, 844) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      CorsoClientApp(
        auth: FakeAuthService(latency: Duration.zero),
        profiles: FakeProfileService(latency: Duration.zero),
      ),
    );
    await tester.pump(const Duration(milliseconds: 900));
    expect(find.text("L'APPLI QUI TRANSPORTE VOS AMBITIONS"), findsOneWidget);
    expect(find.bySemanticsLabel('Chargement'), findsOneWidget);

    await tester.pumpAndSettle();
    expect(find.text("L'APPLI QUI TRANSPORTE VOS AMBITIONS"), findsNothing);
    expect(find.text('Commencer'), findsOneWidget);
  });

  testWidgets('welcome leads to the login screen', (tester) async {
    await openApp(tester);
    expect(find.text('Prix connu avant de commander'), findsOneWidget);

    await tapOn(tester, find.text('Commencer'));
    await tester.pumpAndSettle();
    expect(find.text('Votre numéro de téléphone'), findsOneWidget);
  });

  testWidgets('existing account: can go back and choose Commencer', (
    tester,
  ) async {
    await openApp(tester);
    await tapOn(tester, find.text("J'ai déjà un compte"));
    await tester.pumpAndSettle();
    expect(find.text('Content de vous revoir'), findsOneWidget);

    await tapOn(tester, find.byTooltip('Retour'));
    await tester.pumpAndSettle();
    await tapOn(tester, find.text('Commencer'));
    await tester.pumpAndSettle();
    expect(
      find.text('Commandez un camion en quelques minutes'),
      findsOneWidget,
    );
  });

  testWidgets('phone number is formatted and checked', (tester) async {
    await openApp(tester);
    await tapOn(tester, find.text('Commencer'));
    await tester.pumpAndSettle();

    const label = 'Recevoir le code par SMS';
    expect(button(tester, label).onPressed, isNull);

    await tester.enterText(find.byKey(const Key('phone-input')), '2721000000');
    await tester.pump();
    expect(button(tester, label).onPressed, isNull, reason: 'pas un mobile');

    await tester.enterText(find.byKey(const Key('phone-input')), '0708123456');
    await tester.pump();
    expect(find.text('07 08 12 34 56'), findsOneWidget);
    expect(button(tester, label).onPressed, isNotNull);
  });

  testWidgets('switches to e-mail', (tester) async {
    await openApp(tester);
    await tapOn(tester, find.text('Commencer'));
    await tester.pumpAndSettle();

    await tapOn(tester, find.text('Utiliser mon e-mail plutôt'));
    await tester.pump();
    expect(find.text('Votre adresse e-mail'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('email-input')), 'awa@ex.ci');
    await tester.pump();
    expect(button(tester, 'Recevoir le code par e-mail').onPressed, isNotNull);
  });

  testWidgets('wrong code, then right code, then profile', (tester) async {
    await openApp(tester);
    await tapOn(tester, find.text('Commencer'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('phone-input')), '0708123456');
    await tester.pump();
    await tapOn(tester, find.text('Recevoir le code par SMS'));
    await tester.pumpAndSettle();

    expect(find.text('Entrez le code reçu par SMS'), findsOneWidget);
    expect(find.text('+225 07 08 12 34 56.'), findsOneWidget);
    expect(find.textContaining('Renvoyer le code dans'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('otp-input')), '000000');
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('Code incorrect'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('otp-input')), '123456');
    await tester.pump();
    await tester.pump();
    expect(find.text('Numéro vérifié'), findsOneWidget);

    // Pas de bouton à toucher : la suite s'ouvre toute seule.
    await tester.pump(const Duration(milliseconds: 800));
    await tester.pumpAndSettle();
    expect(find.text('Comment vous appelez-vous ?'), findsOneWidget);
  });

  testWidgets('resend becomes available after the countdown', (tester) async {
    await openApp(tester);
    await tapOn(tester, find.text('Commencer'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('phone-input')), '0508123456');
    await tester.pump();
    await tapOn(tester, find.text('Recevoir le code par SMS'));
    await tester.pumpAndSettle();

    await tester.pump(const Duration(seconds: 31));
    expect(find.text('Renvoyer le code'), findsOneWidget);
    await tapOn(tester, find.text('Renvoyer le code'));
    await tester.pump();
    expect(find.text('Nouveau code envoyé par SMS.'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1)); // fin de l'envoi simulé
  });
}
