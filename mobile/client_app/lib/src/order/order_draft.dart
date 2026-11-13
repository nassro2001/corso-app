import 'package:corso_core/corso_core.dart';
import 'package:flutter/foundation.dart';

/// Commande en cours de préparation, partagée entre l'Accueil (véhicule),
/// l'adresse (destination, repère) et le prix fixe (options).
class OrderDraft extends ChangeNotifier {
  VehicleCategory _vehicle = VehicleCategory.truck3_5t;
  LatLng _pickup = defaultPickup;
  bool _pickupFromGps = false;
  Place? _destination;
  String _landmark = '';
  int _handlers = 0;
  DateTime? _scheduledAt;

  static const maxHandlers = 4;

  VehicleCategory get vehicle => _vehicle;
  set vehicle(VehicleCategory value) => _set(() => _vehicle = value);

  /// Point de chargement : position GPS du client, sinon Zone 4, Marcory.
  LatLng get pickup => _pickup;
  bool get pickupFromGps => _pickupFromGps;

  /// Texte affiché pour le point de chargement.
  String get pickupLabel =>
      _pickupFromGps ? 'Ma position actuelle' : 'Zone 4, Marcory';

  void setPickupFromGps(LatLng position) => _set(() {
    _pickup = position;
    _pickupFromGps = true;
  });

  Place? get destination => _destination;
  String get landmark => _landmark;

  void setDestination(Place place, {String landmark = ''}) => _set(() {
    _destination = place;
    _landmark = landmark.trim();
  });

  int get handlers => _handlers;
  set handlers(int value) =>
      _set(() => _handlers = value.clamp(0, maxHandlers));

  /// `null` : maintenant.
  DateTime? get scheduledAt => _scheduledAt;
  set scheduledAt(DateTime? value) => _set(() => _scheduledAt = value);

  /// Devis du serveur retenu au moment de commander.
  String? quoteId;

  void _set(VoidCallback change) {
    change();
    notifyListeners();
  }
}
