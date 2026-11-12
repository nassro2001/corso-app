import 'package:corso_core/corso_core.dart';
import 'package:go_router/go_router.dart';

import 'auth/code_screen.dart';
import 'auth/login_screen.dart';
import 'auth/welcome_screen.dart';
import 'launch/launch_screen.dart';
import 'profile/profile_pending_screen.dart';

GoRouter buildRouter({required AuthService auth}) {
  return GoRouter(
    routes: [
      GoRoute(path: '/', builder: (context, state) => const LaunchScreen()),
      GoRoute(
        path: '/bienvenue',
        builder: (context, state) => const WelcomeScreen(),
      ),
      GoRoute(
        path: '/connexion',
        builder: (context, state) => LoginScreen(auth: auth),
      ),
      GoRoute(
        path: '/code',
        // Sans destination (lien direct, redémarrage), on revient à la connexion.
        redirect: (context, state) =>
            state.extra is CodeRequest ? null : '/connexion',
        builder: (context, state) =>
            CodeScreen(auth: auth, request: state.extra! as CodeRequest),
      ),
      GoRoute(
        path: '/profil',
        builder: (context, state) => const ProfilePendingScreen(),
      ),
    ],
  );
}
