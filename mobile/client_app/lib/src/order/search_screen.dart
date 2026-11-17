import 'dart:math' as math;

import 'package:corso_core/corso_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../home/vehicle_visuals.dart';
import '../widgets/fade_slide_in.dart';
import 'trip.dart';
import 'trip_map.dart';
import 'trip_widgets.dart';

/// Écran 8 : recherche d'un transporteur, puis transporteur trouvé.
/// Aucun paiement ici : le client paiera au chargement.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key, required this.trip, required this.courses});

  final TripController trip;
  final CourseService courses;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen>
    with SingleTickerProviderStateMixin {
  late final _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  );
  TripPhase? _lastPhase;

  @override
  void initState() {
    super.initState();
    widget.trip.addListener(_onTrip);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncPulse();
  }

  void _onTrip() {
    final phase = widget.trip.phase;
    if (_lastPhase == TripPhase.searching && phase != TripPhase.searching) {
      HapticFeedback.mediumImpact();
    }
    _lastPhase = phase;
    _syncPulse();
  }

  void _syncPulse() {
    final searching = widget.trip.phase == TripPhase.searching;
    if (searching && !MediaQuery.disableAnimationsOf(context)) {
      if (!_pulse.isAnimating) _pulse.repeat();
    } else {
      _pulse.stop();
    }
  }

  @override
  void dispose() {
    widget.trip.removeListener(_onTrip);
    _pulse.dispose();
    super.dispose();
  }

  Future<void> _confirmCancel({required bool found}) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(found ? 'Annuler la course ?' : 'Annuler la demande ?'),
        content: const Text(
          'Vous n\'avez rien payé : aucun frais ne vous sera demandé.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Continuer'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(foregroundColor: CorsoColors.error),
            child: const Text('Annuler'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final id = widget.trip.courseId;
    if (id != null) {
      try {
        await widget.courses.cancel(id);
      } on ApiException catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(e.message),
              behavior: SnackBarBehavior.floating,
              backgroundColor: CorsoColors.navy,
            ),
          );
        return;
      }
    }
    if (!mounted) return;
    widget.trip.cancel();
    if (found) {
      context.go('/accueil');
    } else {
      context.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final mapHeight = math.min(420.0, size.height * 0.48);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: CorsoColors.background,
        body: ListenableBuilder(
          listenable: Listenable.merge([widget.trip, _pulse]),
          builder: (context, _) {
            final trip = widget.trip;
            final found = trip.phase != TripPhase.searching;
            return Stack(
              children: [
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  height: mapHeight,
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(end: found ? -0.22 : -0.4),
                    duration: const Duration(milliseconds: 900),
                    curve: Curves.easeInOut,
                    builder: (context, truck, _) => TripMap(
                      pulse: found ? null : _pulse.value,
                      showRoute: false,
                      centerOnPickup: true,
                      truckAt: found ? truck : null,
                    ),
                  ),
                ),
                if (found)
                  Positioned(
                    top: MediaQuery.paddingOf(context).top + 12,
                    left: 0,
                    right: 0,
                    child: const Center(
                      child: FadeSlideIn(
                        child: MapPill(
                          child: Text.rich(
                            TextSpan(
                              text: 'Arrive dans ',
                              children: [
                                TextSpan(
                                  text: '8 min',
                                  style: TextStyle(color: Color(0xFFFFB27A)),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                Positioned(
                  top: mapHeight - 28,
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: TripSheet(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 380),
                      switchInCurve: Curves.easeOutCubic,
                      transitionBuilder: (child, a) => FadeTransition(
                        opacity: a,
                        child: SlideTransition(
                          position: Tween(
                            begin: const Offset(0, 0.08),
                            end: Offset.zero,
                          ).animate(a),
                          child: child,
                        ),
                      ),
                      child: found
                          ? _Found(
                              key: const ValueKey('found'),
                              trip: trip,
                              onCancel: () => _confirmCancel(found: true),
                            )
                          : _Searching(
                              key: const ValueKey('searching'),
                              trip: trip,
                              onCancel: () => _confirmCancel(found: false),
                            ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Searching extends StatelessWidget {
  const _Searching({super.key, required this.trip, required this.onCancel});

  final TripController trip;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final when = trip.scheduledAt == null ? 'Maintenant' : 'Programmée';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              Semantics(
                liveRegion: true,
                child: Text(
                  'Recherche d\'un transporteur…',
                  style: CorsoFonts.saira(
                    size: 26,
                    color: CorsoColors.navy,
                    height: 1.15,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Nous contactons les ${trip.vehicle.searchName} vérifiés les '
                'plus proches. Vous ne payez qu\'au chargement, et CORSO '
                'garde l\'argent jusqu\'à la livraison.',
                style: text.bodyLarge?.copyWith(fontSize: 15),
              ),
              const SizedBox(height: 16),
              ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: SizedBox(
                  height: 6,
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(end: trip.searchProgress),
                    duration: const Duration(milliseconds: 200),
                    builder: (context, v, _) => LinearProgressIndicator(
                      value: v,
                      backgroundColor: CorsoColors.background,
                      color: CorsoColors.orange,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: CorsoColors.background,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${trip.pickupLabel} → ${trip.destination.name}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: CorsoFonts.manrope(
                              size: 14,
                              weight: FontWeight.w700,
                              color: CorsoColors.navy,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${trip.vehicle.quoteName} · $when',
                            style: CorsoFonts.manrope(
                              size: 13,
                              color: CorsoColors.asphalt,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      formatFcfa(trip.price),
                      style: CorsoFonts.saira(
                        size: 17,
                        color: CorsoColors.navy,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        OutlineAction(label: 'Annuler la demande', onTap: onCancel),
      ],
    );
  }
}

class _Found extends StatelessWidget {
  const _Found({super.key, required this.trip, required this.onCancel});

  final TripController trip;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final carrier = trip.carrier!;
    final grey = CorsoFonts.manrope(size: 12, color: CorsoColors.asphalt);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              Semantics(
                liveRegion: true,
                label: 'Transporteur trouvé',
                child: Row(
                  children: [
                    CarrierAvatar(carrier: carrier, verified: true),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            carrier.fullName,
                            style: CorsoFonts.manrope(
                              size: 17,
                              weight: FontWeight.w700,
                              color: CorsoColors.navy,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Row(
                            children: [
                              const Icon(
                                Icons.star_rounded,
                                size: 16,
                                color: CorsoColors.orange,
                              ),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  '${carrier.ratingLabel} · ${carrier.trips} '
                                  'courses · vérifié CORSO',
                                  style: CorsoFonts.manrope(
                                    size: 13,
                                    color: CorsoColors.asphalt,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: CorsoColors.background,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(carrier.vehicle, style: grey),
                          const SizedBox(height: 2),
                          Text(
                            carrier.plate,
                            style: CorsoFonts.manrope(
                              size: 16,
                              weight: FontWeight.w700,
                              color: CorsoColors.navy,
                              letterSpacing: 1,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text('Code de livraison', style: grey),
                        DeliveryCodeText(trip.deliveryCode),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'À donner au chauffeur à l\'arrivée : c\'est ce code qui lui '
                'débloque son paiement.',
                style: CorsoFonts.manrope(
                  size: 13,
                  color: CorsoColors.asphalt,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: SoftAction(
                      icon: Icons.call_outlined,
                      label: 'Appeler',
                      onTap: () => showNotYet(context, 'L\'appel au chauffeur'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: SoftAction(
                      icon: Icons.chat_bubble_outline_rounded,
                      label: 'Message',
                      onTap: () => showNotYet(context, 'La messagerie'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: OutlineAction(label: 'Annuler', onTap: onCancel),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: FilledButton(
                key: const Key('follow-trip'),
                onPressed: () => context.push('/suivi'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                ),
                child: const Text('Suivre la course'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

extension on VehicleCategory {
  /// « camions 3,5 t », pour la phrase de recherche.
  String get searchName => switch (this) {
    VehicleCategory.tricycle => 'tricycles',
    VehicleCategory.pickup => 'pick-up',
    VehicleCategory.van => 'fourgonnettes',
    VehicleCategory.truck3_5t => 'camions 3,5 t',
    VehicleCategory.truck5t => 'camions 5 t',
    VehicleCategory.truck10t => 'camions 10 t',
  };
}
