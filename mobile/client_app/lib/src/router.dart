import 'package:corso_core/corso_core.dart';
import 'package:go_router/go_router.dart';

import 'auth/code_screen.dart';
import 'auth/login_screen.dart';
import 'auth/welcome_back_screen.dart';
import 'auth/welcome_screen.dart';
import 'launch/launch_screen.dart';
import 'location/full_map_screen.dart';
import 'location/location_service.dart';
import 'home/home_shell.dart';
import 'order/destination_screen.dart';
import 'order/order_draft.dart';
import 'order/quote_screen.dart';
import 'order/rating_screen.dart';
import 'order/search_screen.dart';
import 'order/tracking_screen.dart';
import 'order/trip.dart';
import 'profile/profile_setup_screen.dart';

GoRouter buildRouter({
  required AuthService auth,
  required ProfileService profiles,
  PlaceSearch? places,
  QuoteService? quotes,
  CourseService? courses,
  OrderDraft? draft,
  TripController? trip,
  LocationService location = const FakeLocationService(),
  bool googleMaps = false,
  String initialLocation = '/',
}) {
  final placeSearch = places ?? FakePlaceSearch();
  final quoteService = quotes ?? FakeQuoteService();
  final courseService = courses ?? FakeCourseService();
  final order = draft ?? OrderDraft();
  final course = trip ?? TripController();
  return GoRouter(
    initialLocation: initialLocation,
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => LaunchScreen(auth: auth),
      ),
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
        path: '/bon-retour',
        builder: (context, state) => WelcomeBackScreen(profiles: profiles),
      ),
      GoRoute(
        path: '/profil',
        builder: (context, state) => ProfileSetupScreen(profiles: profiles),
      ),
      GoRoute(
        path: '/accueil',
        builder: (context, state) => HomeShell(
          profiles: profiles,
          draft: order,
          auth: auth,
          location: location,
          googleMaps: googleMaps,
          courses: courseService,
        ),
      ),
      GoRoute(
        path: '/carte',
        builder: (context, state) => FullMapScreen(
          draft: order,
          location: location,
          googleMaps: googleMaps,
        ),
      ),
      GoRoute(
        path: '/adresse',
        // `extra` : identifiant d'une adresse déjà choisie (raccourci).
        builder: (context, state) => DestinationScreen(
          places: placeSearch,
          draft: order,
          initialPlaceId: state.extra is String ? state.extra! as String : null,
        ),
      ),
      GoRoute(
        path: '/devis',
        // Sans adresse choisie (redémarrage), on revient à la saisie.
        redirect: (context, state) =>
            order.destination == null ? '/adresse' : null,
        builder: (context, state) => QuoteScreen(
          draft: order,
          quotes: quoteService,
          auth: auth,
          trip: course,
          courses: courseService,
        ),
      ),
      GoRoute(
        path: '/recherche',
        redirect: (context, state) =>
            order.destination == null ? '/adresse' : null,
        builder: (context, state) =>
            SearchScreen(trip: course, courses: courseService),
      ),
      GoRoute(
        path: '/suivi',
        // Pas de course en cours (redémarrage) : retour à l'accueil.
        redirect: (context, state) =>
            course.carrier == null ? '/accueil' : null,
        builder: (context, state) => TrackingScreen(trip: course),
      ),
      GoRoute(
        path: '/notation',
        // On ne note qu'une course livrée.
        redirect: (context, state) =>
            course.phase == TripPhase.delivered ? null : '/accueil',
        builder: (context, state) => RatingScreen(trip: course),
      ),
    ],
  );
}
