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
