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

abstract interface class QuoteService {
  VehicleTariff tariffFor(VehicleCategory category);

  int price(VehicleCategory category, double distanceKm, {int handlers = 0});
}

/// ATTENTION : grille d'exemple pour les maquettes (Zone 4 → Vridi, 14,2 km :
/// 38 500 FCFA en camion 3,5 t). Le vrai prix viendra du serveur, avec la
/// grille du client.
class FakeQuoteService implements QuoteService {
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

  @override
  VehicleTariff tariffFor(VehicleCategory category) => _tariffs[category]!;

  @override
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
