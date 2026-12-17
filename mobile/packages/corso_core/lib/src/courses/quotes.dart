import '../api_client.dart';
import '../auth/session.dart';
import '../places/places.dart';
import '../pricing/offers.dart';
import '../vehicle_category.dart';

/// Où en est une demande de devis.
enum QuoteState {
  open('OPEN', 'En attente de réponses'),
  cancelled('CANCELLED', 'Retirée'),
  closed('CLOSED', 'Close');

  const QuoteState(this.apiValue, this.label);

  final String apiValue;
  final String label;

  static QuoteState fromApi(String value) => QuoteState.values.firstWhere(
    (s) => s.apiValue == value,
    orElse: () => QuoteState.closed,
  );
}

/// Ce que le client demande : un chargement que les offres immédiates ne
/// couvrent pas (déménagement, plusieurs trajets, machine…).
class QuoteDraft {
  const QuoteDraft({
    required this.pickupLabel,
    required this.pickup,
    required this.dropoff,
    required this.goods,
    required this.description,
    this.vehicle,
    this.trips = 1,
    this.handlers = 0,
    this.scheduledAt,
    this.photoIds = const [],
  });

  final String pickupLabel;
  final LatLng pickup;

  /// Lieu de livraison, avec sa position.
  final Place dropoff;
  final GoodsType goods;

  /// `null` : le client laisse les transporteurs proposer.
  final VehicleCategory? vehicle;
  final int trips;
  final int handlers;

  /// `null` : dès que possible.
  final DateTime? scheduledAt;
  final String description;
  final List<String> photoIds;

  static const minDescription = 10;
  static const maxDescription = 1000;
  static const maxTrips = 20;
}

/// Une demande de devis envoyée.
class QuoteRequest {
  const QuoteRequest({
    required this.id,
    required this.state,
    required this.pickupLabel,
    required this.dropoffName,
    required this.dropoffArea,
    required this.goods,
    required this.trips,
    required this.handlers,
    required this.description,
    required this.createdAt,
    this.vehicle,
    this.scheduledAt,
    this.photoIds = const [],
  });

  factory QuoteRequest.fromJson(Map<String, dynamic> json) {
    final pickup = json['pickup'] as Map<String, dynamic>;
    final drop = json['dropoff'] as Map<String, dynamic>;
    final goods = json['goods'] as String;
    final vehicle = json['vehicle'] as String?;
    return QuoteRequest(
      id: json['id'] as String,
      state: QuoteState.fromApi(json['status'] as String),
      pickupLabel: pickup['label'] as String,
      dropoffName: drop['name'] as String,
      dropoffArea: drop['area'] as String? ?? '',
      goods: GoodsType.values.firstWhere(
        (g) => g.apiValue == goods,
        orElse: () => GoodsType.other,
      ),
      vehicle: vehicle == null ? null : VehicleCategory.fromApi(vehicle),
      trips: json['trips'] as int? ?? 1,
      handlers: json['handlers'] as int? ?? 0,
      scheduledAt: json['scheduledAt'] == null
          ? null
          : DateTime.parse(json['scheduledAt'] as String),
      description: json['description'] as String,
      photoIds: [
        for (final id in json['photoIds'] as List<dynamic>? ?? const [])
          id as String,
      ],
      createdAt: DateTime.parse(json['createdAt'] as String),
    );
  }

  final String id;
  final QuoteState state;
  final String pickupLabel;
  final String dropoffName;
  final String dropoffArea;
  final GoodsType goods;
  final VehicleCategory? vehicle;
  final int trips;
  final int handlers;
  final DateTime? scheduledAt;
  final String description;
  final List<String> photoIds;
  final DateTime createdAt;

  QuoteRequest _withState(QuoteState s) => QuoteRequest(
    id: id,
    state: s,
    pickupLabel: pickupLabel,
    dropoffName: dropoffName,
    dropoffArea: dropoffArea,
    goods: goods,
    vehicle: vehicle,
    trips: trips,
    handlers: handlers,
    scheduledAt: scheduledAt,
    description: description,
    photoIds: photoIds,
    createdAt: createdAt,
  );
}

abstract interface class QuoteService {
  /// Envoie la demande. Lève [ApiException] (`HORS_ZONE`, `DATE_PASSEE`,
  /// `PHOTO_INTROUVABLE`, `TROP_DE_DEVIS`…).
  Future<QuoteRequest> request(QuoteDraft draft);

  /// Les demandes du client, la plus récente d'abord.
  Future<List<QuoteRequest>> mine();

  /// Retire une demande encore ouverte. Lève [ApiException] (`DEVIS_CLOS`).
  Future<QuoteRequest> withdraw(String id);
}

/// Demandes de devis sur le serveur CORSO (`/devis`).
class ApiQuoteService implements QuoteService {
  ApiQuoteService({required this.api, required this.session});

  final CorsoApiClient api;
  final SessionManager session;

  @override
  Future<QuoteRequest> request(QuoteDraft d) async {
    final drop = d.dropoff.position!;
    return QuoteRequest.fromJson(
      await session.authorized(
        (token) => api.post(
          '/devis',
          body: {
            'pickup': {
              'label': d.pickupLabel,
              'lat': d.pickup.lat,
              'lng': d.pickup.lng,
            },
            'dropoff': {
              'name': d.dropoff.name,
              'area': d.dropoff.area,
              'lat': drop.lat,
              'lng': drop.lng,
            },
            'goods': d.goods.apiValue,
            'vehicle': d.vehicle?.apiValue,
            'trips': d.trips,
            'handlers': d.handlers,
            'scheduledAt': d.scheduledAt?.toUtc().toIso8601String(),
            'description': d.description,
            if (d.photoIds.isNotEmpty) 'photoIds': d.photoIds,
          },
          bearer: token,
        ),
      ),
    );
  }

  @override
  Future<List<QuoteRequest>> mine() async {
    final body = await session.authorized(
      (token) => api.get('/devis', bearer: token),
    );
    return [
      for (final q
          in (body['quoteRequests'] as List<dynamic>)
              .cast<Map<String, dynamic>>())
        QuoteRequest.fromJson(q),
    ];
  }

  @override
  Future<QuoteRequest> withdraw(String id) async => QuoteRequest.fromJson(
    await session.authorized(
      (token) => api.post(
        '/devis/${Uri.encodeComponent(id)}/annulation',
        body: const {},
        bearer: token,
      ),
    ),
  );
}

/// Démonstration et tests : demandes gardées en mémoire.
class FakeQuoteService implements QuoteService {
  FakeQuoteService({this.latency = Duration.zero, this.failWith});

  final Duration latency;

  /// Code d'erreur renvoyé à chaque envoi (tests).
  String? failWith;
  final List<QuoteRequest> _quotes = [];
  var _count = 0;

  /// Dernière demande reçue (tests).
  QuoteDraft? last;

  @override
  Future<QuoteRequest> request(QuoteDraft d) async {
    if (latency > Duration.zero) await Future<void>.delayed(latency);
    if (failWith != null) {
      throw ApiException(
        statusCode: 429,
        code: failWith!,
        message: 'Envoi refusé.',
      );
    }
    last = d;
    final q = QuoteRequest(
      id: 'devis-${++_count}',
      state: QuoteState.open,
      pickupLabel: d.pickupLabel,
      dropoffName: d.dropoff.name,
      dropoffArea: d.dropoff.area,
      goods: d.goods,
      vehicle: d.vehicle,
      trips: d.trips,
      handlers: d.handlers,
      scheduledAt: d.scheduledAt,
      description: d.description,
      photoIds: d.photoIds,
      createdAt: DateTime.now(),
    );
    _quotes.insert(0, q);
    return q;
  }

  @override
  Future<List<QuoteRequest>> mine() async {
    if (latency > Duration.zero) await Future<void>.delayed(latency);
    return List.of(_quotes);
  }

  @override
  Future<QuoteRequest> withdraw(String id) async {
    if (latency > Duration.zero) await Future<void>.delayed(latency);
    final i = _quotes.indexWhere((q) => q.id == id);
    if (i < 0) {
      throw const ApiException(
        statusCode: 404,
        code: 'DEVIS_INTROUVABLE',
        message: 'Introuvable.',
      );
    }
    if (_quotes[i].state != QuoteState.open) {
      throw const ApiException(
        statusCode: 409,
        code: 'DEVIS_CLOS',
        message: 'Déjà retirée.',
      );
    }
    return _quotes[i] = _quotes[i]._withState(QuoteState.cancelled);
  }
}
