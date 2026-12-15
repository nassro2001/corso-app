import 'dart:convert';

import 'package:corso_core/corso_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// Faux serveur CORSO : rotation des jetons comme le vrai.
class FakeServer {
  int refreshCount = 0;
  int meCalls = 0;
  bool loggedOut = false;

  /// Une course est en cours : la suppression du compte est refusée.
  bool busy = false;
  String currentAccess = 'access-0';
  String currentRefresh = 'refresh-0-xxxxxxxxxxxxxxxxxxxx';
  String? lastAuthHeader;
  bool offline = false;
  final requests = <String>[];

  http.Response _json(int status, Object body) => http.Response(
    jsonEncode(body),
    status,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );

  Map<String, Object> _tokens() => {
    'accessToken': currentAccess,
    'accessTokenExpiresIn': 900,
    'refreshToken': currentRefresh,
    'tokenType': 'Bearer',
  };

  late final client = MockClient((request) async {
    if (offline) throw http.ClientException('hors ligne');
    final path = request.url.path.replaceFirst('/api', '');
    requests.add(path);
    final body = request.body.isEmpty
        ? const {}
        : jsonDecode(request.body) as Map<String, dynamic>;
    switch (path) {
      case '/auth/otp/demande':
        if (body['destination'] == '0708000000') {
          return http.Response(
            jsonEncode({
              'statusCode': 429,
              'error': 'TROP_DE_DEMANDES',
              'message': 'Trop de demandes. Réessayez dans 30 s.',
            }),
            429,
            headers: {'retry-after': '30'},
          );
        }
        return _json(202, {'expiresIn': 600, 'resendIn': 30});
      case '/auth/otp/verification':
        if (body['code'] != '123456') {
          return _json(400, {
            'statusCode': 400,
            'error': 'CODE_INVALIDE',
            'message': 'Code incorrect ou expiré.',
            'attemptsLeft': 4,
          });
        }
        return _json(200, {
          ..._tokens(),
          'isNewUser': true,
          'user': {'id': 'u1', 'phone': '+2250708123456', 'role': 'client'},
        });
      case '/auth/renouveler':
        if (body['refreshToken'] != currentRefresh || loggedOut) {
          return _json(401, {
            'statusCode': 401,
            'error': 'SESSION_INVALIDE',
            'message': 'Session expirée. Reconnectez-vous.',
          });
        }
        refreshCount++;
        currentAccess = 'access-$refreshCount';
        currentRefresh = 'refresh-$refreshCount-xxxxxxxxxxxxxxxxxxxx';
        return _json(200, _tokens());
      case '/moi':
        meCalls++;
        lastAuthHeader = request.headers['Authorization'];
        if (lastAuthHeader != 'Bearer $currentAccess' || loggedOut) {
          return _json(401, {
            'statusCode': 401,
            'error': 'NON_AUTHENTIFIE',
            'message': 'Connexion requise.',
          });
        }
        if (request.method == 'DELETE') {
          if (busy) {
            return _json(409, {
              'statusCode': 409,
              'error': 'COURSE_EN_COURS',
              'message': 'Une course est en cours.',
            });
          }
          loggedOut = true;
          return http.Response('', 204);
        }
        return _json(200, {'id': 'u1', 'phone': '+2250708123456'});
      case '/auth/deconnexion':
        loggedOut = true;
        return http.Response('', 204);
    }
    return _json(404, {'error': 'INTROUVABLE'});
  });
}

void main() {
  late FakeServer server;
  late MemoryTokenStore store;
  late SessionManager session;
  late ApiAuthService auth;
  late DateTime now;

  setUp(() {
    server = FakeServer();
    store = MemoryTokenStore();
    now = DateTime(2026, 11, 13, 9);
    final api = CorsoApiClient(
      baseUrl: 'http://api.test/api',
      httpClient: server.client,
    );
    session = SessionManager(api: api, store: store, now: () => now);
    auth = ApiAuthService(api: api, session: session);
  });

  Future<Map<String, dynamic>> me() =>
      session.authorized((t) => session.api.get('/moi', bearer: t));

  test('login stores the refresh token in the vault', () async {
    await auth.requestCode(
      channel: LoginChannel.sms,
      destination: '0708123456',
    );
    final result = await auth.verifyCode(
      channel: LoginChannel.sms,
      destination: '0708123456',
      code: '123456',
    );
    expect(result.isNewUser, isTrue);
    expect(auth.isLoggedIn, isTrue);
    expect(auth.verifiedContact, '0708123456');
    expect(store.token, server.currentRefresh);
    expect((await me())['id'], 'u1');
    expect(server.lastAuthHeader, 'Bearer access-0');
  });

  test('wrong code gives the attempts left', () async {
    await expectLater(
      auth.verifyCode(
        channel: LoginChannel.sms,
        destination: '0708123456',
        code: '000000',
      ),
      throwsA(
        isA<InvalidCodeException>().having((e) => e.attemptsLeft, 'left', 4),
      ),
    );
    expect(auth.isLoggedIn, isFalse);
  });

  test('429 carries retryAfter', () async {
    await expectLater(
      auth.requestCode(channel: LoginChannel.sms, destination: '0708000000'),
      throwsA(
        isA<ApiException>()
            .having((e) => e.code, 'code', 'TROP_DE_DEMANDES')
            .having((e) => e.retryAfter, 'retryAfter', 30),
      ),
    );
  });

  test('restore reconnects with the stored refresh token', () async {
    store.token = server.currentRefresh;
    expect(await auth.restoreSession(), isTrue);
    expect(server.refreshCount, 1);
    expect(store.token, server.currentRefresh, reason: 'rotation');
    expect((await me())['id'], 'u1');
  });

  test('restore fails cleanly when the session was revoked', () async {
    store.token = 'jeton-revoque-xxxxxxxxxxxxxxxx';
    expect(await auth.restoreSession(), isFalse);
    expect(store.token, isNull);
    expect(auth.isLoggedIn, isFalse);
  });

  test('restore keeps the session when offline', () async {
    store.token = server.currentRefresh;
    server.offline = true;
    expect(await auth.restoreSession(), isTrue);
    expect(store.token, isNotNull);
  });

  test('access token is refreshed automatically when it expires', () async {
    await auth.verifyCode(
      channel: LoginChannel.sms,
      destination: '0708123456',
      code: '123456',
    );
    now = now.add(const Duration(minutes: 16));
    expect((await me())['id'], 'u1');
    expect(server.refreshCount, 1);
    expect(server.lastAuthHeader, 'Bearer access-1');
  });

  test('a 401 triggers one refresh and a retry', () async {
    await auth.verifyCode(
      channel: LoginChannel.sms,
      destination: '0708123456',
      code: '123456',
    );
    server.currentAccess = 'access-change-par-le-serveur';
    // Le serveur a invalidé le jeton : 401, renouvellement, nouvel essai.
    expect((await me())['id'], 'u1');
    expect(server.refreshCount, 1);
  });

  test('concurrent calls share a single refresh', () async {
    store.token = server.currentRefresh;
    session = SessionManager(api: session.api, store: store, now: () => now);
    await session.restore();
    now = now.add(const Duration(minutes: 16));
    await Future.wait([me(), me(), me()]);
    expect(server.refreshCount, 2, reason: '1 au restore + 1 partagé');
  });

  test('logout revokes the session on the server and forgets it', () async {
    await auth.verifyCode(
      channel: LoginChannel.sms,
      destination: '0708123456',
      code: '123456',
    );
    await auth.logout();
    expect(server.loggedOut, isTrue);
    expect(store.token, isNull);
    expect(auth.isLoggedIn, isFalse);
    await expectLater(me(), throwsA(isA<ApiException>()));
  });

  test('network errors become ApiException.network', () async {
    server.offline = true;
    await expectLater(
      auth.requestCode(channel: LoginChannel.sms, destination: '0708123456'),
      throwsA(isA<ApiException>().having((e) => e.isNetwork, 'network', true)),
    );
  });

  test('restore brings the phone number back from the server', () async {
    store.token = server.currentRefresh;
    expect(await auth.restoreSession(), isTrue);
    expect(auth.verifiedContact, '0708123456');
  });

  test('deleting the account forgets the session', () async {
    await auth.verifyCode(
      channel: LoginChannel.sms,
      destination: '0708123456',
      code: '123456',
    );
    await auth.deleteAccount();
    expect(auth.isLoggedIn, isFalse);
    expect(auth.verifiedContact, isNull);
    expect(store.token, isNull);
  });

  test('a refused deletion keeps the session', () async {
    await auth.verifyCode(
      channel: LoginChannel.sms,
      destination: '0708123456',
      code: '123456',
    );
    server.busy = true;
    await expectLater(
      auth.deleteAccount(),
      throwsA(
        isA<ApiException>().having((e) => e.code, 'code', 'COURSE_EN_COURS'),
      ),
    );
    expect(auth.isLoggedIn, isTrue);
  });
}
