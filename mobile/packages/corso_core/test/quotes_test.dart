import 'package:corso_core/corso_core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('reads a quote request from the server', () {
    final q = QuoteRequest.fromJson({
      'id': 'q1',
      'status': 'OPEN',
      'pickup': {'label': 'Zone 4, Marcory', 'lat': 5.29, 'lng': -3.98},
      'dropoff': {
        'name': 'Riviera 3',
        'area': 'Cocody',
        'lat': 5.37,
        'lng': -3.95,
      },
      'goods': 'FURNITURE',
      'vehicle': null,
      'trips': 2,
      'handlers': 2,
      'scheduledAt': '2026-12-20T08:00:00.000Z',
      'description': 'Déménagement 3 pièces',
      'photoIds': ['p1'],
      'createdAt': '2026-12-16T11:30:00.000Z',
      'updatedAt': '2026-12-16T11:30:00.000Z',
    });
    expect(q.state, QuoteState.open);
    expect(q.goods, GoodsType.furniture);
    expect(q.vehicle, isNull);
    expect(q.trips, 2);
    expect(q.scheduledAt, DateTime.utc(2026, 12, 20, 8));
    expect(q.photoIds, ['p1']);
    expect(QuoteState.fromApi('INCONNU'), QuoteState.closed);
  });

  test('FakeQuoteService: request, list, withdraw once', () async {
    final service = FakeQuoteService();
    final q = await service.request(
      QuoteDraft(
        pickupLabel: 'Zone 4',
        pickup: const LatLng(5.29, -3.98),
        dropoff: Place.at(
          id: 'r3',
          name: 'Riviera 3',
          area: 'Cocody',
          position: const LatLng(5.37, -3.95),
        ),
        goods: GoodsType.furniture,
        description: 'Déménagement 3 pièces',
        trips: 3,
      ),
    );
    expect((await service.mine()).single.trips, 3);
    expect((await service.withdraw(q.id)).state, QuoteState.cancelled);
    await expectLater(
      service.withdraw(q.id),
      throwsA(isA<ApiException>().having((e) => e.code, 'code', 'DEVIS_CLOS')),
    );
  });
}
