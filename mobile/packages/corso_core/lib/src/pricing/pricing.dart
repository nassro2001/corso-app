import '../api_client.dart';
import '../auth/session.dart';
import '../places/places.dart';
import '../vehicle_category.dart';

/// Paramètres de prix d'un véhicule (même modèle que le serveur,
/// backend/src/modules/pricing).
class VehicleTariff {
  const VehicleTariff({
    required this.baseFare,
    required this.perKm,
    required this.handlingPerPerson,
    required this.urgencySurcharge,
  });

  final int baseFare;
  final int perKm;
  final int handlingPerPerson;
  final int urgencySurcharge;
}

/// Prix = base + distance × tarif/km + manutention + urgence, arrondi au
/// palier supérieur. Même formule que `computeQuote` côté serveur.
int computePrice({
  required VehicleTariff tariff,
  required double distanceKm,
  int handlers = 0,
  bool urgent = false,
  int roundingStep = 500,
}) {
  final raw =
      tariff.baseFare +
      distanceKm * tariff.perKm +
      handlers * tariff.handlingPerPerson +
      (urgent ? tariff.urgencySurcharge : 0);
  return (raw / roundingStep).ceil() * roundingStep;
}

/// Devis à prix fixe, calculé par le serveur et valable 15 minutes.
class Quote {
  const Quote({
    required this.id,
    required this.expiresAt,
    required this.distanceKm,
    required this.durationMin,
    required this.handlers,
    required this.prices,
    this.handlingPerPerson = const {},
    this.estimated = false,
  });

  factory Quote.fromJson(Map<String, dynamic> json) => Quote(
    id: json['id'] as String,
    expiresAt: DateTime.parse(json['expiresAt'] as String),
    distanceKm: (json['distanceKm'] as num).toDouble(),
    durationMin: json['durationMin'] as int,
    handlers: json['handlers'] as int? ?? 0,
    estimated: json['routeSource'] != 'google',
    prices: {
      for (final o
          in (json['options'] as List<dynamic>).cast<Map<String, dynamic>>())
        VehicleCategory.fromApi(o['category'] as String): o['price'] as int,
    },
    handlingPerPerson: {
      for (final o
          in (json['options'] as List<dynamic>).cast<Map<String, dynamic>>())
        VehicleCategory.fromApi(o['category'] as String):
            o['handlingPerPerson'] as int? ?? 0,
    },
  );

  /// À joindre à la commande : le prix payé est celui du devis.
  final String id;
  final DateTime expiresAt;
  final double distanceKm;
  final int durationMin;
  final int handlers;

  /// Prix fixe de chaque véhicule, manutention comprise.
  final Map<VehicleCategory, int> prices;

  /// Prix d'un manutentionnaire, par véhicule (information).
  final Map<VehicleCategory, int> handlingPerPerson;

  /// Distance estimée (pas d'itinéraire Google).
  final bool estimated;

  int priceFor(VehicleCategory category) => prices[category]!;

  bool get isExpired => DateTime.now().isAfter(expiresAt);

  /// « 14,2 km ».
  String get kmLabel =>
      '${distanceKm.toStringAsFixed(1).replaceAll('.', ',')} km';

  /// « ~45 min ».
  String get minutesLabel => '~$durationMin min';
}

abstract interface class QuoteService {
  /// Prix fixe de chaque véhicule pour ce trajet.
  /// Lève [ApiException] (ex. `HORS_ZONE`, `RESEAU`).
  Future<Quote> quote({
    required LatLng from,
    required LatLng to,
    int handlers = 0,
  });
}

/// Devis du serveur CORSO (`POST /devis`).
class ApiQuoteService implements QuoteService {
  ApiQuoteService({required this.api, required this.session});

  final CorsoApiClient api;
  final SessionManager session;

  @override
  Future<Quote> quote({
    required LatLng from,
    required LatLng to,
    int handlers = 0,
  }) async => Quote.fromJson(
    await session.authorized(
      (token) => api.post(
        '/devis',
        body: {'from': from.toJson(), 'to': to.toJson(), 'handlers': handlers},
        bearer: token,
      ),
    ),
  );
}

/// Démonstration et tests : même grille d'exemple et même estimation de
/// distance que le serveur sans clé Google.
class FakeQuoteService implements QuoteService {
  FakeQuoteService({this.latency = Duration.zero});

  final Duration latency;
  var _count = 0;

  @override
  Future<Quote> quote({
    required LatLng from,
    required LatLng to,
    int handlers = 0,
  }) async {
    await Future<void>.delayed(latency);
    final km = (estimateRoadKm(from, to) * 10).round() / 10;
    return Quote(
      id: 'devis-${++_count}',
      expiresAt: DateTime.now().add(const Duration(minutes: 15)),
      distanceKm: km,
      durationMin: (km * 3.2).round(),
      handlers: handlers,
      estimated: true,
      prices: {
        for (final v in VehicleCategory.values)
          v: price(v, km, handlers: handlers),
      },
      handlingPerPerson: {
        for (final v in VehicleCategory.values)
          v: tariffFor(v).handlingPerPerson,
      },
    );
  }

  static const handlingPerPerson = 3000;

  static const _tariffs = {
    VehicleCategory.tricycle: VehicleTariff(
      baseFare: 3000,
      perKm: 450,
      handlingPerPerson: handlingPerPerson,
      urgencySurcharge: 1000,
    ),
    VehicleCategory.pickup: VehicleTariff(
      baseFare: 6000,
      perKm: 870,
      handlingPerPerson: handlingPerPerson,
      urgencySurcharge: 2000,
    ),
    VehicleCategory.van: VehicleTariff(
      baseFare: 8000,
      perKm: 1120,
      handlingPerPerson: handlingPerPerson,
      urgencySurcharge: 2500,
    ),
    VehicleCategory.truck3_5t: VehicleTariff(
      baseFare: 12000,
      perKm: 1860,
      handlingPerPerson: handlingPerPerson,
      urgencySurcharge: 4000,
    ),
    VehicleCategory.truck5t: VehicleTariff(
      baseFare: 16000,
      perKm: 2520,
      handlingPerPerson: handlingPerPerson,
      urgencySurcharge: 5000,
    ),
    VehicleCategory.truck10t: VehicleTariff(
      baseFare: 25000,
      perKm: 3790,
      handlingPerPerson: handlingPerPerson,
      urgencySurcharge: 8000,
    ),
  };

  VehicleTariff tariffFor(VehicleCategory category) => _tariffs[category]!;

  int price(VehicleCategory category, double distanceKm, {int handlers = 0}) =>
      computePrice(
        tariff: tariffFor(category),
        distanceKm: distanceKm,
        handlers: handlers,
      );
}

/// « 38 500 FCFA » (espaces insécables : le montant ne se coupe jamais).
String formatFcfa(int amount) {
  final digits = amount.abs().toString();
  final out = StringBuffer(amount < 0 ? '-' : '');
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) out.write(' ');
    out.write(digits[i]);
  }
  return '$out FCFA';
}
