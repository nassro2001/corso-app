import 'package:corso_client/src/notifications/trip_alerts.dart';
import 'package:corso_client/src/order/order_draft.dart';
import 'package:corso_client/src/order/trip.dart';
import 'package:corso_core/corso_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late TripController trip;
  late FakeNotifier notifier;
  late TripAlerts alerts;

  Future<CarrierOffer> anOffer() async {
    final port = FakePlaceSearch().byId('port')!;
    final offers = await FakeOfferService().find(
      from: defaultPickup,
      to: port.position!,
      goods: GoodsType.furniture,
      vehicle: VehicleCategory.truck3_5t,
    );
    return offers.offers.first;
  }

  OrderDraft aDraft() => OrderDraft()
    ..setDestination(FakePlaceSearch().byId('port')!)
    ..goods = GoodsType.furniture
    ..vehicle = VehicleCategory.truck3_5t;

  setUp(() async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    trip = TripController();
    notifier = FakeNotifier();
    alerts = TripAlerts(
      trip: trip,
      notifier: notifier,
      prefs: SharedPreferencesAsync(),
    );
    await alerts.attach();
  });

  tearDown(() {
    alerts.dispose();
    trip.dispose();
  });

  test('asks for permission once, when the first course is ordered', () async {
    expect(notifier.permissionRequests, 0);
    trip.start(aDraft(), await anOffer());
    await Future<void>.delayed(Duration.zero);
    expect(notifier.permissionRequests, 1);
    trip.cancel();
    trip.start(aDraft(), await anOffer());
    await Future<void>.delayed(Duration.zero);
    expect(notifier.permissionRequests, 1);
  });

  test('alerts each step while the app is in the background', () async {
    trip.start(aDraft(), await anOffer());
    alerts.foreground = false;
    trip.skip(); // accepté : en route
    trip.skip(); // arrivé
    trip.skip(); // paiement (pas d'alerte)
    trip.skip(); // livraison
    trip.skip(); // livré
    expect(notifier.shown.map((a) => a.title), [
      'Transporteur en route',
      'Transporteur arrivé',
      'Livraison en cours',
      'Marchandise livrée',
    ]);
    expect(notifier.shown[1].urgent, isTrue);
    // Jamais le code de livraison sur l'écran verrouillé.
    for (final a in notifier.shown) {
      expect(a.body, isNot(contains(trip.deliveryCode)));
    }
  });

  test('nothing while the app is on screen', () async {
    trip.start(aDraft(), await anOffer());
    trip.skip();
    trip.skip();
    expect(notifier.shown, isEmpty);
  });

  test('nothing once turned off, and the choice is kept', () async {
    await alerts.setEnabled(false);
    trip.start(aDraft(), await anOffer());
    alerts.foreground = false;
    trip.skip();
    expect(notifier.shown, isEmpty);
    expect(notifier.permissionRequests, 0);

    final again = TripAlerts(
      trip: TripController(),
      notifier: FakeNotifier(),
      prefs: SharedPreferencesAsync(),
    );
    await again.attach();
    expect(again.enabled, isFalse);
    again.dispose();
  });

  test('a scheduled course says when the carrier will come', () async {
    final draft = aDraft()
      ..scheduledAt = DateTime.now().add(const Duration(days: 1));
    trip.start(draft, await anOffer());
    alerts.foreground = false;
    trip.skip();
    expect(notifier.shown.single.title, 'Course confirmée');
    expect(notifier.shown.single.body, contains('demain'));
  });
}
