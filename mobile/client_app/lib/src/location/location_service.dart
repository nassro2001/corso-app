import 'package:corso_core/corso_core.dart';
import 'package:geolocator/geolocator.dart';

/// Position du client, utilisée comme point de chargement.
abstract interface class LocationService {
  /// Position actuelle, ou `null` (GPS coupé, autorisation refusée, hors de
  /// Côte d'Ivoire, délai dépassé) : l'appli garde alors [defaultPickup].
  Future<LatLng?> current();
}

/// GPS du téléphone (geolocator). Demande l'autorisation au premier appel.
class DeviceLocationService implements LocationService {
  @override
  Future<LatLng?> current() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return null;
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return null;
      }
      final p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 10),
        ),
      );
      final here = LatLng(p.latitude, p.longitude);
      // CORSO ne livre qu'en Côte d'Ivoire (et l'émulateur se croit en
      // Californie) : ailleurs, on garde le point par défaut.
      return inIvoryCoast(here) ? here : null;
    } catch (_) {
      return null;
    }
  }
}

/// Tests et démonstration : pas de GPS.
class FakeLocationService implements LocationService {
  const FakeLocationService([this.position]);

  final LatLng? position;

  @override
  Future<LatLng?> current() async => position;
}

/// Même zone que le serveur (HORS_ZONE).
bool inIvoryCoast(LatLng p) =>
    p.lat >= 4.2 && p.lat <= 10.8 && p.lng >= -8.7 && p.lng <= -2.4;
