/// Un lieu de chargement ou de livraison.
class Place {
  const Place({
    required this.id,
    required this.name,
    required this.area,
    required this.km,
    this.label,
  });

  final String id;
  final String name;

  /// Commune ou quartier (« Port-Bouët »).
  final String area;

  /// Distance par la route depuis le point de chargement.
  final double km;

  /// Nom donné par le client à une adresse enregistrée (« Entrepôt Yopougon »).
  final String? label;

  /// « 14,2 km ».
  String get kmLabel => '${km.toStringAsFixed(1).replaceAll('.', ',')} km';

  /// Durée estimée en ville (environ 3,2 min par km à Abidjan).
  String get minutesLabel => '~${(km * 3.2).round()} min';

  Place withLabel(String label) =>
      Place(id: id, name: name, area: area, km: km, label: label);
}

abstract interface class PlaceSearch {
  List<Place> get saved;
  List<Place> get recent;
  Future<List<Place>> search(String query);
  Place? byId(String id);
}

/// En attendant le géocodage (Google Places ou OpenStreetMap) : quelques
/// lieux d'Abidjan, distances depuis Zone 4, Marcory.
class FakePlaceSearch implements PlaceSearch {
  static const _places = [
    Place(
      id: 'port',
      name: 'Port autonome, Vridi',
      area: 'Port-Bouët',
      km: 14.2,
    ),
    Place(
      id: 'zivridi',
      name: 'Zone industrielle de Vridi',
      area: 'Port-Bouët',
      km: 15.0,
    ),
    Place(id: 'canal', name: 'Vridi Canal', area: 'Port-Bouët', km: 16.1),
    Place(id: 'aero', name: 'Aéroport FHB', area: 'Port-Bouët', km: 12.4),
    Place(id: 'adjame', name: 'Marché d\'Adjamé', area: 'Adjamé', km: 9.8),
    Place(id: 'riviera', name: 'Riviera 3', area: 'Cocody', km: 11.5),
    Place(
      id: 'ziyop',
      name: 'Zone industrielle de Yopougon',
      area: 'Yopougon',
      km: 17.3,
    ),
    Place(id: 'plateau', name: 'Cité administrative', area: 'Plateau', km: 6.9),
    Place(id: 'bassam', name: 'Gare de Bassam', area: 'Treichville', km: 5.2),
    Place(id: 'abobo', name: 'Abobo Gare', area: 'Abobo', km: 16.8),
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
