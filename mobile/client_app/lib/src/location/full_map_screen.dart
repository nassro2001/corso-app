import 'package:corso_core/corso_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../home/city_map.dart';
import '../order/order_draft.dart';
import 'google_map_view.dart';
import 'location_service.dart';

/// Carte en plein écran, ouverte depuis l'Accueil : on s'y déplace
/// librement, on se recentre sur sa position, puis « Où livrer ? ».
class FullMapScreen extends StatefulWidget {
  const FullMapScreen({
    super.key,
    required this.draft,
    required this.location,
    required this.googleMaps,
  });

  final OrderDraft draft;
  final LocationService location;
  final bool googleMaps;

  @override
  State<FullMapScreen> createState() => _FullMapScreenState();
}

class _FullMapScreenState extends State<FullMapScreen> {
  bool _locating = false;

  /// Change à chaque « Ma position » : la caméra revient sur le point même
  /// si la position n'a pas bougé.
  int _recenter = 0;

  Future<void> _locate() async {
    setState(() => _locating = true);
    final here = await widget.location.current();
    if (!mounted) return;
    setState(() {
      _locating = false;
      _recenter++;
    });
    if (here != null) {
      widget.draft.setPickupFromGps(here);
    } else {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              'Position introuvable. Activez la localisation du téléphone '
              'et autorisez CORSO à l\'utiliser.',
            ),
            behavior: SnackBarBehavior.floating,
            backgroundColor: CorsoColors.ink,
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        body: ListenableBuilder(
          listenable: widget.draft,
          builder: (context, _) => Stack(
            children: [
              Positioned.fill(
                child: widget.googleMaps
                    ? GoogleMapView(
                        key: ValueKey(_recenter),
                        center: widget.draft.pickup,
                        bottomPadding: 140,
                      )
                    : const CityMap(),
              ),
              Positioned(
                top: padding.top + 12,
                left: 16,
                child: _MapButton(
                  icon: Icons.close_rounded,
                  label: 'Fermer la carte',
                  onTap: () => context.pop(),
                ),
              ),
              Positioned(
                right: 16,
                bottom: padding.bottom + 150,
                child: _MapButton(
                  key: const Key('map-locate'),
                  icon: _locating
                      ? Icons.more_horiz_rounded
                      : Icons.my_location_rounded,
                  label: 'Ma position',
                  onTap: _locating ? null : _locate,
                ),
              ),
              Positioned(
                left: 16,
                right: 16,
                bottom: padding.bottom + 16,
                child: _PickupCard(
                  label: widget.draft.pickupLabel,
                  fromGps: widget.draft.pickupFromGps,
                  onOrder: () => context.push('/adresse'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MapButton extends StatelessWidget {
  const _MapButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: CorsoColors.surface,
      shape: const CircleBorder(),
      elevation: 3,
      shadowColor: CorsoColors.ink.withValues(alpha: 0.3),
      child: IconButton(
        onPressed: onTap,
        tooltip: label,
        style: IconButton.styleFrom(
          minimumSize: const Size.square(52),
          foregroundColor: CorsoColors.navy,
        ),
        icon: Icon(icon),
      ),
    );
  }
}

class _PickupCard extends StatelessWidget {
  const _PickupCard({
    required this.label,
    required this.fromGps,
    required this.onOrder,
  });

  final String label;
  final bool fromGps;
  final VoidCallback onOrder;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: CorsoColors.surface,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: CorsoColors.ink.withValues(alpha: 0.15),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 12,
                height: 12,
                decoration: const BoxDecoration(
                  color: CorsoColors.orange,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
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
                      label,
                      style: CorsoFonts.manrope(
                        size: 15,
                        weight: FontWeight.w700,
                        color: CorsoColors.navy,
                      ),
                    ),
                    if (!fromGps)
                      Text(
                        'Position GPS indisponible : point par défaut.',
                        style: CorsoFonts.manrope(
                          size: 12,
                          color: CorsoColors.asphalt,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: onOrder,
            icon: const Icon(Icons.search_rounded),
            label: const Text('Où livrer ?'),
          ),
        ],
      ),
    );
  }
}
