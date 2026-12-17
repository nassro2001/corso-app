import 'dart:math' as math;

import 'package:corso_core/corso_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../home/vehicle_visuals.dart';
import '../widgets/fade_slide_in.dart';
import '../widgets/adaptive.dart';
import 'order_draft.dart';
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
    // Déjà payé : l'argent est en séquestre, la course va jusqu'au bout.
    if (!widget.trip.canCancel) return;
    // Libellés explicites : « Annuler » seul serait ambigu ici.
    final ok = await confirm(
      context,
      title: found ? 'Annuler la course ?' : 'Annuler la demande ?',
      message: "Vous n'avez rien payé : aucun frais ne vous sera demandé.",
      confirmLabel: found ? 'Annuler la course' : 'Annuler la demande',
      cancelLabel: found ? 'Garder la course' : 'Garder la demande',
      destructive: true,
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
              backgroundColor: CorsoColors.ink,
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
      value: CorsoColors.isDark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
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
                      // Course programmée : pas de camion en route avant le jour prévu.
                      truckAt: found && trip.phase != TripPhase.booked
                          ? truck
                          : null,
                    ),
                  ),
                ),
                if (found)
                  Positioned(
                    top: MediaQuery.paddingOf(context).top + 12,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: FadeSlideIn(
                        child: MapPill(
                          child: Text.rich(
                            TextSpan(
                              text: trip.scheduledAt == null
                                  ? 'Arrive dans '
                                  : 'Prévu ',
                              children: [
                                TextSpan(
                                  text: trip.scheduledAt == null
                                      ? '${trip.pickupMinutes} min'
                                      : formatWhen(trip.scheduledAt!),
                                  style: const TextStyle(
                                    color: Color(0xFFFFB27A),
                                  ),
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
    final when = trip.scheduledAt == null
        ? 'Maintenant'
        : formatWhen(trip.scheduledAt!);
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
                  'En attente de ${trip.chosen!.shortName}…',
                  style: CorsoFonts.saira(
                    size: 26,
                    color: CorsoColors.navy,
                    height: 1.15,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Le transporteur doit confirmer votre demande. Vous ne payez '
                'qu\'au chargement, et CORSO garde l\'argent jusqu\'à la '
                'livraison.',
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
    final booked = trip.phase == TripPhase.booked;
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
                label: '${carrier.shortName} a confirmé',
                child: Row(
                  children: [
                    CarrierAvatar(carrier: carrier, verified: true),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            carrier.name,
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
                                  '${carrier.record} · vérifié',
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
                          Text('Véhicule', style: grey),
                          const SizedBox(height: 2),
                          Text(
                            [carrier.vehicle, ?carrier.plate].join(' · '),
                            style: CorsoFonts.manrope(
                              size: 16,
                              weight: FontWeight.w700,
                              color: CorsoColors.navy,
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
              if (booked) ...[
                const SizedBox(height: 12),
                _BookedNote(trip: trip),
              ],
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
            // Plus d'annulation une fois payé.
            if (trip.canCancel) ...[
              Expanded(
                child: OutlineAction(label: 'Annuler', onTap: onCancel),
              ),
              const SizedBox(width: 10),
            ],
            Expanded(
              flex: 2,
              child: booked
                  // Course programmée : rien à suivre avant le jour prévu.
                  ? FilledButton(
                      key: const Key('booked-home'),
                      onPressed: () => context.go('/accueil'),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(52),
                      ),
                      child: const Text('Retour à l\'accueil'),
                    )
                  : FilledButton(
                      key: const Key('follow-trip'),
                      // Remplace cet écran : au retour du suivi, on revient
                      // à l'Accueil, pas ici.
                      onPressed: () => context.pushReplacement('/suivi'),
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

/// Course programmée et confirmée : ce qui se passe ensuite.
class _BookedNote extends StatelessWidget {
  const _BookedNote({required this.trip});

  final TripController trip;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('booked-note'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: CorsoColors.orangeSoft,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.event_available_rounded, color: CorsoColors.orangeDark),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${trip.carrier!.shortName} viendra '
                  '${formatWhenLong(trip.scheduledAt!)}',
                  style: CorsoFonts.manrope(
                    size: 15,
                    weight: FontWeight.w700,
                    color: CorsoColors.navy,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Rien à payer d\'ici là. Retrouvez cette course et son code '
                  'dans l\'onglet Courses.',
                  style: CorsoFonts.manrope(
                    size: 14,
                    color: CorsoColors.asphalt,
                    height: 1.45,
                  ),
                ),
                // Simulation : avance au jour prévu. Jamais dans la version
                // publiée.
                if (!kReleaseMode)
                  TextButton(
                    key: const Key('demo-day'),
                    onPressed: trip.skip,
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 44),
                      padding: EdgeInsets.zero,
                      foregroundColor: CorsoColors.orangeDark,
                    ),
                    child: const Text('Démo : passer au jour prévu ›'),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
