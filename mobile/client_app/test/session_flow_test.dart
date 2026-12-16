import 'package:corso_client/main.dart';
import 'package:corso_client/src/notifications/trip_alerts.dart';
import 'package:corso_client/src/order/trip.dart';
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
    // Vérifié tout seul, puis « Bienvenue, Awa ! », puis l'Accueil.
    await wait(tester, 1500);
    expect(find.text('Bienvenue, Awa !'), findsOneWidget);
    await wait(tester, 2500);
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

  testWidgets('course alerts can be turned off in Compte', (tester) async {
    tester.view.physicalSize = const Size(390, 844) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final trip = TripController();
    final notifier = FakeNotifier();
    final alerts = TripAlerts(trip: trip, notifier: notifier);
    await alerts.attach();
    addTearDown(alerts.dispose);
    await tester.pumpWidget(
      CorsoClientApp(
        auth: FakeAuthService(latency: Duration.zero, loggedIn: true),
        profiles: withProfile(),
        trip: trip,
        alerts: alerts,
      ),
    );
    await wait(tester, 4000);
    await tapOn(tester, find.byKey(const ValueKey('tab-Compte')));
    expect(find.text('Étapes de la course'), findsOneWidget);
    expect(alerts.enabled, isTrue);
    await tapOn(tester, find.byKey(const Key('trip-alerts')));
    expect(alerts.enabled, isFalse);
    // Rallumer demande l'autorisation du système (une seule fois).
    await tapOn(tester, find.byKey(const Key('trip-alerts')));
    expect(alerts.enabled, isTrue);
    expect(notifier.permissionRequests, 1);
  });

  testWidgets('logout from Compte goes back to Bienvenue', (tester) async {
    final auth = FakeAuthService(latency: Duration.zero, loggedIn: true);
    await open(tester, auth);
    await tapOn(tester, find.byKey(const ValueKey('tab-Compte')));
    // Sous la section Apparence : on fait défiler jusqu'à la ligne.
    await tester.scrollUntilVisible(
      find.byKey(const Key('delete-account')),
      200,
    );
    await tapOn(tester, find.byKey(const Key('logout')));
    await tapOn(tester, find.widgetWithText(TextButton, 'Se déconnecter'));
    expect(auth.isLoggedIn, isFalse);
    expect(find.text('Commencer'), findsOneWidget);
  });

  testWidgets('deleting the account asks first, then goes to Bienvenue', (
    tester,
  ) async {
    final auth = FakeAuthService(latency: Duration.zero, loggedIn: true);
    await open(tester, auth);
    await tapOn(tester, find.byKey(const ValueKey('tab-Compte')));
    await tester.scrollUntilVisible(
      find.byKey(const Key('delete-account')),
      200,
    );
    await tapOn(tester, find.byKey(const Key('delete-account')));
    expect(find.text('Supprimer votre compte ?'), findsOneWidget);
    await tapOn(tester, find.widgetWithText(TextButton, 'Annuler'));
    expect(auth.isLoggedIn, isTrue);

    await tapOn(tester, find.byKey(const Key('delete-account')));
    await tapOn(tester, find.widgetWithText(TextButton, 'Supprimer'));
    expect(auth.isLoggedIn, isFalse);
    expect(find.text('Commencer'), findsOneWidget);
  });
}
