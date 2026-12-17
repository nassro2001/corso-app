import 'package:corso_core/corso_core.dart';
import 'package:go_router/go_router.dart';

import 'auth/code_screen.dart';
import 'auth/login_screen.dart';
import 'auth/welcome_back_screen.dart';
import 'auth/welcome_screen.dart';
import 'launch/launch_screen.dart';
import 'location/full_map_screen.dart';
import 'location/location_service.dart';
import 'location/map_pick_screen.dart';
import 'home/home_shell.dart';
import 'order/destination_screen.dart';
import 'order/goods_screen.dart';
import 'order/offers_screen.dart';
import 'order/order_draft.dart';
import 'order/pickup_screen.dart';
import 'order/rating_screen.dart';
import 'order/search_screen.dart';
import 'home/saved_place_screen.dart';
import 'order/quote_screen.dart';
import 'order/tracking_screen.dart';
import 'order/trip.dart';
import 'notifications/trip_alerts.dart';
import 'profile/profile_setup_screen.dart';

GoRouter buildRouter({
  required AuthService auth,
  required ProfileService profiles,
  PlaceSearch? places,
  OfferService? offers,
  CourseService? courses,
  QuoteService? quotes,
  RouteService? routes,
  OrderDraft? draft,
  TripController? trip,
  TripAlerts? alerts,
  LocationService location = const FakeLocationService(),
  bool googleMaps = false,
  String initialLocation = '/',
}) {
  final placeSearch = places ?? FakePlaceSearch();
  final offerService = offers ?? FakeOfferService();
  final courseService = courses ?? FakeCourseService();
  final quoteService = quotes ?? FakeQuoteService();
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
          quotes: quoteService,
          trip: course,
          places: placeSearch,
          alerts: alerts,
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
          // Sans service de trajet : l'estimation suffit.
          routes: routes,
          googleMaps: googleMaps,
          initialPlaceId: state.extra is String ? state.extra! as String : null,
        ),
      ),
      GoRoute(
        path: '/carte/choisir',
        // `extra` : (pour quoi, où commencer). Renvoie le lieu choisi.
        builder: (context, state) {
          final (purpose, start) = state.extra is (MapPickPurpose, LatLng)
              ? state.extra! as (MapPickPurpose, LatLng)
              : (MapPickPurpose.destination, order.pickup);
          return MapPickScreen(
            places: placeSearch,
            location: location,
            start: start,
            purpose: purpose,
            googleMaps: googleMaps,
          );
        },
      ),
      GoRoute(
        path: '/chargement',
        builder: (context, state) =>
            PickupScreen(places: placeSearch, draft: order, location: location),
      ),
      GoRoute(
        path: '/demande',
        // Sans adresse choisie (redémarrage), on revient à la saisie.
        redirect: (context, state) =>
            order.destination == null ? '/adresse' : null,
        builder: (context, state) =>
            GoodsScreen(draft: order, courses: courseService),
      ),
      GoRoute(
        path: '/offres',
        redirect: (context, state) => order.isReady ? null : '/demande',
        builder: (context, state) => OffersScreen(
          draft: order,
          offers: offerService,
          courses: courseService,
          trip: course,
        ),
      ),
      GoRoute(
        path: '/adresses/nouvelle',
        builder: (context, state) =>
            SavedPlaceScreen(places: placeSearch, start: order.pickup),
      ),
      GoRoute(
        path: '/devis',
        // Sans adresse choisie (redémarrage), on revient à la saisie.
        redirect: (context, state) =>
            order.destination == null ? '/adresse' : null,
        builder: (context, state) => QuoteScreen(
          draft: order,
          quotes: quoteService,
          courses: courseService,
        ),
      ),
      GoRoute(
        path: '/recherche',
        // Pas de commande en cours (redémarrage) : retour à l'accueil.
        redirect: (context, state) => course.chosen == null ? '/accueil' : null,
        builder: (context, state) =>
            SearchScreen(trip: course, courses: courseService),
      ),
      GoRoute(
        path: '/suivi',
        // Pas de course en cours (redémarrage) : retour à l'accueil.
        redirect: (context, state) => course.carrier == null
            ? '/accueil'
            // Course programmée : rien à suivre avant le jour prévu.
            : course.phase == TripPhase.booked
            ? '/recherche'
            : null,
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
