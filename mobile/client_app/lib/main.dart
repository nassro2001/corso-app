import 'package:corso_core/corso_core.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'src/router.dart';

/// `--dart-define=CORSO_DEMO=true` : appli de démonstration sans serveur
/// (faux services, code 123456).
const _demo = bool.fromEnvironment('CORSO_DEMO');

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final AuthService auth;
  final ProfileService profiles;
  final QuoteService quotes;
  if (_demo) {
    auth = FakeAuthService();
    profiles = FakeProfileService();
    quotes = FakeQuoteService(latency: const Duration(milliseconds: 400));
  } else {
    // Serveur réel : l'API CORSO (API_BASE_URL, par défaut l'ordinateur
    // vu depuis l'émulateur : http://10.0.2.2:3001/api).
    final api = CorsoApiClient();
    final session = SessionManager(api: api, store: SecureTokenStore());
    auth = ApiAuthService(api: api, session: session);
    profiles = ApiProfileService(api: api, session: session);
    quotes = ApiQuoteService(api: api, session: session);
  }
  runApp(CorsoClientApp(auth: auth, profiles: profiles, quotes: quotes));
}

class CorsoClientApp extends StatefulWidget {
  const CorsoClientApp({
    super.key,
    required this.auth,
    required this.profiles,
    this.quotes,
  });

  final AuthService auth;
  final ProfileService profiles;

  /// Par défaut : devis de démonstration (tests).
  final QuoteService? quotes;

  @override
  State<CorsoClientApp> createState() => _CorsoClientAppState();
}

class _CorsoClientAppState extends State<CorsoClientApp> {
  late final GoRouter _router = buildRouter(
    auth: widget.auth,
    profiles: widget.profiles,
    quotes: widget.quotes,
  );

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'CORSO',
      debugShowCheckedModeBanner: false,
      theme: corsoTheme(),
      routerConfig: _router,
    );
  }
}
