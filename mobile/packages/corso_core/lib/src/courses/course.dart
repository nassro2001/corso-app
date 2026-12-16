import 'dart:typed_data';

import '../api_client.dart';
import '../auth/session.dart';
import '../places/places.dart';
import '../pricing/offers.dart';
import '../vehicle_category.dart';

/// Étapes d'une course, telles que le serveur les renvoie.
enum CourseState {
  created('CREATED', 'Commandée'),
  searching('SEARCHING', 'En attente du transporteur'),
  accepted('ACCEPTED', 'Transporteur trouvé'),
  enRoute('EN_ROUTE', 'En route vers le chargement'),
  arrivedAtPickup('ARRIVED_AT_PICKUP', 'Arrivé au chargement'),
  loaded('LOADED', 'En livraison'),
  delivered('DELIVERED', 'Livrée'),
  closed('CLOSED', 'Terminée'),
  cancelled('CANCELLED', 'Annulée'),
  disputed('DISPUTED', 'Litige en cours');

  const CourseState(this.apiValue, this.label);

  final String apiValue;
  final String label;

  static CourseState fromApi(String value) => CourseState.values.firstWhere(
    (s) => s.apiValue == value,
    orElse: () => CourseState.created,
  );

  /// Course encore en cours (ni terminée, ni annulée).
  bool get isActive => switch (this) {
    delivered || closed || cancelled => false,
    _ => true,
  };

  /// Le client peut encore annuler (avant le chargement).
  bool get canCancel => switch (this) {
    created || searching || accepted || enRoute || arrivedAtPickup => true,
    _ => false,
  };
}

/// Une commande du client.
class Course {
  const Course({
    required this.id,
    required this.state,
    required this.vehicle,
    required this.price,
    required this.handlers,
    required this.pickupLabel,
    required this.dropoff,
    required this.landmark,
    required this.distanceKm,
    required this.durationMin,
    required this.deliveryCode,
    required this.createdAt,
    this.carrierName,
    this.scheduledAt,
    this.cancelReason,
    this.photoIds = const [],
  });

  factory Course.fromJson(Map<String, dynamic> json) {
    final pickup = json['pickup'] as Map<String, dynamic>;
    final drop = json['dropoff'] as Map<String, dynamic>;
    final km = (json['distanceKm'] as num).toDouble();
    return Course(
      id: json['id'] as String,
      state: CourseState.fromApi(json['status'] as String),
      carrierName: json['carrierName'] as String?,
      vehicle: VehicleCategory.fromApi(json['vehicle'] as String),
      price: json['price'] as int,
      handlers: json['handlers'] as int? ?? 0,
      pickupLabel: pickup['label'] as String,
      dropoff: Place(
        id: json['id'] as String,
        name: drop['name'] as String,
        area: drop['area'] as String? ?? '',
        position: LatLng(
          (drop['lat'] as num).toDouble(),
          (drop['lng'] as num).toDouble(),
        ),
        km: km,
      ),
      landmark: drop['landmark'] as String? ?? '',
      distanceKm: km,
      durationMin: json['durationMin'] as int,
      deliveryCode: json['deliveryCode'] as String,
      createdAt: DateTime.parse(json['createdAt'] as String),
      scheduledAt: json['scheduledAt'] == null
          ? null
          : DateTime.parse(json['scheduledAt'] as String),
      cancelReason: json['cancelReason'] as String?,
      photoIds: [
        for (final id in json['photoIds'] as List<dynamic>? ?? const [])
          id as String,
      ],
    );
  }

  final String id;
  final CourseState state;

  /// Transporteur choisi ; `null` pour les anciennes commandes.
  final String? carrierName;
  final VehicleCategory vehicle;

  /// Prix de l'offre choisie, en FCFA, payé au chargement.
  final int price;
  final int handlers;
  final String pickupLabel;
  final Place dropoff;
  final String landmark;
  final double distanceKm;
  final int durationMin;

  /// Code à donner au chauffeur à la livraison.
  final String deliveryCode;
  final DateTime createdAt;
  final DateTime? scheduledAt;
  final String? cancelReason;

  /// Photos de la marchandise (voir [CourseService.photo]).
  final List<String> photoIds;
}

abstract interface class CourseService {
  /// Commande l'offre choisie. Lève [ApiException]
  /// (`OFFRE_EXPIREE`, `DEMANDE_DEJA_UTILISEE`, `PHOTO_INTROUVABLE`…).
  Future<Course> order({
    required CarrierOffer offer,
    required String pickupLabel,
    required Place destination,
    String landmark = '',
    List<String> photoIds = const [],
  });

  /// Envoie une photo de la marchandise avant de commander (2 Mo au plus) ;
  /// renvoie son identifiant. Lève [ApiException] (`PHOTO_INVALIDE`…).
  Future<String> uploadPhoto(
    Uint8List bytes, {
    String contentType = 'image/jpeg',
  });

  /// Une photo de la marchandise, envoyée par ce client.
  Future<Uint8List> photo(String id);

  /// Les commandes du client, de la plus récente à la plus ancienne.
  Future<List<Course>> mine();

  /// Annule avant le chargement. Lève [ApiException] (\`ANNULATION_IMPOSSIBLE\`).
  Future<Course> cancel(String id, {String? reason});
}

/// Commandes sur le serveur CORSO (\`/courses\`).
class ApiCourseService implements CourseService {
  ApiCourseService({required this.api, required this.session});

  final CorsoApiClient api;
  final SessionManager session;

  @override
  Future<Course> order({
    required CarrierOffer offer,
    required String pickupLabel,
    required Place destination,
    String landmark = '',
    List<String> photoIds = const [],
  }) async => Course.fromJson(
    await session.authorized(
      (token) => api.post(
        '/courses',
        body: {
          'offerId': offer.id,
          'pickupLabel': pickupLabel,
          'destination': {
            'name': destination.name,
            'area': destination.area,
            'landmark': landmark,
          },
          if (photoIds.isNotEmpty) 'photoIds': photoIds,
        },
        bearer: token,
      ),
    ),
  );

  @override
  Future<String> uploadPhoto(
    Uint8List bytes, {
    String contentType = 'image/jpeg',
  }) async {
    final body = await session.authorized(
      (token) => api.postBytes(
        '/photos',
        bytes: bytes,
        contentType: contentType,
        bearer: token,
      ),
    );
    return body['id'] as String;
  }

  @override
  Future<Uint8List> photo(String id) => session.authorized(
    (token) =>
        api.getBytes('/photos/${Uri.encodeComponent(id)}', bearer: token),
  );

  @override
  Future<List<Course>> mine() async {
    final body = await session.authorized(
      (token) => api.get('/courses', bearer: token),
    );
    return [
      for (final c
          in (body['courses'] as List<dynamic>).cast<Map<String, dynamic>>())
        Course.fromJson(c),
    ];
  }

  @override
  Future<Course> cancel(String id, {String? reason}) async => Course.fromJson(
    await session.authorized(
      (token) => api.post(
        '/courses/${Uri.encodeComponent(id)}/annulation',
        body: {'reason': ?reason},
        bearer: token,
      ),
    ),
  );
}

/// Démonstration et tests : commandes gardées en mémoire.
class FakeCourseService implements CourseService {
  FakeCourseService({
    this.latency = Duration.zero,
    List<Course> initial = const [],
  }) : _courses = [...initial];

  final Duration latency;
  final List<Course> _courses;
  var _count = 0;

  @override
  Future<Course> order({
    required CarrierOffer offer,
    required String pickupLabel,
    required Place destination,
    String landmark = '',
    List<String> photoIds = const [],
  }) async {
    if (latency > Duration.zero) await Future<void>.delayed(latency);
    final course = Course(
      photoIds: photoIds,
      id: 'course-${++_count}',
      state: CourseState.searching,
      carrierName: offer.name,
      vehicle: offer.vehicle,
      price: offer.price,
      handlers: 0,
      pickupLabel: pickupLabel,
      dropoff: destination,
      landmark: landmark,
      distanceKm: destination.km ?? 0,
      durationMin: ((destination.km ?? 0) * 3.2).round(),
      deliveryCode: (1000 + _count * 1379 % 9000).toString(),
      createdAt: DateTime.now(),
    );
    _courses.insert(0, course);
    return course;
  }

  @override
  Future<List<Course>> mine() async {
    if (latency > Duration.zero) await Future<void>.delayed(latency);
    return List.unmodifiable(_courses);
  }

  final Map<String, Uint8List> _photos = {};

  @override
  Future<String> uploadPhoto(
    Uint8List bytes, {
    String contentType = 'image/jpeg',
  }) async {
    if (latency > Duration.zero) await Future<void>.delayed(latency);
    final id = 'photo-${_photos.length + 1}';
    _photos[id] = bytes;
    return id;
  }

  @override
  Future<Uint8List> photo(String id) async {
    final bytes = _photos[id];
    if (bytes == null) {
      throw const ApiException(
        statusCode: 404,
        code: 'PHOTO_INTROUVABLE',
        message: 'Photo introuvable.',
      );
    }
    return bytes;
  }

  @override
  Future<Course> cancel(String id, {String? reason}) async {
    if (latency > Duration.zero) await Future<void>.delayed(latency);
    final i = _courses.indexWhere((c) => c.id == id);
    final c = _courses[i];
    if (!c.state.canCancel) {
      throw const ApiException(
        statusCode: 409,
        code: 'ANNULATION_IMPOSSIBLE',
        message: 'Cette commande ne peut plus être annulée.',
      );
    }
    final cancelled = Course(
      id: c.id,
      state: CourseState.cancelled,
      carrierName: c.carrierName,
      vehicle: c.vehicle,
      price: c.price,
      handlers: c.handlers,
      pickupLabel: c.pickupLabel,
      dropoff: c.dropoff,
      landmark: c.landmark,
      distanceKm: c.distanceKm,
      durationMin: c.durationMin,
      deliveryCode: c.deliveryCode,
      createdAt: c.createdAt,
      scheduledAt: c.scheduledAt,
      cancelReason: reason,
      photoIds: c.photoIds,
    );
    _courses[i] = cancelled;
    return cancelled;
  }
}

/// Historique de démonstration : une course en cours, une programmée,
/// des livrées et une annulée, réparties sur deux mois avant [now].
List<Course> sampleCourseHistory(DateTime now) {
  Course course(
    int n, {
    required CourseState state,
    required String carrier,
    required VehicleCategory vehicle,
    required int price,
    required String pickup,
    required String name,
    required String area,
    required double lat,
    required double lng,
    required double km,
    required Duration ago,
    Duration? inFuture,
  }) => Course(
    id: 'demo-$n',
    state: state,
    carrierName: carrier,
    vehicle: vehicle,
    price: price,
    handlers: 0,
    pickupLabel: pickup,
    dropoff: Place(
      id: 'demo-$n',
      name: name,
      area: area,
      position: LatLng(lat, lng),
      km: km,
    ),
    landmark: '',
    distanceKm: km,
    durationMin: (km * 3.2).round(),
    deliveryCode: (2000 + n * 1379 % 7000).toString(),
    createdAt: now.subtract(ago),
    scheduledAt: inFuture == null ? null : now.add(inFuture),
  );

  return [
    course(
      1,
      state: CourseState.enRoute,
      carrier: 'Koffi Yao',
      vehicle: VehicleCategory.truck3_5t,
      price: 45000,
      pickup: 'Zone 4, Marcory',
      name: 'Port autonome d\'Abidjan',
      area: 'Treichville',
      lat: 5.2830,
      lng: -4.0050,
      km: 6.2,
      ago: const Duration(minutes: 40),
    ),
    course(
      2,
      state: CourseState.accepted,
      carrier: 'Transports Bamba',
      vehicle: VehicleCategory.truck10t,
      price: 180000,
      pickup: 'Zone industrielle, Yopougon',
      name: 'Marché de Bouaké',
      area: 'Bouaké',
      lat: 7.6900,
      lng: -5.0300,
      km: 348,
      ago: const Duration(hours: 5),
      inFuture: const Duration(days: 2, hours: 3),
    ),
    course(
      3,
      state: CourseState.closed,
      carrier: 'Ibrahim Touré',
      vehicle: VehicleCategory.pickup,
      price: 18500,
      pickup: 'Zone 4, Marcory',
      name: 'Cocody Riviera 2',
      area: 'Cocody',
      lat: 5.3600,
      lng: -3.9600,
      km: 11.4,
      ago: const Duration(days: 3),
    ),
    course(
      4,
      state: CourseState.delivered,
      carrier: 'Koffi Yao',
      vehicle: VehicleCategory.truck3_5t,
      price: 52000,
      pickup: 'Zone 4, Marcory',
      name: 'Gare de Bassam',
      area: 'Grand-Bassam',
      lat: 5.2000,
      lng: -3.7400,
      km: 34,
      ago: const Duration(days: 9),
    ),
    course(
      5,
      state: CourseState.cancelled,
      carrier: 'Aya Logistique',
      vehicle: VehicleCategory.van,
      price: 25000,
      pickup: 'Plateau',
      name: 'Aéroport FHB',
      area: 'Port-Bouët',
      lat: 5.2550,
      lng: -3.9300,
      km: 14,
      ago: const Duration(days: 17),
    ),
    course(
      6,
      state: CourseState.closed,
      carrier: 'Transports Bamba',
      vehicle: VehicleCategory.truck5t,
      price: 95000,
      pickup: 'Zone industrielle, Yopougon',
      name: 'Usine SIR',
      area: 'Vridi',
      lat: 5.2500,
      lng: -4.0100,
      km: 21,
      ago: const Duration(days: 41),
    ),
  ];
}
