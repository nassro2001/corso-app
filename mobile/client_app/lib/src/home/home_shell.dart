import 'package:corso_core/corso_core.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../widgets/fade_slide_in.dart';
import '../order/order_draft.dart';
import '../location/location_service.dart';
import 'courses_tab.dart';
import 'home_tab.dart';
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
  });

  /// Commandes du client (onglet Courses).
  final CourseService? courses;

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

  @override
  void initState() {
    super.initState();
    // Appli rouverte : le profil n'est pas encore en mémoire.
    if (widget.profiles.current == null) _loadProfile();
    _locate();
  }

  Future<void> _locate() async {
    if (widget.draft.pickupFromGps) return;
    final here = await widget.location.current();
    if (here != null && mounted) widget.draft.setPickupFromGps(here);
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
          backgroundColor: CorsoColors.navy,
        ),
      );
  }

  Future<void> _logout() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Se déconnecter ?'),
        content: const Text(
          'Vous devrez recevoir un nouveau code pour vous reconnecter.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(foregroundColor: CorsoColors.error),
            child: const Text('Se déconnecter'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await widget.auth.logout();
    widget.profiles.clear();
    if (mounted) context.go('/bienvenue');
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    final navSpace = 72 + 30 + bottom + 12;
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
                ),
                widget.courses == null
                    ? const _ComingSoon(
                        icon: Icons.local_shipping_outlined,
                        title: 'Vos courses',
                        text:
                            'Vos commandes en cours et passées apparaîtront '
                            'ici, avec le suivi en direct.',
                      )
                    : CoursesTab(
                        courses: widget.courses!,
                        bottomInset: navSpace,
                        refresh: _coursesRefresh,
                        onOrder: () => context.push('/adresse'),
                      ),
                const _ComingSoon(
                  icon: Icons.account_balance_wallet_outlined,
                  title: 'Paiements',
                  text:
                      'Vos paiements Mobile Money et vos reçus apparaîtront ici.',
                ),
                _ComingSoon(
                  icon: Icons.person_outline_rounded,
                  title: 'Votre compte',
                  text: 'Profil, adresses enregistrées et réglages.',
                  action: OutlinedButton.icon(
                    key: const Key('logout'),
                    onPressed: _logout,
                    icon: const Icon(Icons.logout_rounded),
                    label: const Text('Se déconnecter'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(200, 52),
                      foregroundColor: CorsoColors.navy,
                      side: const BorderSide(
                        color: CorsoColors.border,
                        width: 2,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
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
    this.action,
  });

  final IconData icon;
  final String title;
  final String text;
  final Widget? action;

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
