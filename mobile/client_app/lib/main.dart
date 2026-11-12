import 'package:corso_core/corso_core.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'src/router.dart';

void main() {
  // Le module Identity du serveur n'existe pas encore : faux service,
  // code de test 123456.
  runApp(CorsoClientApp(auth: FakeAuthService()));
}

class CorsoClientApp extends StatefulWidget {
  const CorsoClientApp({super.key, required this.auth});

  final AuthService auth;

  @override
  State<CorsoClientApp> createState() => _CorsoClientAppState();
}

class _CorsoClientAppState extends State<CorsoClientApp> {
  late final GoRouter _router = buildRouter(auth: widget.auth);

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
