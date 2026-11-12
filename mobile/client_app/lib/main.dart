import 'package:corso_core/corso_core.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'src/router.dart';

void main() {
  // Les modules Identity et Profil du serveur n'existent pas encore :
  // faux services (code de test 123456).
  runApp(
    CorsoClientApp(auth: FakeAuthService(), profiles: FakeProfileService()),
  );
}

class CorsoClientApp extends StatefulWidget {
  const CorsoClientApp({super.key, required this.auth, required this.profiles});

  final AuthService auth;
  final ProfileService profiles;

  @override
  State<CorsoClientApp> createState() => _CorsoClientAppState();
}

class _CorsoClientAppState extends State<CorsoClientApp> {
  late final GoRouter _router = buildRouter(
    auth: widget.auth,
    profiles: widget.profiles,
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
