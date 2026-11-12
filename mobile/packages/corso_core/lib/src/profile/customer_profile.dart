/// Pour qui le client commande : lui-même ou une entreprise.
enum CustomerType {
  individual('INDIVIDUAL'),
  business('BUSINESS');

  const CustomerType(this.apiValue);

  final String apiValue;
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
    if (companyName != null) 'companyName': companyName,
  };
}

abstract interface class ProfileService {
  /// Profil du client connecté, s'il en a créé un.
  CustomerProfile? get current;

  Future<void> save(CustomerProfile profile);
}

/// En attendant l'API : garde le profil en mémoire.
class FakeProfileService implements ProfileService {
  FakeProfileService({this.latency = const Duration(milliseconds: 500)});

  final Duration latency;
  CustomerProfile? saved;

  @override
  CustomerProfile? get current => saved;

  @override
  Future<void> save(CustomerProfile profile) async {
    await Future<void>.delayed(latency);
    saved = profile;
  }
}
