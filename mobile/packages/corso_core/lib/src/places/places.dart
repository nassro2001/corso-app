import 'dart:convert';
import 'dart:math' as math;

import '../api_client.dart';
import '../auth/session.dart';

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
    this.position,
    this.km,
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

  /// `null` pour une suggestion de recherche pas encore choisie
  /// (voir [PlaceSearch.resolve]).
  final LatLng? position;

  /// Distance estimée par la route depuis le point de chargement (le devis
  /// du serveur donne la distance exacte) ; `null` sans position.
  final double? km;

  /// Nom donné par le client à une adresse enregistrée (« Entrepôt Yopougon »).
  final String? label;

  /// « ~14 km » (vide sans position) : une estimation, arrondie pour ne pas
  /// contredire la distance exacte que le serveur donne avec les offres.
  String get kmLabel => km == null ? '' : '~${math.max(1, km!.round())} km';

  /// Durée estimée en ville (environ 3,2 min par km à Abidjan).
  String get minutesLabel => km == null ? '' : '~${(km! * 3.2).round()} min';

  /// Même lieu, distance recalculée depuis [origin] (le point de chargement
  /// réel) : c'est ce calcul que font les offres, les deux chiffres
  /// concordent.
  Place from(LatLng origin) => position == null
      ? this
      : Place(
          id: id,
          name: name,
          area: area,
          position: position,
          km: (estimateRoadKm(origin, position!) * 10).round() / 10,
          label: label,
        );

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
  /// Adresses enregistrées par le client, dans l'ordre d'ajout (dernière
  /// liste chargée, voir [loadSaved]).
  List<Place> get saved;

  /// Recharge les adresses enregistrées. Lève [ApiException].
  Future<List<Place>> loadSaved();

  /// Enregistre [place] (avec sa position) sous le nom [label]. Lève
  /// [ApiException] (`HORS_ZONE`, `TROP_D_ADRESSES`…).
  Future<Place> savePlace(Place place, String label);

  /// Renomme une adresse enregistrée. Lève [ApiException].
  Future<Place> renameSaved(String id, String label);

  /// Supprime une adresse enregistrée. Lève [ApiException].
  Future<void> removeSaved(String id);

  List<Place> get recent;

  /// Suggestions pour [query] ; elles peuvent être sans position.
  Future<List<Place>> search(String query);

  /// Lieu choisi, avec sa position et sa distance. Lève [ApiException].
  Future<Place> resolve(Place place);
  Place? byId(String id);

  /// Point choisi sur la carte, nommé par l'adresse la plus proche. Lève
  /// [ApiException] (`HORS_ZONE`, `ADRESSE_INTROUVABLE`,
  /// `RECHERCHE_INDISPONIBLE`, `RESEAU`).
  Future<Place> reverse(LatLng at);
}

/// Adresses enregistrées, au plus, par compte.
const maxSaved = 20;

const _savedNotFound = ApiException(
  statusCode: 404,
  code: 'ADRESSE_INTROUVABLE',
  message: 'Adresse enregistrée introuvable.',
);

/// Identifiant d'un point posé sur la carte.
String mapPointId(LatLng at) =>
    'carte:${at.lat.toStringAsFixed(5)},${at.lng.toStringAsFixed(5)}';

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
  Place? byId(String id) => _byId(id);

  Place? _byId(String id) {
    for (final p in _places) {
      if (p.id == id) return p;
    }
    return null;
  }

  late final List<Place> _saved = [
    _byId('ziyop')!.withLabel('Entrepôt Yopougon'),
    _byId('port')!.withLabel('Port, Vridi'),
  ];
  var _savedCount = 0;

  @override
  List<Place> get saved => List.unmodifiable(_saved);

  @override
  Future<List<Place>> loadSaved() async => saved;

  @override
  Future<Place> savePlace(Place place, String label) async {
    if (_saved.length >= maxSaved) {
      throw const ApiException(
        statusCode: 429,
        code: 'TROP_D_ADRESSES',
        message: 'Vous avez déjà 20 adresses.',
      );
    }
    final saved = Place(
      id: 'enr-${++_savedCount}',
      name: place.name,
      area: place.area,
      position: place.position,
      km: place.km,
      label: label.trim(),
    );
    _saved.add(saved);
    return saved;
  }

  @override
  Future<Place> renameSaved(String id, String label) async {
    final i = _saved.indexWhere((p) => p.id == id);
    if (i < 0) throw _savedNotFound;
    return _saved[i] = _saved[i].withLabel(label.trim());
  }

  @override
  Future<void> removeSaved(String id) async {
    if (!_saved.any((p) => p.id == id)) throw _savedNotFound;
    _saved.removeWhere((p) => p.id == id);
  }

  @override
  List<Place> get recent => [byId('adjame')!, byId('riviera')!];

  @override
  Future<Place> resolve(Place place) async => place;

  /// Sans Google : « Près de » le lieu connu le plus proche.
  @override
  Future<Place> reverse(LatLng at) async {
    final nearest = _places.reduce(
      (a, b) =>
          estimateRoadKm(at, a.position!) <= estimateRoadKm(at, b.position!)
          ? a
          : b,
    );
    return Place.at(
      id: mapPointId(at),
      name: 'Près de ${nearest.name}',
      area: nearest.area,
      position: at,
    );
  }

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

/// Recherche d'adresse Google Places, relayée par le serveur CORSO (la clé
/// Google n'est jamais dans l'appli). Adresses enregistrées : `/adresses`.
class ApiPlaceSearch implements PlaceSearch {
  ApiPlaceSearch({
    required this.api,
    required this.session,
    required this.origin,
  });

  final CorsoApiClient api;
  final SessionManager session;

  /// Point de chargement actuel (biais de recherche et distance).
  final LatLng Function() origin;

  final _examples = FakePlaceSearch();
  final List<Place> _recent = [];
  final Map<String, Place> _known = {};

  /// Jeton de session Google : le même pour toutes les frappes d'une
  /// recherche et pour le lieu choisi ; renouvelé après chaque choix.
  String _token = _newToken();

  static String _newToken() {
    final r = math.Random.secure();
    return base64Url
        .encode(List.generate(18, (_) => r.nextInt(256)))
        .replaceAll('=', '');
  }

  List<Place> _saved = const [];

  @override
  List<Place> get saved => _saved;

  Place _fromSaved(Map<String, dynamic> p) {
    final position = LatLng(
      (p['lat'] as num).toDouble(),
      (p['lng'] as num).toDouble(),
    );
    return Place(
      id: p['id'] as String,
      name: p['name'] as String,
      area: p['area'] as String? ?? '',
      position: position,
      km: (estimateRoadKm(origin(), position) * 10).round() / 10,
      label: p['label'] as String,
    );
  }

  @override
  Future<List<Place>> loadSaved() async {
    final body = await session.authorized(
      (token) => api.get('/adresses', bearer: token),
    );
    return _saved = List.unmodifiable([
      for (final p
          in (body['places'] as List<dynamic>).cast<Map<String, dynamic>>())
        _fromSaved(p),
    ]);
  }

  @override
  Future<Place> savePlace(Place place, String label) async {
    final at = place.position!;
    final saved = _fromSaved(
      await session.authorized(
        (token) => api.post(
          '/adresses',
          body: {
            'label': label.trim(),
            'name': place.name,
            'area': place.area,
            'lat': at.lat,
            'lng': at.lng,
          },
          bearer: token,
        ),
      ),
    );
    _saved = List.unmodifiable([..._saved, saved]);
    return saved;
  }

  @override
  Future<Place> renameSaved(String id, String label) async {
    final renamed = _fromSaved(
      await session.authorized(
        (token) => api.patch(
          '/adresses/${Uri.encodeComponent(id)}',
          body: {'label': label.trim()},
          bearer: token,
        ),
      ),
    );
    _saved = List.unmodifiable([
      for (final p in _saved) p.id == id ? renamed : p,
    ]);
    return renamed;
  }

  @override
  Future<void> removeSaved(String id) async {
    await session.authorized(
      (token) =>
          api.delete('/adresses/${Uri.encodeComponent(id)}', bearer: token),
    );
    _saved = List.unmodifiable([
      for (final p in _saved)
        if (p.id != id) p,
    ]);
  }

  @override
  List<Place> get recent =>
      _recent.isEmpty ? _examples.recent : List.unmodifiable(_recent);

  @override
  Place? byId(String id) {
    for (final p in _saved) {
      if (p.id == id) return p;
    }
    return _known[id] ?? _examples.byId(id);
  }

  @override
  Future<List<Place>> search(String query) async {
    final q = query.trim();
    if (q.length < 2) return const [];
    final from = origin();
    final query0 = Uri(
      queryParameters: {
        'q': q,
        'session': _token,
        'lat': '${from.lat}',
        'lng': '${from.lng}',
      },
    ).query;
    final body = await session.authorized(
      (token) => api.get('/lieux?$query0', bearer: token),
    );
    return [
      for (final s
          in (body['suggestions'] as List<dynamic>)
              .cast<Map<String, dynamic>>())
        Place(
          id: s['id'] as String,
          name: s['name'] as String,
          area: s['area'] as String? ?? '',
        ),
    ];
  }

  @override
  Future<Place> resolve(Place place) async {
    if (place.position != null) return place;
    final id = Uri.encodeComponent(place.id);
    final body = await session.authorized(
      (token) => api.get('/lieux/$id?session=$_token', bearer: token),
    );
    _token = _newToken();
    final position = LatLng(
      (body['lat'] as num).toDouble(),
      (body['lng'] as num).toDouble(),
    );
    final resolved = Place(
      id: place.id,
      name: place.name,
      area: place.area,
      position: position,
      km: (estimateRoadKm(origin(), position) * 10).round() / 10,
    );
    _known[resolved.id] = resolved;
    _recent
      ..removeWhere((p) => p.id == resolved.id)
      ..insert(0, resolved);
    if (_recent.length > 5) _recent.removeLast();
    return resolved;
  }

  @override
  Future<Place> reverse(LatLng at) async {
    final query = Uri(
      queryParameters: {'lat': '${at.lat}', 'lng': '${at.lng}'},
    ).query;
    final body = await session.authorized(
      (token) => api.get('/lieux/adresse?$query', bearer: token),
    );
    final place = Place(
      id: mapPointId(at),
      name: body['name'] as String,
      area: body['area'] as String? ?? '',
      position: at,
      km: (estimateRoadKm(origin(), at) * 10).round() / 10,
    );
    _known[place.id] = place;
    return place;
  }
}
