import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

/// Erreur renvoyée par l'API (ou réseau indisponible).
///
/// [code] est le code stable du serveur (`CODE_INVALIDE`, `TROP_DE_DEMANDES`,
/// `SESSION_INVALIDE`…) ou `RESEAU` quand le serveur est injoignable.
class ApiException implements Exception {
  const ApiException({
    required this.statusCode,
    required this.code,
    required this.message,
    this.attemptsLeft,
    this.retryAfter,
  });

  const ApiException.network()
    : statusCode = 0,
      code = 'RESEAU',
      message =
          'Pas de connexion au serveur. Vérifiez votre connexion internet '
          'et réessayez.',
      attemptsLeft = null,
      retryAfter = null;

  final int statusCode;
  final String code;
  final String message;
  final int? attemptsLeft;

  /// Secondes à attendre (erreur 429).
  final int? retryAfter;

  bool get isNetwork => code == 'RESEAU';
  bool get isUnauthorized => statusCode == 401;

  @override
  String toString() => 'ApiException($statusCode $code)';
}

/// Client HTTP de l'API CORSO. L'URL du serveur est passée au lancement :
/// flutter run --dart-define=API_BASE_URL=https://api.corso.ci/api
///
/// En version de production, seule une adresse HTTPS est acceptée.
class CorsoApiClient {
  CorsoApiClient({String? baseUrl, http.Client? httpClient})
    : baseUrl =
          baseUrl ??
          const String.fromEnvironment(
            'API_BASE_URL',
            defaultValue: 'http://10.0.2.2:3001/api',
          ),
      _http = httpClient ?? http.Client() {
    if (kReleaseMode && !this.baseUrl.startsWith('https://')) {
      throw StateError('L\'API doit être en HTTPS en production.');
    }
  }

  final String baseUrl;
  final http.Client _http;

  static const _timeout = Duration(seconds: 15);

  /// Vérifie que le serveur et sa base de données répondent.
  Future<bool> isHealthy() async {
    try {
      final body = await get('/health');
      return body['status'] == 'ok' && body['database'] == 'up';
    } catch (_) {
      return false;
    }
  }

  Future<Map<String, dynamic>> get(String path, {String? bearer}) =>
      _send('GET', path, bearer: bearer);

  Future<Map<String, dynamic>> post(
    String path, {
    Map<String, Object?>? body,
    String? bearer,
  }) => _send('POST', path, body: body, bearer: bearer);

  Future<Map<String, dynamic>> put(
    String path, {
    Map<String, Object?>? body,
    String? bearer,
  }) => _send('PUT', path, body: body, bearer: bearer);

  Future<Map<String, dynamic>> patch(
    String path, {
    Map<String, Object?>? body,
    String? bearer,
  }) => _send('PATCH', path, body: body, bearer: bearer);

  Future<Map<String, dynamic>> delete(String path, {String? bearer}) =>
      _send('DELETE', path, bearer: bearer);

  /// Envoie un fichier brut (photo) ; la réponse est du JSON.
  Future<Map<String, dynamic>> postBytes(
    String path, {
    required List<int> bytes,
    required String contentType,
    String? bearer,
  }) async {
    final response = await _raw(
      'POST',
      path,
      bytes: bytes,
      contentType: contentType,
      bearer: bearer,
    );
    return _decode(response.body) ?? const {};
  }

  /// Télécharge un fichier brut (photo).
  Future<Uint8List> getBytes(String path, {String? bearer}) async =>
      (await _raw('GET', path, bearer: bearer, accept: 'image/*')).bodyBytes;

  Future<Map<String, dynamic>> _send(
    String method,
    String path, {
    Map<String, Object?>? body,
    String? bearer,
  }) async {
    final response = await _raw(
      method,
      path,
      bytes: body == null ? null : utf8.encode(jsonEncode(body)),
      contentType: body == null ? null : 'application/json',
      bearer: bearer,
    );
    return response.body.isEmpty
        ? const {}
        : (_decode(response.body) ?? const {});
  }

  /// Appel HTTP ; lève [ApiException] sur erreur réseau ou code d'erreur.
  Future<http.Response> _raw(
    String method,
    String path, {
    List<int>? bytes,
    String? contentType,
    String? bearer,
    String accept = 'application/json',
  }) async {
    final request = http.Request(method, Uri.parse('$baseUrl$path'))
      ..headers['Accept'] = accept;
    if (bearer != null) request.headers['Authorization'] = 'Bearer $bearer';
    if (bytes != null) {
      request.headers['Content-Type'] = contentType!;
      request.bodyBytes = bytes;
    }

    final http.Response response;
    try {
      response = await http.Response.fromStream(
        await _http.send(request).timeout(_timeout),
      );
    } on SocketException {
      throw const ApiException.network();
    } on TimeoutException {
      throw const ApiException.network();
    } on http.ClientException {
      throw const ApiException.network();
    } on HandshakeException {
      // Certificat refusé (épinglage) : on ne parle pas à ce serveur.
      throw const ApiException.network();
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return response;
    }
    final error = _decode(response.body) ?? const {};
    throw ApiException(
      statusCode: response.statusCode,
      code: error['error'] as String? ?? 'ERREUR_${response.statusCode}',
      message:
          error['message'] as String? ??
          'Une erreur est survenue. Réessayez dans un instant.',
      attemptsLeft: error['attemptsLeft'] as int?,
      retryAfter:
          error['retryAfter'] as int? ??
          int.tryParse(response.headers['retry-after'] ?? ''),
    );
  }

  static Map<String, dynamic>? _decode(String body) {
    try {
      final value = jsonDecode(body);
      return value is Map<String, dynamic> ? value : null;
    } on FormatException {
      return null;
    }
  }
}

/// Client HTTP qui ne fait confiance QU'AU certificat donné (épinglage) :
/// même un faux certificat installé sur le téléphone est refusé.
/// À utiliser en production avec le certificat (PEM) du serveur CORSO.
http.Client pinnedHttpClient(List<int> pinnedCertificatePem) {
  final context = SecurityContext(withTrustedRoots: false)
    ..setTrustedCertificatesBytes(pinnedCertificatePem);
  return IOClient(HttpClient(context: context));
}
