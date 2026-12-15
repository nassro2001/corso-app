import 'package:corso_client/src/router.dart';
import 'package:corso_core/corso_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late FakeProfileService profiles;

  Future<void> openProfile(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    profiles = FakeProfileService(latency: Duration.zero);
    final router = buildRouter(
      auth: FakeAuthService(latency: Duration.zero),
      profiles: profiles,
      initialLocation: '/profil',
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(theme: corsoTheme(), routerConfig: router),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tapOn(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  FilledButton button(WidgetTester tester) =>
      tester.widget<FilledButton>(find.byType(FilledButton));

  Future<void> fillName(WidgetTester tester) async {
    expect(find.text('Comment vous appelez-vous ?'), findsOneWidget);
    expect(button(tester).onPressed, isNull);
    await tester.enterText(
      find.descendant(
        of: find.byKey(const Key('first-name')),
        matching: find.byType(TextField),
      ),
      'Awa',
    );
    await tester.enterText(
      find.descendant(
        of: find.byKey(const Key('last-name')),
        matching: find.byType(TextField),
      ),
      'Koné',
    );
    await tester.pump();
    expect(button(tester).onPressed, isNotNull);
    await tapOn(tester, find.text('Continuer'));
  }

  testWidgets('individual: name, type, welcome', (tester) async {
    await openProfile(tester);
    await fillName(tester);

    expect(find.text('Vous commandez pour…'), findsOneWidget);
    expect(find.text('1/2'), findsNothing);
    expect(find.text('2/2'), findsOneWidget);
    await tapOn(tester, find.byKey(const Key('type-individual')));
    await tapOn(tester, find.text('Terminer'));

    expect(find.text('Bienvenue, Awa !'), findsOneWidget);
    expect(find.text('Particulier'), findsOneWidget);
    expect(profiles.saved?.lastName, 'Koné');
    expect(profiles.saved?.type, CustomerType.individual);
    expect(profiles.saved?.companyName, isNull);

    // L'Accueil anime la carte en boucle : pas de pumpAndSettle ici.
    await tester.ensureVisible(find.text('Commander un camion'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Commander un camion'));
    await tester.pump(const Duration(seconds: 1));
    expect(
      find.text("Qu'est-ce qu'on transporte aujourd'hui ?"),
      findsOneWidget,
    );
    expect(find.text('Awa'), findsOneWidget, reason: 'salutation');
  });

  testWidgets('business adds a company step', (tester) async {
    await openProfile(tester);
    await fillName(tester);

    await tapOn(tester, find.byKey(const Key('type-business')));
    expect(find.text('2/3'), findsOneWidget);
    await tapOn(tester, find.text('Continuer'));

    expect(find.text('Quel est le nom de votre entreprise ?'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Ets Koné & Fils');
    await tester.pump();
    await tapOn(tester, find.text('Terminer'));

    expect(find.text('Entreprise · Ets Koné & Fils'), findsOneWidget);
    expect(profiles.saved?.type, CustomerType.business);
    expect(profiles.saved?.companyName, 'Ets Koné & Fils');
  });

  testWidgets('back goes to the previous step and keeps the answers', (
    tester,
  ) async {
    await openProfile(tester);
    await fillName(tester);
    await tapOn(tester, find.byTooltip('Étape précédente'));

    expect(find.text('Comment vous appelez-vous ?'), findsOneWidget);
    final firstName = tester.widget<TextField>(
      find.descendant(
        of: find.byKey(const Key('first-name')),
        matching: find.byType(TextField),
      ),
    );
    expect(firstName.controller!.text, 'Awa');
  });
}
