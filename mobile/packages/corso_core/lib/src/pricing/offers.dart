import '../api_client.dart';
import '../auth/session.dart';
import '../places/places.dart';
import '../vehicle_category.dart';

/// Ce que le client fait transporter (mêmes valeurs que le serveur).
enum GoodsType {
  furniture('FURNITURE', 'Meubles, déménagement', 'Meubles'),
  materials('MATERIALS', 'Matériaux de construction', 'Matériaux'),
  food('FOOD', 'Sacs, vivres', 'Vivres'),
  parcels('PARCELS', 'Cartons, colis', 'Cartons'),
  appliances('APPLIANCES', 'Électroménager', 'Électroménager'),
  other('OTHER', 'Autre', 'Autre marchandise');

  const GoodsType(this.apiValue, this.label, this.shortLabel);

  final String apiValue;
  final String label;

  /// Pour les résumés (« Meubles · 3,5 t »).
  final String shortLabel;
}

/// Offre d'un transporteur, calculée par le serveur avec SES tarifs.
class CarrierOffer {
  const CarrierOffer({
    required this.id,
    required this.name,
    required this.shortName,
    required this.rating,
    required this.trips,
    required this.vehicle,
    required this.pickupMinutes,
    required this.transport,
    required this.handling,
    required this.price,
    required this.waitingPer15Min,
  });

  factory CarrierOffer.fromJson(Map<String, dynamic> json) {
    final carrier = json['carrier'] as Map<String, dynamic>;
    return CarrierOffer(
      id: json['id'] as String,
      name: carrier['name'] as String,
      shortName: carrier['shortName'] as String,
      rating: (carrier['rating'] as num?)?.toDouble(),
      trips: carrier['trips'] as int,
      vehicle: VehicleCategory.fromApi(json['vehicle'] as String),
      pickupMinutes: json['pickupMinutes'] as int,
      transport: json['transport'] as int,
      handling: json['handling'] as int,
      price: json['price'] as int,
      waitingPer15Min: json['waitingPer15Min'] as int,
    );
  }

  final String id;
  final String name;

  /// Prénom ou nom court, pour les boutons (« Choisir Koffi »).
  final String shortName;

  /// Note sur 5 ; `null` : pas encore noté.
  final double? rating;
  final int trips;
  final VehicleCategory vehicle;

  /// Temps estimé pour arriver au chargement.
  final int pickupMinutes;

  /// Détail du prix, en FCFA : [price] = [transport] + [handling].
  final int transport;
  final int handling;
  final int price;
  final int waitingPer15Min;

  /// « 4,8 ».
  String? get ratingLabel => rating?.toStringAsFixed(1).replaceAll('.', ',');
}

/// Les offres d'une demande, valables 15 minutes.
class OfferList {
  const OfferList({
    required this.expiresAt,
    required this.distanceKm,
    required this.durationMin,
    required this.freeWaitingMinutes,
    required this.offers,
  });

  factory OfferList.fromJson(Map<String, dynamic> json) => OfferList(
    expiresAt: DateTime.parse(json['expiresAt'] as String),
    distanceKm: (json['distanceKm'] as num).toDouble(),
    durationMin: json['durationMin'] as int,
    freeWaitingMinutes: json['freeWaitingMinutes'] as int,
    offers: [
      for (final o
          in (json['offers'] as List<dynamic>).cast<Map<String, dynamic>>())
        CarrierOffer.fromJson(o),
    ],
  );

  final DateTime expiresAt;
  final double distanceKm;
  final int durationMin;
  final int freeWaitingMinutes;

  /// De la moins chère à la plus chère ; vide : personne de disponible.
  final List<CarrierOffer> offers;

  bool get isExpired => DateTime.now().isAfter(expiresAt);

  /// « 14,2 km ».
  String get kmLabel =>
      '${distanceKm.toStringAsFixed(1).replaceAll('.', ',')} km';
}

abstract interface class OfferService {
  /// Offres des transporteurs pour cette demande. [vehicle] : le plus petit
  /// véhicule qui convient. Lève [ApiException] (ex. `HORS_ZONE`, `RESEAU`).
  Future<OfferList> find({
    required LatLng from,
    required LatLng to,
    required GoodsType goods,
    required VehicleCategory vehicle,
    int handlers = 0,
    DateTime? scheduledAt,
  });
}

/// Offres du serveur CORSO (`POST /offres`).
class ApiOfferService implements OfferService {
  ApiOfferService({required this.api, required this.session});

  final CorsoApiClient api;
  final SessionManager session;

  @override
  Future<OfferList> find({
    required LatLng from,
    required LatLng to,
    required GoodsType goods,
    required VehicleCategory vehicle,
    int handlers = 0,
    DateTime? scheduledAt,
  }) async => OfferList.fromJson(
    await session.authorized(
      (token) => api.post(
        '/offres',
        body: {
          'from': from.toJson(),
          'to': to.toJson(),
          'goods': goods.apiValue,
          'vehicle': vehicle.apiValue,
          'handlers': handlers,
          'scheduledAt': scheduledAt?.toUtc().toIso8601String(),
        },
        bearer: token,
      ),
    ),
  );
}

/// Démonstration et tests : trois transporteurs inventés, qui ont toujours le
/// véhicule demandé.
class FakeOfferService implements OfferService {
  FakeOfferService({this.latency = Duration.zero});

  final Duration latency;
  var _count = 0;

  // (base, par km) d'exemple pour chaque véhicule.
  static const _grid = {
    VehicleCategory.tricycle: (3000, 450),
    VehicleCategory.pickup: (6000, 870),
    VehicleCategory.van: (8000, 1120),
    VehicleCategory.truck3_5t: (12000, 1860),
    VehicleCategory.truck5t: (16000, 2520),
    VehicleCategory.truck10t: (25000, 3790),
  };

  @override
  Future<OfferList> find({
    required LatLng from,
    required LatLng to,
    required GoodsType goods,
    required VehicleCategory vehicle,
    int handlers = 0,
    DateTime? scheduledAt,
  }) async {
    if (latency > Duration.zero) await Future<void>.delayed(latency);
    final km = (estimateRoadKm(from, to) * 10).round() / 10;
    final (base, perKm) = _grid[vehicle]!;
    final request = ++_count;
    CarrierOffer offer(
      String id,
      String name,
      String shortName, {
      required double? rating,
      required int trips,
      required int minutes,
      required double factor,
      required int perPerson,
    }) {
      final handling = handlers * perPerson;
      final raw = (base + km * perKm) * factor + handling;
      final price = (raw / 500).ceil() * 500;
      return CarrierOffer(
        id: 'offre-$request-$id',
        name: name,
        shortName: shortName,
        rating: rating,
        trips: trips,
        vehicle: vehicle,
        pickupMinutes: minutes,
        transport: price - handling,
        handling: handling,
        price: price,
        waitingPer15Min: 1000,
      );
    }

    return OfferList(
      expiresAt: DateTime.now().add(const Duration(minutes: 15)),
      distanceKm: km,
      durationMin: (km * 3.2).round(),
      freeWaitingMinutes: 30,
      offers: [
        offer(
          'koffi',
          'Koffi Yao',
          'Koffi',
          rating: 4.8,
          trips: 312,
          minutes: 25,
          factor: 1,
          perPerson: 3000,
        ),
        offer(
          'aminata',
          'Aminata Traoré',
          'Aminata',
          rating: null,
          trips: 0,
          minutes: 15,
          factor: 1.1,
          perPerson: 3500,
        ),
        offer(
          'lagune',
          'Trans Lagune',
          'Trans Lagune',
          rating: 4.9,
          trips: 845,
          minutes: 40,
          factor: 1.25,
          perPerson: 4000,
        ),
      ],
    );
  }
}
