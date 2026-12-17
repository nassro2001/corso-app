import 'package:corso_core/corso_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../widgets/fade_slide_in.dart';
import '../widgets/live_route.dart';
import '../order/order_draft.dart';
import '../location/google_map_view.dart';
import 'city_map.dart';

/// Onglet Accueil : la carte en haut, le panneau de commande en dessous.
class HomeTab extends StatefulWidget {
  const HomeTab({
    super.key,
    required this.profile,
    required this.draft,
    required this.bottomInset,
    required this.onNotYetAvailable,
    this.googleMaps = false,
    this.activeCourse,
    this.activeLabel,
    this.activeProgress = 0,
    this.onOpenActive,
  });

  /// Afficher la vraie carte Google (désactivée dans les tests).
  final bool googleMaps;

  /// Course en cours : un bandeau la rappelle en haut du panneau.
  final Course? activeCourse;

  /// Étape vue par l'appli pour cette course, si elle en sait plus.
  final String? activeLabel;

  /// Avancée de la course en cours, de 0 à 1 (petite route animée).
  final double activeProgress;
  final VoidCallback? onOpenActive;

  final CustomerProfile? profile;
  final OrderDraft draft;

  /// Place laissée en bas pour la barre de navigation flottante.
  final double bottomInset;

  /// Les étapes suivantes (adresse, commande) ne sont pas encore codées.
  final ValueChanged<String> onNotYetAvailable;

  @override
  State<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<HomeTab> {
  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final top = MediaQuery.paddingOf(context).top;
    // Le poids se choisit dans la demande : la place va à la carte.
    final mapHeight = size.height * 0.46;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: ColoredBox(
        color: CorsoColors.background,
        child: Stack(
          children: [
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: mapHeight,
              // Vraie carte Google (appli) ; carte dessinée (tests, démo).
              child: widget.googleMaps
                  ? ListenableBuilder(
                      listenable: widget.draft,
                      builder: (context, _) =>
                          GoogleMapView(center: widget.draft.pickup),
                    )
                  : const CityMap(),
            ),
            Positioned(
              top: top + 12,
              left: 16,
              right: 16,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // Sur la carte : lisible en grand texte, sans tout couvrir.
                  MediaQuery.withClampedTextScaling(
                    maxScaleFactor: 1.3,
                    child: _Greeting(profile: widget.profile),
                  ),
                  _RoundButton(
                    icon: Icons.notifications_none_rounded,
                    label: 'Notifications',
                    onTap: () => widget.onNotYetAvailable('Les notifications'),
                  ),
                ],
              ),
            ),
            // Chiffre d'exemple : affiché seulement hors version publiée, en
            // attendant le vrai nombre de transporteurs disponibles.
            if (!kReleaseMode)
              Positioned(
                right: 16,
                top: mapHeight - 28 - 16 - 36,
                child: MediaQuery.withClampedTextScaling(
                  maxScaleFactor: 1.3,
                  child: const _NearbyTrucks(count: 12),
                ),
              ),
            // Agrandir la carte en plein écran.
            Positioned(
              left: 16,
              top: mapHeight - 28 - 16 - 48,
              child: _RoundButton(
                key: const Key('map-expand'),
                icon: Icons.open_in_full_rounded,
                label: 'Agrandir la carte',
                onTap: () => context.push('/carte'),
              ),
            ),
            Positioned(
              top: mapHeight - 28,
              left: 0,
              right: 0,
              bottom: 0,
              child: _sheet(context),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sheet(BuildContext context) {
    var i = 0;
    Widget item(Widget child) =>
        FadeSlideIn(delay: FadeSlideIn.step(i++), child: child);

    return Container(
      decoration: BoxDecoration(
        color: CorsoColors.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        boxShadow: [
          BoxShadow(
            color: CorsoColors.ink.withValues(alpha: 0.08),
            blurRadius: 24,
            offset: const Offset(0, -8),
          ),
        ],
      ),
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 10, 20, widget.bottomInset + 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 5,
                decoration: BoxDecoration(
                  color: CorsoColors.border,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
            const SizedBox(height: 16),
            if (widget.activeCourse != null) ...[
              _ActiveCourse(
                course: widget.activeCourse!,
                label: widget.activeLabel,
                progress: widget.activeProgress,
                onTap: widget.onOpenActive,
              ),
              const SizedBox(height: 16),
            ],
            item(
              Text(
                'Qu\'est-ce qu\'on transporte aujourd\'hui ?',
                style: CorsoFonts.saira(
                  size: 24,
                  color: CorsoColors.navy,
                  height: 1.15,
                ),
              ),
            ),
            const SizedBox(height: 16),
            item(
              ListenableBuilder(
                listenable: widget.draft,
                builder: (context, _) => _RouteBox(
                  pickup: widget.draft.pickupLabel,
                  onTap: widget.onNotYetAvailable,
                ),
              ),
            ),
            const SizedBox(height: 12),
            // Raccourcis côte à côte ; l'un sous l'autre en grand texte, pour
            // ne pas couper leur nom (Apple, Typography › Dynamic Type).
            item(
              Builder(
                builder: (context) {
                  final shortcuts = [
                    _Shortcut(
                      icon: Icons.warehouse_outlined,
                      label: 'Entrepôt Yopougon',
                      onTap: () => context.push('/adresse', extra: 'ziyop'),
                    ),
                    _Shortcut(
                      icon: Icons.history_rounded,
                      label: 'Port, Vridi',
                      onTap: () => context.push('/adresse', extra: 'port'),
                    ),
                  ];
                  if (MediaQuery.textScalerOf(context).scale(10) > 13) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        shortcuts[0],
                        const SizedBox(height: 8),
                        shortcuts[1],
                      ],
                    );
                  }
                  return Row(
                    children: [
                      Expanded(child: shortcuts[0]),
                      const SizedBox(width: 8),
                      Expanded(child: shortcuts[1]),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Greeting extends StatelessWidget {
  const _Greeting({required this.profile});

  final CustomerProfile? profile;

  @override
  Widget build(BuildContext context) {
    final p = profile;
    return Container(
      padding: const EdgeInsets.fromLTRB(6, 6, 16, 6),
      decoration: BoxDecoration(
        color: CorsoColors.surface,
        borderRadius: BorderRadius.circular(999),
        boxShadow: _floatingShadow,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: CorsoColors.ink,
              shape: BoxShape.circle,
            ),
            child: p == null
                ? const Icon(
                    Icons.person_rounded,
                    size: 20,
                    color: Colors.white,
                  )
                : Text(
                    p.initials,
                    style: CorsoFonts.saira(size: 15, color: Colors.white),
                  ),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Bonjour',
                style: CorsoFonts.manrope(size: 12, color: CorsoColors.asphalt),
              ),
              Text(
                p?.firstName ?? 'et bienvenue',
                style: CorsoFonts.manrope(
                  size: 15,
                  weight: FontWeight.w700,
                  color: CorsoColors.navy,
                  height: 1.1,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

final _floatingShadow = [
  BoxShadow(
    color: CorsoColors.ink.withValues(alpha: 0.12),
    blurRadius: 16,
    offset: const Offset(0, 6),
  ),
];

class _RoundButton extends StatelessWidget {
  const _RoundButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: _floatingShadow,
      ),
      child: IconButton(
        onPressed: onTap,
        tooltip: label,
        style: IconButton.styleFrom(
          backgroundColor: CorsoColors.surface,
          foregroundColor: CorsoColors.navy,
          minimumSize: const Size.square(48),
        ),
        icon: Icon(icon),
      ),
    );
  }
}

class _NearbyTrucks extends StatelessWidget {
  const _NearbyTrucks({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: CorsoColors.surface,
        borderRadius: BorderRadius.circular(999),
        boxShadow: _floatingShadow,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: CorsoColors.success,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            '$count camions près de vous',
            style: CorsoFonts.manrope(
              size: 13,
              weight: FontWeight.w700,
              color: CorsoColors.navy,
            ),
          ),
        ],
      ),
    );
  }
}

class _RouteBox extends StatelessWidget {
  const _RouteBox({required this.pickup, required this.onTap});

  final String pickup;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: CorsoColors.border, width: 2),
      ),
      child: Column(
        children: [
          Material(
            color: CorsoColors.surface,
            child: InkWell(
              onTap: () => onTap('Le choix du lieu de chargement'),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 56),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  child: Row(
                    children: [
                      const _Dot(origin: true),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Chargement',
                              style: CorsoFonts.manrope(
                                size: 12,
                                color: CorsoColors.asphalt,
                              ),
                            ),
                            Text(
                              pickup,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: CorsoFonts.manrope(
                                size: 15,
                                weight: FontWeight.w700,
                                color: CorsoColors.navy,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Container(
            height: 1.5,
            margin: const EdgeInsets.only(left: 48),
            color: CorsoColors.border,
          ),
          Material(
            color: CorsoColors.orangeSoft,
            child: InkWell(
              key: const Key('destination'),
              onTap: () => context.push('/adresse'),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 60),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  child: Row(
                    children: [
                      const _Dot(origin: false),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Où livrer ?',
                          style: CorsoFonts.manrope(
                            size: 17,
                            weight: FontWeight.w800,
                            color: CorsoColors.navy,
                          ),
                        ),
                      ),
                      Icon(Icons.search_rounded, color: CorsoColors.orangeDark),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({required this.origin});

  final bool origin;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 22,
      height: 22,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: origin ? CorsoColors.orangeSoft : CorsoColors.ink,
        shape: BoxShape.circle,
      ),
      child: Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(
          color: origin ? CorsoColors.orange : CorsoColors.surface,
          borderRadius: BorderRadius.circular(origin ? 4 : 2),
        ),
      ),
    );
  }
}

class _Shortcut extends StatelessWidget {
  const _Shortcut({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: CorsoColors.background,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Row(
              children: [
                Icon(icon, size: 18, color: CorsoColors.orangeDark),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: CorsoFonts.manrope(
                      size: 14,
                      weight: FontWeight.w700,
                      color: CorsoColors.navy,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Bandeau « course en cours » : la retrouver d'un geste depuis l'Accueil.
class _ActiveCourse extends StatelessWidget {
  const _ActiveCourse({
    required this.course,
    required this.onTap,
    this.label,
    this.progress = 0,
  });

  final String? label;
  final double progress;

  final Course course;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return BreathingBorder(
      radius: 16,
      child: Material(
        color: CorsoColors.orangeSoft,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: const Key('active-course'),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 64),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
              child: Row(
                children: [
                  Icon(
                    Icons.local_shipping_outlined,
                    color: CorsoColors.orangeDark,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Course en cours · ${course.dropoff.name}',
                          style: CorsoFonts.manrope(
                            size: 15,
                            weight: FontWeight.w700,
                            color: CorsoColors.navy,
                          ),
                        ),
                        Text(
                          label ?? course.state.label,
                          style: CorsoFonts.manrope(
                            size: 14,
                            weight: FontWeight.w600,
                            color: CorsoColors.orangeDark,
                          ),
                        ),
                        const SizedBox(height: 4),
                        LiveRoute(progress: progress, height: 22),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, color: CorsoColors.navy),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
