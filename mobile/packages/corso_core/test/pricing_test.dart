import 'package:corso_core/corso_core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('reads the offers of the server', () {
    final list = OfferList.fromJson({
      'requestId': 'r1',
      'expiresAt': '2030-01-01T00:00:00.000Z',
      'distanceKm': 14.2,
      'durationMin': 45,
      'routeSource': 'google',
      'freeWaitingMinutes': 30,
      'offers': [
        {
          'id': 'o1',
          'carrier': {
            'name': 'Koffi Yao',
            'shortName': 'Koffi',
            'rating': 4,
            'trips': 312,
          },
          'vehicle': 'TRUCK_3_5T',
          'pickupMinutes': 25,
          'transport': 23000,
          'handling': 6000,
          'price': 29000,
          'waitingPer15Min': 1000,
        },
        {
          'id': 'o2',
          'carrier': {
            'name': 'Serge Kouassi',
            'shortName': 'Serge',
            'rating': null,
            'trips': 0,
          },
          'vehicle': 'TRUCK_10T',
          'pickupMinutes': 40,
          'transport': 50000,
          'handling': 0,
          'price': 50000,
          'waitingPer15Min': 2000,
        },
      ],
    });
    expect(list.kmLabel, '14,2 km');
    expect(list.isExpired, isFalse);
    expect(list.offers.first.vehicle, VehicleCategory.truck3_5t);
    expect(list.offers.first.ratingLabel, '4,0');
    expect(list.offers.last.ratingLabel, isNull);
  });

  test('fake offers always add up and always fit the vehicle', () async {
    for (final v in VehicleCategory.values) {
      final list = await FakeOfferService().find(
        from: defaultPickup,
        to: const LatLng(5.2605, -4.0020),
        goods: GoodsType.other,
        vehicle: v,
        handlers: 2,
      );
      expect(list.offers, hasLength(3));
      for (final o in list.offers) {
        expect(o.vehicle, v);
        expect(o.transport + o.handling, o.price);
        expect(o.price % 500, 0);
      }
    }
  });

  test('formatFcfa groups thousands', () {
    expect(formatFcfa(38500), '38 500 FCFA');
    expect(formatFcfa(950), '950 FCFA');
    expect(formatFcfa(1234567), '1 234 567 FCFA');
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
