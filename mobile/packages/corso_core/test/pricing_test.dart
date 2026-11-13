import 'package:corso_core/corso_core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final quotes = FakeQuoteService();

  test('example grid gives the mock-up prices for 14.2 km', () {
    expect(
      {for (final v in VehicleCategory.values) v: quotes.price(v, 14.2)},
      {
        VehicleCategory.tricycle: 9500,
        VehicleCategory.pickup: 18500,
        VehicleCategory.van: 24000,
        VehicleCategory.truck3_5t: 38500,
        VehicleCategory.truck5t: 52000,
        VehicleCategory.truck10t: 79000,
      },
    );
  });

  test('handlers add 3 000 FCFA each', () {
    expect(quotes.price(VehicleCategory.truck3_5t, 14.2, handlers: 2), 44500);
  });

  test('fake quote uses the same estimate and grid as the server', () async {
    final quote = await quotes.quote(
      from: defaultPickup,
      to: const LatLng(5.2605, -4.0020),
      handlers: 1,
    );
    expect(quote.distanceKm, 5.7);
    expect(quote.durationMin, 18);
    expect(
      quote.priceFor(VehicleCategory.truck3_5t),
      quotes.price(VehicleCategory.truck3_5t, 5.7, handlers: 1),
    );
    expect(quote.estimated, isTrue);
  });

  test('server quote is read from JSON', () {
    final quote = Quote.fromJson({
      'id': 'q1',
      'expiresAt': '2030-01-01T00:00:00.000Z',
      'distanceKm': 14.2,
      'durationMin': 45,
      'routeSource': 'google',
      'handlers': 2,
      'urgent': false,
      'options': [
        {'category': 'TRICYCLE', 'price': 15500},
        {'category': 'TRUCK_3_5T', 'price': 44500},
      ],
    });
    expect(quote.priceFor(VehicleCategory.truck3_5t), 44500);
    expect(quote.kmLabel, '14,2 km');
    expect(quote.minutesLabel, '~45 min');
    expect(quote.estimated, isFalse);
    expect(quote.isExpired, isFalse);
  });

  test('price rounds up to the 500 step', () {
    const tariff = VehicleTariff(
      baseFare: 1000,
      perKm: 100,
      handlingPerPerson: 0,
      urgencySurcharge: 500,
    );
    expect(computePrice(tariff: tariff, distanceKm: 14.2), 2500);
    expect(computePrice(tariff: tariff, distanceKm: 15), 2500);
    expect(computePrice(tariff: tariff, distanceKm: 15, urgent: true), 3000);
  });

  test('formatFcfa groups thousands', () {
    expect(formatFcfa(38500), '38\u00A0500\u00A0FCFA');
    expect(formatFcfa(950), '950\u00A0FCFA');
    expect(formatFcfa(1234567), '1\u00A0234\u00A0567\u00A0FCFA');
  });

  test('fake auth remembers the verified contact', () async {
    final auth = FakeAuthService(latency: Duration.zero);
    await auth.verifyCode(
      channel: LoginChannel.sms,
      destination: '0708123456',
      code: '123456',
    );
    expect(auth.verifiedContact, '0708123456');
  });
}
