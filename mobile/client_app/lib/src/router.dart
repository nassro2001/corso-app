import 'package:corso_core/corso_core.dart';
import 'package:go_router/go_router.dart';

import 'auth/code_screen.dart';
import 'auth/login_screen.dart';
import 'auth/welcome_screen.dart';
import 'launch/launch_screen.dart';
import 'home/home_shell.dart';
import 'order/destination_screen.dart';
import 'profile/profile_setup_screen.dart';

GoRouter buildRouter({
  required AuthService auth,
  required ProfileService profiles,
  PlaceSearch? places,
  String initialLocation = '/',
}) {
  final placeSearch = places ?? FakePlaceSearch();
  return GoRouter(
    initialLocation: initialLocation,
    routes: [
      GoRoute(path: '/', builder: (context, state) => const LaunchScreen()),
      GoRoute(
        path: '/bienvenue',
        builder: (context, state) => const WelcomeScreen(),
      ),
      GoRoute(
        path: '/connexion',
        builder: (context, state) => LoginScreen(
          auth: auth,
          returning: state.uri.queryParameters['compte'] == 'existant',
        ),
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
        builder: (context, state) => ProfileSetupScreen(profiles: profiles),
      ),
      GoRoute(
        path: '/accueil',
        builder: (context, state) => HomeShell(profiles: profiles),
      ),
      GoRoute(
        path: '/adresse',
        // `extra` : identifiant d'une adresse déjà choisie (raccourci).
        builder: (context, state) => DestinationScreen(
          places: placeSearch,
          initialPlaceId: state.extra is String ? state.extra! as String : null,
        ),
      ),
    ],
  );
}
