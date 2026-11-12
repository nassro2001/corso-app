import 'package:corso_client/src/order/order_draft.dart';
import 'package:corso_client/src/router.dart';
import 'package:corso_core/corso_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late OrderDraft draft;

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    draft = OrderDraft()..setDestination(FakePlaceSearch().byId('port')!);
    final auth = FakeAuthService(latency: Duration.zero)
      ..verifiedContact = '0708123456';
    final router = buildRouter(
      auth: auth,
      profiles: FakeProfileService(latency: Duration.zero),
      draft: draft,
      initialLocation: '/devis',
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(theme: corsoTheme(), routerConfig: router),
    );
    await tester.pumpAndSettle();
  }

  // La liste est construite au fil du défilement : on fait défiler jusqu'à
  // l'élément avant de le chercher.
  Future<void> reveal(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(
      finder,
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
  }

  String total(WidgetTester tester) {
    final texts = tester
        .widgetList<Text>(
          find.descendant(
            of: find.byKey(const Key('order-button')),
            matching: find.byType(Text),
          ),
        )
        .map((t) => t.data)
        .toList();
    return texts.last!;
  }

  testWidgets('lists the 6 vehicles with their price', (tester) async {
    await open(tester);
    expect(find.text('Votre prix fixe'), findsOneWidget);
    expect(find.text('Port autonome, Vridi'), findsOneWidget);
    await reveal(tester, find.text('Camion 3,5 t · bâché'));
    expect(find.text('Camion 3,5 t · bâché'), findsOneWidget);
    expect(find.text('CONSEILLÉ'), findsOneWidget);
    expect(total(tester), formatFcfa(38500));
    expect(find.text('Mobile Money · 07 •• •• 56'), findsOneWidget);
  });

  testWidgets('choosing another vehicle updates the total', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const Key('quote-TRICYCLE')));
    await tester.pumpAndSettle();
    expect(draft.vehicle, VehicleCategory.tricycle);
    expect(total(tester), formatFcfa(9500));
  });

  testWidgets('handlers add 3 000 FCFA each, up to 4', (tester) async {
    await open(tester);
    final plus = find.byTooltip('Ajouter un manutentionnaire');
    await reveal(tester, plus);
    for (var i = 0; i < 5; i++) {
      await tester.tap(plus);
      await tester.pumpAndSettle();
    }
    expect(draft.handlers, 4);
    expect(total(tester), formatFcfa(50500));
  });

  testWidgets('programmer shows tomorrow 08:00', (tester) async {
    await open(tester);
    await reveal(tester, find.text('Programmer'));
    await tester.tap(find.text('Programmer'));
    await tester.pumpAndSettle();
    expect(find.text('Demain · 08:00'), findsOneWidget);
    await tester.tap(find.text('Maintenant'));
    await tester.pumpAndSettle();
    expect(draft.scheduledAt, isNull);
  });
}
