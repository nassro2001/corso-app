import 'dart:math' as math;

/// Coordonnées GPS.
class LatLng {
  const LatLng(this.lat, this.lng);

  final double lat;
  final double lng;

  Map<String, Object> toJson() => {'lat': lat, 'lng': lng};
}

/// Point de chargement par défaut tant que la position GPS n'est pas
/// branchée : Zone 4, Marcory (Abidjan).
const defaultPickup = LatLng(5.2939, -3.9862);

/// Distance estimée par la route : vol d'oiseau × 1,4 (lagune, ponts).
/// Même calcul que le serveur quand il n'a pas de clé Google.
double estimateRoadKm(LatLng a, LatLng b) {
  double rad(double d) => d * math.pi / 180;
  final dLat = rad(b.lat - a.lat);
  final dLng = rad(b.lng - a.lng);
  final h =
      math.pow(math.sin(dLat / 2), 2) +
      math.cos(rad(a.lat)) *
          math.cos(rad(b.lat)) *
          math.pow(math.sin(dLng / 2), 2);
  return 2 * 6371 * math.asin(math.sqrt(h)) * 1.4;
}

/// Un lieu de chargement ou de livraison.
class Place {
  const Place({
    required this.id,
    required this.name,
    required this.area,
    required this.position,
    required this.km,
    this.label,
  });

  /// Lieu dont la distance est estimée depuis [defaultPickup].
  factory Place.at({
    required String id,
    required String name,
    required String area,
    required LatLng position,
  }) => Place(
    id: id,
    name: name,
    area: area,
    position: position,
    km: (estimateRoadKm(defaultPickup, position) * 10).round() / 10,
  );

  final String id;
  final String name;

  /// Commune ou quartier (« Port-Bouët »).
  final String area;

  final LatLng position;

  /// Distance estimée par la route depuis le point de chargement (le devis
  /// du serveur donne la distance exacte).
  final double km;

  /// Nom donné par le client à une adresse enregistrée (« Entrepôt Yopougon »).
  final String? label;

  /// « 14,2 km ».
  String get kmLabel => '${km.toStringAsFixed(1).replaceAll('.', ',')} km';

  /// Durée estimée en ville (environ 3,2 min par km à Abidjan).
  String get minutesLabel => '~${(km * 3.2).round()} min';

  Place withLabel(String label) => Place(
    id: id,
    name: name,
    area: area,
    position: position,
    km: km,
    label: label,
  );
}

abstract interface class PlaceSearch {
  List<Place> get saved;
  List<Place> get recent;
  Future<List<Place>> search(String query);
  Place? byId(String id);
}

/// En attendant Google Places : quelques lieux d'Abidjan avec leurs vraies
/// coordonnées ; distances estimées depuis Zone 4, Marcory.
class FakePlaceSearch implements PlaceSearch {
  static final _places = [
    Place.at(
      id: 'port',
      name: 'Port autonome, Vridi',
      area: 'Port-Bouët',
      position: const LatLng(5.2605, -4.0020),
    ),
    Place.at(
      id: 'zivridi',
      name: 'Zone industrielle de Vridi',
      area: 'Port-Bouët',
      position: const LatLng(5.2500, -3.9850),
    ),
    Place.at(
      id: 'canal',
      name: 'Vridi Canal',
      area: 'Port-Bouët',
      position: const LatLng(5.2440, -4.0060),
    ),
    Place.at(
      id: 'aero',
      name: 'Aéroport FHB',
      area: 'Port-Bouët',
      position: const LatLng(5.2614, -3.9263),
    ),
    Place.at(
      id: 'adjame',
      name: "Marché d'Adjamé",
      area: 'Adjamé',
      position: const LatLng(5.3600, -4.0230),
    ),
    Place.at(
      id: 'riviera',
      name: 'Riviera 3',
      area: 'Cocody',
      position: const LatLng(5.3720, -3.9520),
    ),
    Place.at(
      id: 'ziyop',
      name: 'Zone industrielle de Yopougon',
      area: 'Yopougon',
      position: const LatLng(5.3530, -4.0800),
    ),
    Place.at(
      id: 'plateau',
      name: 'Cité administrative',
      area: 'Plateau',
      position: const LatLng(5.3250, -4.0190),
    ),
    Place.at(
      id: 'bassam',
      name: 'Gare de Bassam',
      area: 'Treichville',
      position: const LatLng(5.3000, -4.0050),
    ),
    Place.at(
      id: 'abobo',
      name: 'Abobo Gare',
      area: 'Abobo',
      position: const LatLng(5.4180, -4.0200),
    ),
  ];

  @override
  Place? byId(String id) {
    for (final p in _places) {
      if (p.id == id) return p;
    }
    return null;
  }

  @override
  List<Place> get saved => [
    byId('ziyop')!.withLabel('Entrepôt Yopougon'),
    byId('port')!.withLabel('Port, Vridi'),
  ];

  @override
  List<Place> get recent => [byId('adjame')!, byId('riviera')!];

  @override
  Future<List<Place>> search(String query) async {
    final q = normalizeForSearch(query.trim());
    if (q.isEmpty) return const [];
    return [
      for (final p in _places)
        if (normalizeForSearch('${p.name} ${p.area}').contains(q)) p,
    ];
  }
}

/// Minuscules et sans accents : « Adjamé » trouve « adjame ».
String normalizeForSearch(String text) {
  const from = 'àâäáãèéêëìíîïòóôöõùúûüçñ';
  const to = 'aaaaaeeeeiiiiooooouuuucn';
  final lower = text.toLowerCase();
  final out = StringBuffer();
  for (final ch in lower.split('')) {
    final i = from.indexOf(ch);
    out.write(i >= 0 ? to[i] : ch);
  }
  return out.toString();
}
