import '../api_client.dart';
import 'session.dart';

/// Canal par lequel l'utilisateur reçoit son code de connexion.
enum LoginChannel { sms, email }

/// Résultat d'une connexion réussie.
class LoginResult {
  const LoginResult({required this.isNewUser, bool? profileComplete})
    : profileComplete = profileComplete ?? !isNewUser;

  /// Le compte vient d'être créé.
  final bool isNewUser;

  /// Le profil est renseigné : direction l'Accueil ; sinon, l'écran Profil
  /// (même pour un ancien compte qui l'avait laissé de côté).
  final bool profileComplete;
}

/// Code refusé : faux, expiré ou trop d'essais.
class InvalidCodeException implements Exception {
  const InvalidCodeException({required this.attemptsLeft});

  /// 0 : il faut demander un nouveau code.
  final int attemptsLeft;
}

/// Connexion sans mot de passe : un code à 6 chiffres par SMS ou e-mail.
abstract interface class AuthService {
  /// Une session est ouverte sur cet appareil.
  bool get isLoggedIn;

  /// Numéro (10 chiffres) ou e-mail vérifié lors de la connexion.
  String? get verifiedContact;

  /// Au lancement : reprend la session enregistrée. `true` si connecté.
  Future<bool> restoreSession();

  /// Envoie un code à [destination] (numéro à 10 chiffres ou e-mail).
  /// Lève [ApiException] (ex. `TROP_DE_DEMANDES`, `RESEAU`).
  Future<void> requestCode({
    required LoginChannel channel,
    required String destination,
  });

  /// Vérifie le code et ouvre la session.
  /// Lève [InvalidCodeException] si le code est refusé, [ApiException] sinon.
  Future<LoginResult> verifyCode({
    required LoginChannel channel,
    required String destination,
    required String code,
  });

  Future<void> logout();

  /// Supprime le compte (définitif) et ferme la session.
  /// Lève [ApiException], par exemple `COURSE_EN_COURS`.
  Future<void> deleteAccount();
}

/// Connexion réelle, sur l'API CORSO.
class ApiAuthService implements AuthService {
  ApiAuthService({required this.api, required this.session});

  final CorsoApiClient api;
  final SessionManager session;
  String? _verifiedContact;

  @override
  bool get isLoggedIn => session.isLoggedIn;

  @override
  String? get verifiedContact => _verifiedContact;

  @override
  Future<bool> restoreSession() async {
    if (!await session.restore()) return false;
    // Le numéro n'est pas gardé sur l'appareil : on le redemande au serveur.
    try {
      final user = await session.authorized(
        (token) => api.get('/moi', bearer: token),
      );
      _verifiedContact = _contactOf(user, fallback: null);
    } on ApiException {
      // Hors connexion : le compte s'affichera sans numéro.
    }
    return session.isLoggedIn;
  }

  @override
  Future<void> requestCode({
    required LoginChannel channel,
    required String destination,
  }) => api.post(
    '/auth/otp/demande',
    body: {'channel': channel.name, 'destination': destination},
  );

  @override
  Future<LoginResult> verifyCode({
    required LoginChannel channel,
    required String destination,
    required String code,
  }) async {
    final Map<String, dynamic> body;
    try {
      body = await api.post(
        '/auth/otp/verification',
        body: {
          'channel': channel.name,
          'destination': destination,
          'code': code,
        },
      );
    } on ApiException catch (e) {
      if (e.code == 'CODE_INVALIDE') {
        throw InvalidCodeException(attemptsLeft: e.attemptsLeft ?? 0);
      }
      rethrow;
    }
    await session.start(body);
    final user = body['user'] as Map<String, dynamic>?;
    _verifiedContact = _contactOf(user, fallback: destination);
    return LoginResult(
      isNewUser: body['isNewUser'] as bool? ?? false,
      profileComplete: user?['profileComplete'] as bool?,
    );
  }

  @override
  Future<void> logout() async {
    _verifiedContact = null;
    await session.logout();
  }

  @override
  Future<void> deleteAccount() async {
    await session.deleteAccount();
    _verifiedContact = null;
  }

  /// Numéro sans l'indicatif +225, sinon l'e-mail du compte.
  static String? _contactOf(Map<String, dynamic>? user, {String? fallback}) {
    final phone = user?['phone'] as String?;
    if (phone != null && phone.startsWith('+225')) return phone.substring(4);
    return phone ?? user?['email'] as String? ?? fallback;
  }
}

/// Faux service (tests, démonstration sans serveur) : le bon code est
/// [validCode] ; un contact déjà vu n'est plus un nouveau compte.
class FakeAuthService implements AuthService {
  FakeAuthService({
    this.validCode = '123456',
    this.latency = const Duration(milliseconds: 400),
    this.loggedIn = false,
  });

  final String validCode;
  final Duration latency;
  bool loggedIn;
  final Set<String> _known = {};
  int _attempts = 0;

  @override
  String? verifiedContact;

  @override
  bool get isLoggedIn => loggedIn;

  @override
  Future<bool> restoreSession() async => loggedIn;

  @override
  Future<void> requestCode({
    required LoginChannel channel,
    required String destination,
  }) async {
    _attempts = 0;
    await Future<void>.delayed(latency);
  }

  @override
  Future<LoginResult> verifyCode({
    required LoginChannel channel,
    required String destination,
    required String code,
  }) async {
    await Future<void>.delayed(latency);
    if (code != validCode) {
      _attempts++;
      throw InvalidCodeException(attemptsLeft: (5 - _attempts).clamp(0, 5));
    }
    verifiedContact = destination;
    loggedIn = true;
    return LoginResult(isNewUser: _known.add(destination));
  }

  @override
  Future<void> logout() async {
    loggedIn = false;
    verifiedContact = null;
  }

  @override
  Future<void> deleteAccount() async {
    await Future<void>.delayed(latency);
    if (verifiedContact != null) _known.remove(verifiedContact);
    await logout();
  }
}
