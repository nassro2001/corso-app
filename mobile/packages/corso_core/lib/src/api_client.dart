import 'dart:convert';

import 'package:http/http.dart' as http;

/// Client HTTP de l'API CORSO. L'URL du serveur est passée au lancement :
/// flutter run --dart-define=API_BASE_URL=https://api.exemple.ci/api
class CorsoApiClient {
  CorsoApiClient({String? baseUrl, http.Client? httpClient})
    : baseUrl =
          baseUrl ??
          const String.fromEnvironment(
            'API_BASE_URL',
            defaultValue: 'http://10.0.2.2:3001/api',
          ),
      _http = httpClient ?? http.Client();

  final String baseUrl;
  final http.Client _http;

  /// Vérifie que le serveur et sa base de données répondent.
  Future<bool> isHealthy() async {
    try {
      final response = await _http
          .get(Uri.parse('$baseUrl/health'))
          .timeout(const Duration(seconds: 5));
      if (response.statusCode != 200) return false;
      final body = jsonDecode(response.body) as Map<String, dynamic>;
      return body['status'] == 'ok' && body['database'] == 'up';
    } catch (_) {
      return false;
    }
  }
}
