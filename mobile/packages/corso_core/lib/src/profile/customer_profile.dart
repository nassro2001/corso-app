import '../api_client.dart';
import '../auth/session.dart';

/// Pour qui le client commande : lui-même ou une entreprise.
enum CustomerType {
  individual('INDIVIDUAL'),
  business('BUSINESS');

  const CustomerType(this.apiValue);

  final String apiValue;

  static CustomerType fromApi(String? value) =>
      value == business.apiValue ? business : individual;
}

/// Ce que le client renseigne à sa première connexion : le minimum pour
/// commander. Le reste (adresses, photo, facturation) viendra des réglages.
class CustomerProfile {
  const CustomerProfile({
    required this.firstName,
    required this.lastName,
    required this.type,
    this.companyName,
  });

  factory CustomerProfile.fromJson(Map<String, dynamic> json) =>
      CustomerProfile(
        firstName: json['firstName'] as String? ?? '',
        lastName: json['lastName'] as String? ?? '',
        type: CustomerType.fromApi(json['type'] as String?),
        companyName: json['companyName'] as String?,
      );

  final String firstName;
  final String lastName;
  final CustomerType type;
  final String? companyName;

  /// « AK » pour Awa Koné.
  String get initials =>
      '${firstName.isEmpty ? "" : firstName[0]}${lastName.isEmpty ? "" : lastName[0]}'
          .toUpperCase();

  Map<String, Object?> toJson() => {
    'firstName': firstName,
    'lastName': lastName,
    'type': type.apiValue,
    if (type == CustomerType.business) 'companyName': companyName,
  };
}

abstract interface class ProfileService {
  /// Profil du client connecté, une fois chargé ou enregistré.
  CustomerProfile? get current;

  /// Recharge le profil ; `null` s'il n'est pas encore renseigné.
  /// Lève [ApiException] (ex. `RESEAU`).
  Future<CustomerProfile?> load();

  /// Enregistre le profil. Lève [ApiException] s'il est refusé.
  Future<void> save(CustomerProfile profile);

  /// À la déconnexion : oublie le profil gardé en mémoire.
  void clear();
}

/// Profil enregistré sur le serveur CORSO (`/moi/profil`).
class ApiProfileService implements ProfileService {
  ApiProfileService({required this.api, required this.session});

  final CorsoApiClient api;
  final SessionManager session;

  @override
  CustomerProfile? current;

  @override
  Future<CustomerProfile?> load() async {
    try {
      final body = await session.authorized(
        (token) => api.get('/moi/profil', bearer: token),
      );
      return current = CustomerProfile.fromJson(body);
    } on ApiException catch (e) {
      if (e.code == 'PROFIL_ABSENT') return current = null;
      rethrow;
    }
  }

  @override
  Future<void> save(CustomerProfile profile) async {
    final body = await session.authorized(
      (token) => api.put('/moi/profil', body: profile.toJson(), bearer: token),
    );
    current = CustomerProfile.fromJson(body);
  }

  @override
  void clear() => current = null;
}

/// Démonstration et tests : garde le profil en mémoire.
class FakeProfileService implements ProfileService {
  FakeProfileService({this.latency = const Duration(milliseconds: 500)});

  final Duration latency;
  CustomerProfile? saved;

  @override
  CustomerProfile? get current => saved;

  @override
  Future<CustomerProfile?> load() async => saved;

  @override
  Future<void> save(CustomerProfile profile) async {
    await Future<void>.delayed(latency);
    saved = profile;
  }

  @override
  void clear() {}
}
