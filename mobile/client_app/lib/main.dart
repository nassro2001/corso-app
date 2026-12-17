import 'package:corso_core/corso_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'src/location/location_service.dart';
import 'src/notifications/trip_alerts.dart';
import 'src/order/order_draft.dart';
import 'src/order/trip.dart';
import 'src/router.dart';
import 'src/settings/appearance.dart';

/// `--dart-define=CORSO_DEMO=true` : appli de démonstration sans serveur
/// (faux services, code 123456).
const _demo = bool.fromEnvironment('CORSO_DEMO');

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final AuthService auth;
  final ProfileService profiles;
  final OfferService offers;
  final CourseService courses;
  final QuoteService quotes;
  final RouteService routes;
  PlaceSearch? places;
  // Partagé avec l'écran Adresse (point de chargement de la recherche).
  final draft = OrderDraft();
  if (_demo) {
    auth = FakeAuthService();
    profiles = FakeProfileService();
    offers = FakeOfferService(latency: const Duration(milliseconds: 400));
    // Historique fictif : de quoi essayer les filtres de l'onglet Courses.
    courses = FakeCourseService(
      latency: const Duration(milliseconds: 400),
      initial: sampleCourseHistory(DateTime.now()),
    );
    quotes = FakeQuoteService(latency: const Duration(milliseconds: 400));
    routes = FakeRouteService(latency: const Duration(milliseconds: 600));
  } else {
    // Serveur réel : l'API CORSO (API_BASE_URL, par défaut l'ordinateur
    // vu depuis l'émulateur : http://10.0.2.2:3001/api).
    final api = CorsoApiClient();
    final session = SessionManager(api: api, store: SecureTokenStore());
    auth = ApiAuthService(api: api, session: session);
    profiles = ApiProfileService(api: api, session: session);
    offers = ApiOfferService(api: api, session: session);
    courses = ApiCourseService(api: api, session: session);
    quotes = ApiQuoteService(api: api, session: session);
    routes = ApiRouteService(api: api, session: session);
    places = ApiPlaceSearch(
      api: api,
      session: session,
      origin: () => draft.pickup,
    );
  }
  // Alertes aux étapes de la course, quand l'appli est en arrière-plan.
  final trip = TripController();
  final alerts = TripAlerts(
    trip: trip,
    notifier: LocalNotifier(),
    prefs: SharedPreferencesAsync(),
  )..attach();
  // Apparence choisie dans Compte (automatique par défaut).
  final appearance = AppearanceSettings(prefs: SharedPreferencesAsync())
    ..load();
  runApp(
    CorsoClientApp(
      trip: trip,
      alerts: alerts,
      appearance: appearance,
      auth: auth,
      profiles: profiles,
      offers: offers,
      courses: courses,
      quotes: quotes,
      routes: routes,
      places: places,
      draft: draft,
      location: DeviceLocationService(),
      googleMaps: true,
    ),
  );
}

class CorsoClientApp extends StatefulWidget {
  const CorsoClientApp({
    super.key,
    required this.auth,
    required this.profiles,
    this.offers,
    this.courses,
    this.quotes,
    this.routes,
    this.places,
    this.draft,
    this.location = const FakeLocationService(),
    this.googleMaps = false,
    this.trip,
    this.alerts,
    this.appearance,
  });

  /// Apparence choisie dans Compte ; par défaut, suit le téléphone.
  final AppearanceSettings? appearance;

  /// Course suivie ; par défaut une nouvelle (tests).
  final TripController? trip;

  /// Alertes de course ; aucune dans les tests.
  final TripAlerts? alerts;

  final AuthService auth;
  final ProfileService profiles;

  /// Par défaut : offres de démonstration (tests).
  final OfferService? offers;

  /// Par défaut : commandes de démonstration (tests).
  final CourseService? courses;

  /// Par défaut : devis de démonstration (tests).
  final QuoteService? quotes;
  final RouteService? routes;

  /// Par défaut : lieux d'exemple (tests, démonstration).
  final PlaceSearch? places;
  final OrderDraft? draft;

  /// GPS du téléphone (point de chargement) ; aucun dans les tests.
  final LocationService location;

  /// Vraie carte Google ; carte dessinée dans les tests (pas de vue native).
  final bool googleMaps;

  @override
  State<CorsoClientApp> createState() => _CorsoClientAppState();
}

class _CorsoClientAppState extends State<CorsoClientApp> {
  late final GoRouter _router = buildRouter(
    auth: widget.auth,
    profiles: widget.profiles,
    offers: widget.offers,
    courses: widget.courses,
    quotes: widget.quotes,
    routes: widget.routes,
    places: widget.places,
    draft: widget.draft,
    location: widget.location,
    googleMaps: widget.googleMaps,
    trip: widget.trip,
    alerts: widget.alerts,
  );

  late final AppearanceSettings _appearance =
      widget.appearance ?? AppearanceSettings();

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _appearance,
      builder: (context, _) => _app(),
    );
  }

  Widget _app() {
    return MaterialApp.router(
      title: 'CORSO',
      debugShowCheckedModeBanner: false,
      theme: corsoTheme(),
      // Mode sombre : suit le téléphone par défaut ; le client peut forcer
      // clair ou sombre dans Compte › Apparence.
      darkTheme: corsoTheme(CorsoPalette.dark),
      themeMode: _appearance.mode,
      builder: (context, child) => AppearanceScope(
        settings: _appearance,
        child: CorsoAppearance(child: child!),
      ),
      // Appli en français : calendriers, horloge (24 h), libellés système.
      locale: const Locale('fr', 'FR'),
      supportedLocales: const [Locale('fr', 'FR')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      routerConfig: _router,
    );
  }
}
