import '../api_client.dart';
import '../auth/session.dart';
import '../places/places.dart';
import '../pricing/pricing.dart';
import '../vehicle_category.dart';

/// Étapes d'une course, telles que le serveur les renvoie.
enum CourseState {
  created('CREATED', 'Commandée'),
  searching('SEARCHING', 'Recherche d\'un transporteur'),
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
    this.scheduledAt,
    this.cancelReason,
  });

  factory Course.fromJson(Map<String, dynamic> json) {
    final pickup = json['pickup'] as Map<String, dynamic>;
    final drop = json['dropoff'] as Map<String, dynamic>;
    final km = (json['distanceKm'] as num).toDouble();
    return Course(
      id: json['id'] as String,
      state: CourseState.fromApi(json['status'] as String),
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
    );
  }

  final String id;
  final CourseState state;
  final VehicleCategory vehicle;

  /// Prix fixe en FCFA, payé au chargement.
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
}

abstract interface class CourseService {
  /// Commande au prix de [quote]. Lève [ApiException]
  /// (\`DEVIS_EXPIRE\`, \`DEVIS_DEJA_UTILISE\`, \`RESEAU\`…).
  Future<Course> order({
    required Quote quote,
    required VehicleCategory vehicle,
    required String pickupLabel,
    required Place destination,
    String landmark = '',
    DateTime? scheduledAt,
  });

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
    required Quote quote,
    required VehicleCategory vehicle,
    required String pickupLabel,
    required Place destination,
    String landmark = '',
    DateTime? scheduledAt,
  }) async => Course.fromJson(
    await session.authorized(
      (token) => api.post(
        '/courses',
        body: {
          'quoteId': quote.id,
          'vehicle': vehicle.apiValue,
          'pickupLabel': pickupLabel,
          'destination': {
            'name': destination.name,
            'area': destination.area,
            'landmark': landmark,
          },
          'scheduledAt': scheduledAt?.toUtc().toIso8601String(),
        },
        bearer: token,
      ),
    ),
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
  FakeCourseService({this.latency = Duration.zero});

  final Duration latency;
  final List<Course> _courses = [];
  var _count = 0;

  @override
  Future<Course> order({
    required Quote quote,
    required VehicleCategory vehicle,
    required String pickupLabel,
    required Place destination,
    String landmark = '',
    DateTime? scheduledAt,
  }) async {
    if (latency > Duration.zero) await Future<void>.delayed(latency);
    final course = Course(
      id: 'course-${++_count}',
      state: CourseState.searching,
      vehicle: vehicle,
      price: quote.priceFor(vehicle),
      handlers: quote.handlers,
      pickupLabel: pickupLabel,
      dropoff: destination,
      landmark: landmark,
      distanceKm: quote.distanceKm,
      durationMin: quote.durationMin,
      deliveryCode: (1000 + _count * 1379 % 9000).toString(),
      createdAt: DateTime.now(),
      scheduledAt: scheduledAt,
    );
    _courses.insert(0, course);
    return course;
  }

  @override
  Future<List<Course>> mine() async {
    if (latency > Duration.zero) await Future<void>.delayed(latency);
    return List.unmodifiable(_courses);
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
    );
    _courses[i] = cancelled;
    return cancelled;
  }
}
