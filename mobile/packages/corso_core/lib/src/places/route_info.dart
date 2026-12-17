import '../api_client.dart';
import '../auth/session.dart';
import 'places.dart';

/// Trajet entre le chargement et la livraison, tel que le serveur le
/// calcule (Google Routes, trafic du moment) ou l'estime.
class RouteInfo {
  const RouteInfo({
    required this.distanceKm,
    required this.durationMin,
    required this.points,
    required this.fromGoogle,
    this.trafficDelayMin,
  });

  factory RouteInfo.fromJson(
    Map<String, dynamic> json, {
    required LatLng from,
    required LatLng to,
  }) {
    final encoded = json['polyline'] as String?;
    final points = encoded == null || encoded.isEmpty
        ? [from, to]
        : decodePolyline(encoded);
    return RouteInfo(
      distanceKm: (json['distanceKm'] as num).toDouble(),
      durationMin: json['durationMin'] as int,
      trafficDelayMin: json['trafficDelayMin'] as int?,
      points: points.length < 2 ? [from, to] : points,
      fromGoogle: json['source'] == 'google',
    );
  }

  final double distanceKm;

  /// Avec le trafic du moment.
  final int durationMin;

  /// Minutes perdues dans les bouchons ; `null` sans Google.
  final int? trafficDelayMin;

  /// Tracé de la route ; deux points (ligne droite) sans Google.
  final List<LatLng> points;

  /// Trajet routier réel (sinon estimation).
  final bool fromGoogle;

  /// Plus de 5 min de bouchons : on le signale.
  bool get congested => (trafficDelayMin ?? 0) >= 5;

  /// « 14,2 km », « 850 m ».
  String get kmLabel => distanceKm < 1
      ? '${(distanceKm * 1000).round()} m'
      : '${distanceKm.toStringAsFixed(distanceKm < 10 ? 1 : 0).replaceAll('.', ',')} km';

  /// « 45 min », « 1 h 05 ».
  String get durationLabel {
    if (durationMin < 60) return '$durationMin min';
    final h = durationMin ~/ 60;
    final m = durationMin % 60;
    return m == 0 ? '$h h' : '$h h ${m.toString().padLeft(2, '0')}';
  }
}

/// Décode une « encoded polyline » de Google (précision 1e-5).
List<LatLng> decodePolyline(String encoded) {
  final points = <LatLng>[];
  var index = 0, lat = 0, lng = 0;
  int next() {
    var result = 0, shift = 0, b = 0;
    do {
      b = encoded.codeUnitAt(index++) - 63;
      result |= (b & 0x1f) << shift;
      shift += 5;
    } while (b >= 0x20 && index < encoded.length);
    return (result & 1) != 0 ? ~(result >> 1) : result >> 1;
  }

  while (index < encoded.length) {
    lat += next();
    if (index >= encoded.length) break;
    lng += next();
    points.add(LatLng(lat / 1e5, lng / 1e5));
  }
  return points;
}

abstract interface class RouteService {
  /// Trajet de [from] à [to]. Lève [ApiException] (`HORS_ZONE`…).
  Future<RouteInfo> route(LatLng from, LatLng to);
}

/// Trajet calculé par le serveur (GET /api/itineraire).
class ApiRouteService implements RouteService {
  ApiRouteService({required this.api, required this.session});

  final CorsoApiClient api;
  final SessionManager session;

  @override
  Future<RouteInfo> route(LatLng from, LatLng to) async {
    final query =
        'fromLat=${from.lat}&fromLng=${from.lng}&toLat=${to.lat}&toLng=${to.lng}';
    final body = await session.authorized(
      (token) => api.get('/itineraire?$query', bearer: token),
    );
    return RouteInfo.fromJson(body, from: from, to: to);
  }
}

/// Démonstration et tests : une route qui serpente un peu, et des bouchons
/// au-delà de 5 km (de quoi voir l'affichage du trafic).
class FakeRouteService implements RouteService {
  FakeRouteService({this.latency = Duration.zero, this.fails = false});

  final Duration latency;

  /// Simule un serveur injoignable.
  bool fails;

  @override
  Future<RouteInfo> route(LatLng from, LatLng to) async {
    if (latency > Duration.zero) await Future<void>.delayed(latency);
    if (fails) {
      throw const ApiException.network();
    }
    final km = estimateRoadKm(from, to);
    final minutes = (km * 3.2).round().clamp(1, 100000);
    final delay = km > 5 ? (minutes * 0.25).round() : 0;
    // Trois coudes entre les deux points, façon rues.
    final points = <LatLng>[
      from,
      LatLng(from.lat + (to.lat - from.lat) * 0.3, from.lng),
      LatLng(
        from.lat + (to.lat - from.lat) * 0.3,
        from.lng + (to.lng - from.lng) * 0.6,
      ),
      LatLng(to.lat, from.lng + (to.lng - from.lng) * 0.6),
      to,
    ];
    return RouteInfo(
      distanceKm: km,
      durationMin: minutes + delay,
      trafficDelayMin: delay,
      points: points,
      fromGoogle: true,
    );
  }
}
