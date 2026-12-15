import 'package:corso_core/corso_core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('reads a course from the server', () {
    final c = Course.fromJson({
      'id': 'c1',
      'status': 'SEARCHING',
      'vehicle': 'TRUCK_3_5T',
      'price': 29000,
      'handlers': 2,
      'pickup': {'label': 'Ma position actuelle', 'lat': 5.29, 'lng': -3.98},
      'dropoff': {
        'name': "Port autonome d'Abidjan",
        'area': 'Vridi',
        'landmark': 'Portail 3',
        'lat': 5.26,
        'lng': -4.0,
      },
      'distanceKm': 7.5,
      'durationMin': 18,
      'scheduledAt': null,
      'deliveryCode': '0427',
      'cancelReason': null,
      'createdAt': '2026-11-17T11:30:00.000Z',
      'updatedAt': '2026-11-17T11:30:00.000Z',
    });
    expect(c.state, CourseState.searching);
    expect(c.state.isActive, isTrue);
    expect(c.state.canCancel, isTrue);
    expect(c.vehicle, VehicleCategory.truck3_5t);
    expect(c.dropoff.position!.lat, 5.26);
    expect(c.deliveryCode, '0427');
    expect(c.landmark, 'Portail 3');
  });

  test('no cancellation once loaded', () {
    expect(CourseState.loaded.canCancel, isFalse);
    expect(CourseState.delivered.isActive, isFalse);
    expect(CourseState.fromApi('INCONNU'), CourseState.created);
  });

  test('fake service orders the chosen offer and cancels', () async {
    final courses = FakeCourseService();
    final port = FakePlaceSearch().byId('port')!;
    final list = await FakeOfferService().find(
      from: defaultPickup,
      to: port.position!,
      goods: GoodsType.food,
      vehicle: VehicleCategory.van,
    );
    final c = await courses.order(
      offer: list.offers[1],
      pickupLabel: 'Zone 4, Marcory',
      destination: port,
    );
    expect(c.price, list.offers[1].price);
    expect(c.carrierName, 'Aminata Traoré');
    expect((await courses.cancel(c.id)).state, CourseState.cancelled);
    expect(() => courses.cancel(c.id), throwsA(isA<ApiException>()));
  });
}
