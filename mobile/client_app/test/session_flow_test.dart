import 'package:corso_client/main.dart';
import 'package:corso_core/corso_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Parcours de session : reconnexion au lancement, compte existant,
/// déconnexion. L'Accueil anime la carte en boucle : pas de pumpAndSettle.
void main() {
  Future<void> wait(WidgetTester tester, [int ms = 2500]) async {
    for (var i = 0; i < ms ~/ 100; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  const awa = CustomerProfile(
    firstName: 'Awa',
    lastName: 'Koné',
    type: CustomerType.individual,
  );
  FakeProfileService withProfile() =>
      FakeProfileService(latency: Duration.zero)..saved = awa;

  Future<void> open(
    WidgetTester tester,
    FakeAuthService auth, {
    FakeProfileService? profiles,
  }) async {
    tester.view.physicalSize = const Size(390, 844) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      CorsoClientApp(auth: auth, profiles: profiles ?? withProfile()),
    );
    // Écran de chargement : 1,6 s d'affichage + 0,9 s de transition.
    await wait(tester, 4000);
  }

  Future<void> tapOn(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pump();
    await tester.tap(finder);
    await wait(tester, 800);
  }

  testWidgets('already logged in: launch goes straight to Accueil', (
    tester,
  ) async {
    await open(tester, FakeAuthService(latency: Duration.zero, loggedIn: true));
    expect(find.text('Où livrer ?'), findsOneWidget);
    expect(find.text('Commencer'), findsNothing);
  });

  testWidgets('logged in without a profile: launch goes to Profil', (
    tester,
  ) async {
    await open(
      tester,
      FakeAuthService(latency: Duration.zero, loggedIn: true),
      profiles: FakeProfileService(latency: Duration.zero),
    );
    expect(find.text('Où livrer ?'), findsNothing);
    expect(find.text('Comment vous appelez-vous ?'), findsOneWidget);
  });

  testWidgets('existing account: after the code, Accueil (not Profil)', (
    tester,
  ) async {
    final auth = FakeAuthService(latency: Duration.zero);
    // Le numéro a déjà un compte (hors horloge simulée du test).
    await tester.runAsync(() async {
      await auth.verifyCode(
        channel: LoginChannel.sms,
        destination: '0708123456',
        code: '123456',
      );
      await auth.logout();
    });

    await open(tester, auth);
    await tapOn(tester, find.text('J\'ai déjà un compte'));
    await tester.enterText(find.byKey(const Key('phone-input')), '0708123456');
    await tester.pump();
    await tapOn(tester, find.text('Recevoir le code par SMS'));
    await tester.enterText(find.byKey(const Key('otp-input')), '123456');
    await wait(tester, 500);
    expect(find.textContaining('Content de vous revoir'), findsOneWidget);
    await tapOn(tester, find.text('Continuer'));
    expect(find.text('Où livrer ?'), findsOneWidget);
  });

  testWidgets('wrong code shows the attempts left', (tester) async {
    await open(tester, FakeAuthService(latency: Duration.zero));
    await tapOn(tester, find.text('Commencer'));
    await tester.enterText(find.byKey(const Key('phone-input')), '0508123456');
    await tester.pump();
    await tapOn(tester, find.text('Recevoir le code par SMS'));
    await tester.enterText(find.byKey(const Key('otp-input')), '000000');
    await wait(tester, 500);
    expect(find.textContaining('Il vous reste 4 essais'), findsOneWidget);
  });

  testWidgets('logout from Compte goes back to Bienvenue', (tester) async {
    final auth = FakeAuthService(latency: Duration.zero, loggedIn: true);
    await open(tester, auth);
    await tapOn(tester, find.byKey(const ValueKey('tab-Compte')));
    await tapOn(tester, find.byKey(const Key('logout')));
    await tapOn(tester, find.widgetWithText(TextButton, 'Se déconnecter'));
    expect(auth.isLoggedIn, isFalse);
    expect(find.text('Commencer'), findsOneWidget);
  });

  testWidgets('existing-account login with an unknown number offers sign-up', (
    tester,
  ) async {
    await open(tester, FakeAuthService(latency: Duration.zero));
    await tapOn(tester, find.text("J'ai déjà un compte"));
    await tester.enterText(find.byKey(const Key('phone-input')), '0101020304');
    await tester.pump();
    await tapOn(tester, find.text('Recevoir le code par SMS'));
    expect(find.textContaining('Aucun compte CORSO'), findsOneWidget);
    expect(find.byKey(const Key('otp-input')), findsNothing);

    await tapOn(tester, find.byKey(const Key('create-account')));
    expect(find.byKey(const Key('otp-input')), findsOneWidget);
  });
}
