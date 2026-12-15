import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../api_client.dart';

/// Où l'on garde le jeton de renouvellement entre deux lancements.
abstract interface class TokenStore {
  Future<String?> readRefreshToken();
  Future<void> writeRefreshToken(String? token);
}

/// Coffre-fort du téléphone : Keystore Android, Keychain iOS.
class SecureTokenStore implements TokenStore {
  SecureTokenStore([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();

  static const _key = 'corso.refreshToken';
  final FlutterSecureStorage _storage;

  @override
  Future<String?> readRefreshToken() async {
    try {
      return await _storage.read(key: _key);
    } catch (_) {
      // Coffre illisible (restauration de sauvegarde, clé changée) :
      // on repart d'une session vide plutôt que de planter.
      await writeRefreshToken(null);
      return null;
    }
  }

  @override
  Future<void> writeRefreshToken(String? token) async {
    if (token == null) {
      await _storage.delete(key: _key);
    } else {
      await _storage.write(key: _key, value: token);
    }
  }
}

/// Pour les tests.
class MemoryTokenStore implements TokenStore {
  MemoryTokenStore([this.token]);

  String? token;

  @override
  Future<String?> readRefreshToken() async => token;

  @override
  Future<void> writeRefreshToken(String? value) async => token = value;
}

/// Session de l'utilisateur : jeton d'accès en mémoire (15 min), jeton de
/// renouvellement dans le coffre-fort, renouvellement automatique.
class SessionManager extends ChangeNotifier {
  SessionManager({
    required this.api,
    required this.store,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final CorsoApiClient api;
  final TokenStore store;
  final DateTime Function() _now;

  String? _accessToken;
  DateTime? _accessExpiresAt;
  bool _hasSession = false;
  Future<void>? _refreshing;

  /// Une session existe (elle peut devoir être renouvelée).
  bool get isLoggedIn => _hasSession;

  /// Au lancement : reprend la session enregistrée si elle est encore valide.
  /// Hors connexion, on garde la session et on réessaiera plus tard.
  Future<bool> restore() async {
    if (await store.readRefreshToken() == null) return false;
    _hasSession = true;
    try {
      await _refresh();
    } on ApiException catch (e) {
      if (!e.isNetwork) return false; // session révoquée ou expirée
    }
    return _hasSession;
  }

  /// Après la vérification du code : enregistre les jetons reçus.
  Future<void> start(Map<String, dynamic> tokens) async {
    await _apply(tokens);
    _hasSession = true;
    notifyListeners();
  }

  /// Appelle l'API avec un jeton valide ; le renouvelle si besoin, une fois.
  Future<T> authorized<T>(Future<T> Function(String accessToken) call) async {
    if (!_hasSession) {
      throw const ApiException(
        statusCode: 401,
        code: 'NON_AUTHENTIFIE',
        message: 'Connexion requise.',
      );
    }
    final expiresSoon =
        _accessExpiresAt == null ||
        _now().isAfter(_accessExpiresAt!.subtract(const Duration(seconds: 30)));
    if (_accessToken == null || expiresSoon) await _refresh();
    try {
      return await call(_accessToken!);
    } on ApiException catch (e) {
      if (!e.isUnauthorized) rethrow;
      await _refresh();
      return call(_accessToken!);
    }
  }

  /// Déconnexion : révoque la session côté serveur, puis oublie tout.
  Future<void> logout() async {
    final token = _accessToken;
    if (token != null) {
      try {
        await api.post('/auth/deconnexion', bearer: token);
      } catch (_) {
        // Même hors connexion, l'appareil oublie la session.
      }
    }
    await _clear();
  }

  /// Supprime le compte sur le serveur (définitif), puis oublie la session.
  /// Lève [ApiException] (ex. `COURSE_EN_COURS`) : la session reste alors.
  Future<void> deleteAccount() async {
    await authorized((token) => api.delete('/moi', bearer: token));
    await _clear();
  }

  /// Un seul renouvellement à la fois, même si plusieurs appels l'attendent.
  Future<void> _refresh() =>
      _refreshing ??= _doRefresh().whenComplete(() => _refreshing = null);

  Future<void> _doRefresh() async {
    final refreshToken = await store.readRefreshToken();
    if (refreshToken == null) {
      await _clear();
      throw const ApiException(
        statusCode: 401,
        code: 'SESSION_INVALIDE',
        message: 'Session expirée. Reconnectez-vous.',
      );
    }
    try {
      final tokens = await api.post(
        '/auth/renouveler',
        body: {'refreshToken': refreshToken},
      );
      await _apply(tokens);
    } on ApiException catch (e) {
      if (!e.isNetwork) await _clear();
      rethrow;
    }
  }

  Future<void> _apply(Map<String, dynamic> tokens) async {
    _accessToken = tokens['accessToken'] as String;
    _accessExpiresAt = _now().add(
      Duration(seconds: tokens['accessTokenExpiresIn'] as int? ?? 900),
    );
    // Le jeton de renouvellement change à chaque fois (rotation).
    await store.writeRefreshToken(tokens['refreshToken'] as String);
  }

  Future<void> _clear() async {
    final wasLoggedIn = _hasSession;
    _accessToken = null;
    _accessExpiresAt = null;
    _hasSession = false;
    await store.writeRefreshToken(null);
    if (wasLoggedIn) notifyListeners();
  }
}
