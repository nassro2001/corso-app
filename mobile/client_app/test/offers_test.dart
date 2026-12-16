import 'package:corso_client/src/order/order_draft.dart';
import 'package:corso_client/src/order/trip.dart';
import 'package:corso_client/src/router.dart';
import 'package:corso_core/corso_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// « Votre demande » puis « Offres » : le client décrit, compare et choisit.
void main() {
  late OrderDraft draft;
  late FakeCourseService courses;

  Future<void> open(
    WidgetTester tester,
    String location, {
    OfferService? offers,
    bool ready = true,
    DateTime? scheduledAt,
    double textScale = 1,
  }) async {
    tester.view.physicalSize = const Size(390, 844) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    draft = OrderDraft()..setDestination(FakePlaceSearch().byId('port')!);
    if (ready) {
      draft
        ..goods = GoodsType.furniture
        ..vehicle = VehicleCategory.truck3_5t
        ..handlers = 2
        ..scheduledAt = scheduledAt;
    }
    courses = FakeCourseService();
    final trip = TripController();
    final router = buildRouter(
      auth: FakeAuthService(latency: Duration.zero),
      profiles: FakeProfileService(latency: Duration.zero),
      draft: draft,
      offers: offers,
      courses: courses,
      trip: trip,
      initialLocation: location,
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(
        theme: corsoTheme(),
        routerConfig: router,
        builder: (context, child) => MediaQuery.withClampedTextScaling(
          minScaleFactor: textScale,
          child: child!,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tapOn(WidgetTester tester, Finder f) async {
    await tester.scrollUntilVisible(
      f,
      120,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  FilledButton button(WidgetTester tester, String key) =>
      tester.widget<FilledButton>(find.byKey(Key(key)));

  testWidgets('the request needs goods and a weight, then shows the offers', (
    tester,
  ) async {
    await open(tester, '/demande', ready: false);
    expect(button(tester, 'see-offers').onPressed, isNull);
    await tapOn(tester, find.byKey(const Key('goods-food')));
    expect(button(tester, 'see-offers').onPressed, isNull);
    await tapOn(tester, find.byKey(const Key('weight-TRUCK_5T')));
    expect(find.textContaining('ou plus grand'), findsOneWidget);
    await tapOn(tester, find.byTooltip('Une personne de plus'));
    expect(draft.goods, GoodsType.food);
    expect(draft.vehicle, VehicleCategory.truck5t);
    expect(draft.handlers, 1);

    await tester.tap(find.byKey(const Key('see-offers')));
    await tester.pumpAndSettle();
    expect(find.text('3 offres'), findsOneWidget);
    expect(find.textContaining('Vivres'), findsOneWidget);
  });

  testWidgets('a date can be picked, then removed', (tester) async {
    await open(tester, '/demande');
    await tapOn(tester, find.byKey(const Key('when-1')));
    await tester.tap(find.text('Suivant'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Valider'));
    await tester.pumpAndSettle();
    expect(find.text('Demain · 08:00'), findsOneWidget);
    await tapOn(tester, find.byKey(const Key('when-0')));
    expect(draft.scheduledAt, isNull);
  });

  testWidgets('offers: cheapest first, sort, then the price in detail', (
    tester,
  ) async {
    await open(tester, '/offres');
    double top(String name) => tester.getTopLeft(find.text(name)).dy;
    expect(top('Koffi Yao'), lessThan(top('Aminata Traoré')));
    // Pas encore noté : on le dit, sans fausse note.
    expect(find.text('Nouveau sur CORSO'), findsOneWidget);
    expect(button(tester, 'order-button').onPressed, isNull);

    await tester.tap(find.byKey(const Key('sort-pickup')));
    await tester.pumpAndSettle();
    expect(top('Aminata Traoré'), lessThan(top('Koffi Yao')));
    await tester.tap(find.byKey(const Key('sort-price')));
    await tester.pumpAndSettle();

    expect(find.text('Manutention'), findsNothing);
    await tester.tap(find.text('Koffi Yao'));
    await tester.pumpAndSettle();
    expect(find.text('Manutention'), findsOneWidget);
    expect(find.text(formatFcfa(6000)), findsOneWidget);
    expect(find.text('Attente après 30 min'), findsOneWidget);
    expect(find.textContaining('Choisir Koffi · '), findsOneWidget);
    expect(button(tester, 'order-button').onPressed, isNotNull);
  });

  testWidgets('a scheduled trip hides arrival times', (tester) async {
    final tomorrow = DateTime.now().add(const Duration(days: 1));
    await open(tester, '/offres', scheduledAt: tomorrow);
    expect(find.byKey(const Key('sort-pickup')), findsNothing);
    expect(find.textContaining('dans 25 min'), findsNothing);
  });

  testWidgets('a network failure can be retried', (tester) async {
    await open(tester, '/offres', offers: _Offers(failures: 1));
    expect(find.textContaining('Pas de connexion au serveur'), findsOneWidget);
    expect(find.byKey(const Key('order-button')), findsNothing);
    await tester.tap(find.byKey(const Key('offers-retry')));
    await tester.pumpAndSettle();
    expect(find.text('3 offres'), findsOneWidget);
  });

  testWidgets('nobody available: says so and lets change the request', (
    tester,
  ) async {
    await open(tester, '/demande', offers: _Offers(empty: true));
    await tester.tap(find.byKey(const Key('see-offers')));
    await tester.pumpAndSettle();
    expect(find.text('Aucun transporteur disponible'), findsOneWidget);
    // Un devis reste possible : les transporteurs répondront plus tard.
    await tester.tap(find.byKey(const Key('ask-quote-empty')));
    await tester.pumpAndSettle();
    expect(find.text('Demander un devis'), findsOneWidget);
    await tester.tap(find.byTooltip('Retour aux offres'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('offers-edit')));
    await tester.pumpAndSettle();
    expect(find.text('Votre demande'), findsOneWidget);
  });

  testWidgets('expired offers are renewed, never ordered', (tester) async {
    await open(tester, '/offres', offers: _Offers(expired: 1));
    await tester.tap(find.text('Koffi Yao'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('order-button')));
    await tester.pumpAndSettle();
    expect(find.textContaining('En voici de nouvelles'), findsOneWidget);
    expect(await courses.mine(), isEmpty);
  });

  testWidgets('both screens hold at 200 % text', (tester) async {
    await open(tester, '/demande', textScale: 2);
    await tapOn(tester, find.byTooltip('Une personne de plus'));
    await tester.tap(find.byKey(const Key('see-offers')));
    await tester.pumpAndSettle();
    await tapOn(tester, find.text('Koffi Yao'));
    expect(tester.takeException(), isNull);
  });
}

/// Offres en échec, vides ou expirées, puis normales.
class _Offers implements OfferService {
  _Offers({this.failures = 0, this.empty = false, this.expired = 0});

  int failures;
  final bool empty;
  int expired;
  final _ok = FakeOfferService();

  @override
  Future<OfferList> find({
    required LatLng from,
    required LatLng to,
    required GoodsType goods,
    required VehicleCategory vehicle,
    int handlers = 0,
    DateTime? scheduledAt,
  }) async {
    if (failures-- > 0) throw const ApiException.network();
    final list = await _ok.find(
      from: from,
      to: to,
      goods: goods,
      vehicle: vehicle,
      handlers: handlers,
    );
    return OfferList(
      expiresAt: expired-- > 0
          ? DateTime.now().subtract(const Duration(seconds: 1))
          : list.expiresAt,
      distanceKm: list.distanceKm,
      durationMin: list.durationMin,
      freeWaitingMinutes: list.freeWaitingMinutes,
      offers: empty ? const [] : list.offers,
    );
  }
}
