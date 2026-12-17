import 'package:corso_core/corso_core.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../widgets/fade_slide_in.dart';
import '../widgets/live_route.dart';
import '../order/order_draft.dart';
import '../location/location_service.dart';
import '../widgets/adaptive.dart';
import '../order/trip.dart';
import '../notifications/trip_alerts.dart';
import 'course_sheet.dart';
import 'courses_tab.dart';
import 'account_tab.dart';
import 'home_tab.dart';
import 'payments_tab.dart';
import 'pill_nav_bar.dart';

/// Écran 5 : Accueil, avec la barre de navigation flottante (pilule sombre).
class HomeShell extends StatefulWidget {
  const HomeShell({
    super.key,
    required this.profiles,
    required this.draft,
    required this.auth,
    this.location = const FakeLocationService(),
    this.googleMaps = false,
    this.courses,
    this.quotes,
    this.trip,
    this.places,
    this.alerts,
  });

  /// Alertes de course (réglage dans Compte) ; `null` : pas de réglage.
  final TripAlerts? alerts;

  /// Commandes du client (onglet Courses).
  final CourseService? courses;

  /// Demandes de devis (onglet Courses).
  final QuoteService? quotes;

  /// Course suivie par l'appli (bandeau « course en cours », liste).
  final TripController? trip;

  /// Adresses enregistrées (onglet Compte).
  final PlaceSearch? places;

  /// Position GPS du client (point de chargement).
  final LocationService location;
  final bool googleMaps;

  final ProfileService profiles;
  final OrderDraft draft;
  final AuthService auth;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  static const _items = [
    NavItem(icon: Icons.home_rounded, label: 'Accueil'),
    NavItem(icon: Icons.local_shipping_outlined, label: 'Courses'),
    NavItem(icon: Icons.account_balance_wallet_outlined, label: 'Paiements'),
    NavItem(icon: Icons.person_outline_rounded, label: 'Compte'),
  ];

  int _tab = 0;

  /// Incrémenté à chaque ouverture de l'onglet Courses : liste rechargée.
  int _coursesRefresh = 0;
  int _paymentsRefresh = 0;

  /// « +225 07 00 00 00 00 » ou l'e-mail, pour l'onglet Compte.
  static String? _contactLabel(String? contact) {
    if (contact == null) return null;
    if (contact.contains('@')) return contact;
    final d = contact.replaceAll(RegExp(r'\D'), '');
    final pairs = [
      for (var i = 0; i < d.length; i += 2)
        d.substring(i, i + 2 > d.length ? d.length : i + 2),
    ];
    return '+225 ${pairs.join(' ')}';
  }

  /// Première course en cours (bandeau de l'Accueil).
  Course? _active;
  TripPhase? _lastPhase;

  @override
  void initState() {
    super.initState();
    // Appli rouverte : le profil n'est pas encore en mémoire.
    if (widget.profiles.current == null) _loadProfile();
    _locate();
    _loadActive();
    widget.trip?.addListener(_onTrip);
  }

  @override
  void dispose() {
    widget.trip?.removeListener(_onTrip);
    super.dispose();
  }

  /// La course suivie change d'étape (commandée, annulée, livrée…) : le
  /// bandeau est mis à jour.
  void _onTrip() {
    final phase = widget.trip!.phase;
    if (phase == _lastPhase) return;
    _lastPhase = phase;
    _loadActive();
  }

  Future<void> _loadActive() async {
    final courses = widget.courses;
    if (courses == null) return;
    try {
      final mine = await courses.mine();
      if (!mounted) return;
      setState(() {
        // Une course que l'appli a déjà menée à la livraison n'est plus « en
        // cours », même si le serveur ne le sait pas encore.
        final trip = widget.trip;
        _active = mine
            .where((c) => c.state.isActive)
            .where(
              (c) =>
                  !(trip != null &&
                      trip.follows(c.id) &&
                      trip.phase == TripPhase.delivered),
            )
            .firstOrNull;
      });
    } on ApiException {
      // Hors connexion : pas de bandeau.
    }
  }

  void _openActive() {
    final course = _active;
    if (course == null) return;
    showCourseSheet(
      context,
      course: course,
      courses: widget.courses!,
      trip: widget.trip,
      onChanged: _loadActive,
    );
  }

  Future<void> _locate() async {
    if (widget.draft.pickupFromGps || widget.draft.pickupChosen) return;
    final here = await widget.location.current();
    // Le client a pu choisir son lieu de chargement pendant la recherche GPS.
    if (here != null && mounted && !widget.draft.pickupChosen) {
      widget.draft.setPickupFromGps(here);
    }
  }

  Future<void> _loadProfile() async {
    try {
      final profile = await widget.profiles.load();
      if (!mounted) return;
      if (profile == null) {
        // Compte sans profil (appli fermée avant de le remplir).
        context.go('/profil');
      } else {
        setState(() {});
      }
    } on ApiException {
      // Hors connexion : l'Accueil reste utilisable, sans le prénom.
    }
  }

  void _notYet(String what) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('$what arrive à la prochaine étape.'),
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 96),
          backgroundColor: CorsoColors.ink,
        ),
      );
  }

  bool _deleting = false;

  Future<void> _deleteAccount() async {
    if (_deleting) return;
    final ok = await confirm(
      context,
      title: 'Supprimer votre compte ?',
      message:
          'C\'est définitif. Votre profil, votre numéro et vos adresses seront '
          'effacés, et les commandes en attente annulées. Les montants de vos '
          'courses passées restent dans la comptabilité de CORSO.',
      confirmLabel: 'Supprimer',
      destructive: true,
    );
    if (ok != true || !mounted) return;
    setState(() => _deleting = true);
    try {
      await widget.auth.deleteAccount();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _deleting = false);
      await inform(
        context,
        title: 'Compte non supprimé',
        message: e.isNetwork
            ? 'Pas de connexion. Réessayez une fois en ligne.'
            : e.message,
      );
      return;
    }
    widget.profiles.clear();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Compte supprimé')));
    context.go('/bienvenue');
  }

  Future<void> _logout() async {
    final ok = await confirm(
      context,
      title: 'Se déconnecter ?',
      message: 'Vous devrez recevoir un nouveau code pour vous reconnecter.',
      confirmLabel: 'Se déconnecter',
      destructive: true,
    );
    if (ok != true) return;
    await widget.auth.logout();
    widget.profiles.clear();
    if (mounted) context.go('/bienvenue');
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    final navSpace = CommandNavBar.heightOf(context) + bottom + 12;
    return Scaffold(
      backgroundColor: CorsoColors.background,
      body: Stack(
        children: [
          Positioned.fill(
            child: IndexedStack(
              index: _tab,
              children: [
                HomeTab(
                  profile: widget.profiles.current,
                  draft: widget.draft,
                  bottomInset: navSpace,
                  onNotYetAvailable: _notYet,
                  googleMaps: widget.googleMaps,
                  activeCourse: _active,
                  activeLabel:
                      _active != null &&
                          (widget.trip?.follows(_active!.id) ?? false)
                      ? widget.trip!.stateLabel
                      : null,
                  activeProgress: _active == null
                      ? 0
                      : courseProgress(
                          _active!.state,
                          phase: (widget.trip?.follows(_active!.id) ?? false)
                              ? widget.trip!.phase
                              : null,
                        ),
                  onOpenActive: _openActive,
                ),
                widget.courses == null
                    ? const _ComingSoon(
                        icon: Icons.local_shipping_outlined,
                        title: 'Vos courses',
                        text:
                            'Vos commandes en cours et passées apparaîtront '
                            'ici, avec le suivi en direct.',
                      )
                    : _BelowStatusBar(
                        CoursesTab(
                          courses: widget.courses!,
                          quotes: widget.quotes,
                          bottomInset: navSpace,
                          refresh: _coursesRefresh,
                          trip: widget.trip,
                          onOrder: () => context.push('/adresse'),
                        ),
                      ),
                widget.courses == null
                    ? const _ComingSoon(
                        icon: Icons.account_balance_wallet_outlined,
                        title: 'Paiements',
                        text:
                            'Vos paiements Mobile Money et vos reçus '
                            'apparaîtront ici.',
                      )
                    : _BelowStatusBar(
                        PaymentsTab(
                          courses: widget.courses!,
                          trip: widget.trip,
                          bottomInset: navSpace,
                          refresh: _paymentsRefresh,
                        ),
                      ),
                _BelowStatusBar(
                  AccountTab(
                    profiles: widget.profiles,
                    places: widget.places,
                    contact: _contactLabel(widget.auth.verifiedContact),
                    bottomInset: navSpace,
                    onLogout: _logout,
                    onDeleteAccount: _deleteAccount,
                    alerts: widget.alerts,
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: bottom + 12,
            child: FadeSlideIn(
              delay: const Duration(milliseconds: 250),
              offset: 40,
              child: CommandNavBar(
                items: _items,
                currentIndex: _tab,
                onTap: (i) => setState(() {
                  if (i == 1 && _tab != 1) _coursesRefresh++;
                  if (i == 2 && _tab != 2) _paymentsRefresh++;
                  if (i == 0 && _tab != 0) _loadActive();
                  _tab = i;
                }),
                onOrder: () => context.push('/adresse'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Onglets pas encore conçus : état vide qui explique ce qui viendra.
class _ComingSoon extends StatelessWidget {
  const _ComingSoon({
    required this.icon,
    required this.title,
    required this.text,
  });

  final IconData icon;
  final String title;
  final String text;
  final Widget? action = null;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 120),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: CorsoColors.orangeSoft,
                borderRadius: BorderRadius.circular(22),
              ),
              child: Icon(icon, size: 34, color: CorsoColors.orangeDark),
            ),
            const SizedBox(height: 20),
            Text(
              title,
              style: theme.headlineMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(text, style: theme.bodyLarge, textAlign: TextAlign.center),
            if (action != null) ...[const SizedBox(height: 24), action!],
          ],
        ),
      ),
    );
  }
}

/// Onglets en liste : le contenu ne défile pas sous la barre d'état (heure,
/// batterie), qui reste lisible sur le fond de l'appli.
class _BelowStatusBar extends StatelessWidget {
  const _BelowStatusBar(this.child);

  final Widget child;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: CorsoColors.background,
    child: SafeArea(bottom: false, child: child),
  );
}
