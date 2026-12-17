import 'package:corso_core/corso_core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('decodes a Google encoded polyline', () {
    // Exemple de la documentation Google.
    final p = decodePolyline('_p~iF~ps|U_ulLnnqC_mqNvxq`@');
    expect(p, hasLength(3));
    expect(p[0].lat, closeTo(38.5, 1e-9));
    expect(p[0].lng, closeTo(-120.2, 1e-9));
    expect(p[2].lat, closeTo(43.252, 1e-9));
    expect(p[2].lng, closeTo(-126.453, 1e-9));
  });

  test('reads the server answer, with a straight line without Google', () {
    const a = LatLng(5.29, -3.98), b = LatLng(5.26, -4.0);
    final google = RouteInfo.fromJson(
      {
        'distanceKm': 14.2,
        'durationMin': 65,
        'trafficDelayMin': 12,
        'polyline': '_p~iF~ps|U_ulLnnqC',
        'source': 'google',
      },
      from: a,
      to: b,
    );
    expect(google.points, hasLength(2));
    expect(google.fromGoogle, isTrue);
    expect(google.congested, isTrue);
    expect(google.kmLabel, '14 km');
    expect(google.durationLabel, '1 h 05');

    final estimate = RouteInfo.fromJson(
      {
        'distanceKm': 4.1,
        'durationMin': 13,
        'trafficDelayMin': null,
        'polyline': null,
        'source': 'estimation',
      },
      from: a,
      to: b,
    );
    expect(estimate.points.first.lat, a.lat);
    expect(estimate.points.last.lng, b.lng);
    expect(estimate.congested, isFalse);
    expect(estimate.kmLabel, '4,1 km');
    expect(estimate.durationLabel, '13 min');
  });
}
