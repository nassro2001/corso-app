/// Canal par lequel l'utilisateur reçoit son code de connexion.
enum LoginChannel { sms, email }

/// Connexion sans mot de passe : un code à 6 chiffres par SMS ou e-mail.
///
/// Le module Identity du serveur n'existe pas encore : les écrans utilisent
/// [FakeAuthService] en attendant, et passeront à l'API sans changer.
abstract interface class AuthService {
  /// Numéro (10 chiffres) ou e-mail vérifié lors de la dernière connexion.
  String? get verifiedContact;

  /// Envoie un code à [destination] (numéro à 10 chiffres ou e-mail).
  Future<void> requestCode({
    required LoginChannel channel,
    required String destination,
  });

  /// Vérifie le code. Renvoie `false` si le code est faux ou expiré.
  Future<bool> verifyCode({
    required LoginChannel channel,
    required String destination,
    required String code,
  });
}

/// Faux service pour développer les écrans : le bon code est [validCode].
class FakeAuthService implements AuthService {
  FakeAuthService({
    this.validCode = '123456',
    this.latency = const Duration(milliseconds: 400),
  });

  final String validCode;
  final Duration latency;

  @override
  String? verifiedContact;

  @override
  Future<void> requestCode({
    required LoginChannel channel,
    required String destination,
  }) => Future<void>.delayed(latency);

  @override
  Future<bool> verifyCode({
    required LoginChannel channel,
    required String destination,
    required String code,
  }) async {
    await Future<void>.delayed(latency);
    final ok = code == validCode;
    if (ok) verifiedContact = destination;
    return ok;
  }
}
