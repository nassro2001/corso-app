import 'dart:math' as math;

import 'package:corso_core/corso_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import 'goods_photos.dart';
import 'order_draft.dart';
import 'trip.dart';
import 'trip_map.dart';
import 'trip_widgets.dart';

/// Écran 9 : suivi de la course et paiement au chargement.
class TrackingScreen extends StatefulWidget {
  const TrackingScreen({super.key, required this.trip});

  final TripController trip;

  @override
  State<TrackingScreen> createState() => _TrackingScreenState();
}

class _TrackingScreenState extends State<TrackingScreen> {
  TripPhase? _last;

  @override
  void initState() {
    super.initState();
    _last = widget.trip.phase;
    widget.trip.addListener(_onTrip);
  }

  void _onTrip() {
    final phase = widget.trip.phase;
    if (phase != _last &&
        (phase == TripPhase.loading ||
            phase == TripPhase.delivering ||
            phase == TripPhase.delivered)) {
      HapticFeedback.mediumImpact();
    }
    _last = phase;
  }

  @override
  void dispose() {
    widget.trip.removeListener(_onTrip);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    // Un peu plus haute que la maquette : le trajet descend sous la
    // pastille du haut, qui sinon cache le camion au chargement.
    final mapHeight = math.min(400.0, size.height * 0.46);
    final mapInset = (mapHeight - 340).clamp(0.0, 24.0);
    final top = MediaQuery.paddingOf(context).top;
    // Retour système : vers l'Accueil, jamais vers l'écran de commande (on
    // pourrait y annuler une course déjà payée).
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) context.go('/accueil');
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.dark,
        child: Scaffold(
          backgroundColor: CorsoColors.background,
          body: ListenableBuilder(
            listenable: widget.trip,
            builder: (context, _) {
              final trip = widget.trip;
              final phase = trip.phase;
              // Un trajet par étape (début, fin, en mouvement) ; la clé relance
              // l'animation à chaque changement d'étape, y compris avec « Démo ».
              final (leg, truckStart, truckEnd, moving) = switch (phase) {
                TripPhase.searching ||
                TripPhase.booked ||
                TripPhase.enRoute => ('approche', -0.4, 0.0, true),
                TripPhase.loading ||
                TripPhase.paying => ('chargement', 0.0, 0.0, false),
                TripPhase.delivering => ('livraison', 0.0, 1.0, true),
                TripPhase.delivered => ('livre', 1.0, 1.0, false),
              };
              return Stack(
                children: [
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    height: mapHeight,
                    child: TweenAnimationBuilder<double>(
                      key: ValueKey(leg),
                      tween: Tween(begin: truckStart, end: truckEnd),
                      duration: moving
                          ? trip.legDuration
                          : const Duration(milliseconds: 1),
                      curve: Curves.linear,
                      builder: (context, t, _) => TripMap(
                        routeProgress: t.clamp(0.0, 1.0),
                        truckAt: t,
                        topInset: mapInset,
                      ),
                    ),
                  ),
                  Positioned(
                    top: top + 12,
                    left: 16,
                    right: 16,
                    child: Row(
                      children: [
                        _RoundButton(
                          icon: Icons.arrow_back_ios_new_rounded,
                          label: 'Retour à l\'accueil',
                          onTap: () => context.go('/accueil'),
                        ),
                        Expanded(
                          child: Center(
                            child: AnimatedSwitcher(
                              duration: const Duration(milliseconds: 250),
                              child: MapPill(
                                key: ValueKey(phase),
                                child: Text(_eta(trip)),
                              ),
                            ),
                          ),
                        ),
                        // Simulation : fait avancer la course sans attendre.
                        // Jamais dans la version publiée.
                        if (phase != TripPhase.delivered && !kReleaseMode)
                          TextButton(
                            key: const Key('demo-next'),
                            onPressed: trip.skip,
                            style: TextButton.styleFrom(
                              backgroundColor: Colors.white.withValues(
                                alpha: 0.92,
                              ),
                              foregroundColor: CorsoColors.asphalt,
                              minimumSize: const Size(48, 44),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                              ),
                              textStyle: CorsoFonts.manrope(
                                size: 12,
                                weight: FontWeight.w700,
                              ),
                            ),
                            child: const Text('Démo ›'),
                          )
                        else
                          const SizedBox(width: 48),
                      ],
                    ),
                  ),
                  Positioned(
                    top: mapHeight - 28,
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: TripSheet(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _Steps(phase: phase),
                          const SizedBox(height: 16),
                          Expanded(
                            child: AnimatedSwitcher(
                              duration: const Duration(milliseconds: 400),
                              switchInCurve: Curves.easeOutCubic,
                              transitionBuilder: (child, a) => FadeTransition(
                                opacity: a,
                                child: SlideTransition(
                                  position: Tween(
                                    begin: const Offset(0, 0.06),
                                    end: Offset.zero,
                                  ).animate(a),
                                  child: child,
                                ),
                              ),
                              child: KeyedSubtree(
                                key: ValueKey(phase),
                                child: _content(context, trip),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  String _eta(TripController trip) => switch (trip.phase) {
    // Délai annoncé par le transporteur choisi dans son offre.
    TripPhase.searching ||
    TripPhase.enRoute => 'Arrive dans ${trip.pickupMinutes} min',
    TripPhase.booked => 'Prévu ${formatWhen(trip.scheduledAt!)}',
    TripPhase.loading =>
      '${trip.carrier?.shortName ?? 'Le chauffeur'} est arrivé',
    TripPhase.paying => 'Paiement en cours',
    TripPhase.delivering =>
      'Livraison dans ${trip.destination.minutesLabel.replaceAll('~', '')}',
    TripPhase.delivered => 'Livré',
  };

  Widget _content(BuildContext context, TripController trip) {
    final carrier = trip.carrier;
    final name = carrier?.shortName ?? 'Le chauffeur';
    return switch (trip.phase) {
      TripPhase.searching || TripPhase.booked || TripPhase.enRoute => ListView(
        padding: EdgeInsets.zero,
        children: [
          _Title('$name arrive au chargement'),
          const SizedBox(height: 14),
          if (carrier != null) _CarrierRow(carrier: carrier),
          const SizedBox(height: 14),
          const _Hint(
            'Préparez la marchandise. Vous paierez une fois qu\'elle sera '
            'chargée dans le camion.',
          ),
          _Photos(trip.photos),
        ],
      ),
      TripPhase.loading => _Payment(trip: trip),
      TripPhase.paying => Column(
        children: [
          const SizedBox(height: 8),
          const SizedBox.square(
            dimension: 56,
            child: CircularProgressIndicator(
              strokeWidth: 5,
              color: CorsoColors.orange,
              backgroundColor: CorsoColors.orangeSoft,
            ),
          ),
          const SizedBox(height: 12),
          Semantics(
            liveRegion: true,
            child: Text(
              'Confirmez sur votre téléphone',
              textAlign: TextAlign.center,
              style: CorsoFonts.saira(size: 22, color: CorsoColors.navy),
            ),
          ),
          const SizedBox(height: 8),
          _Hint(trip.operator.hint, center: true),
        ],
      ),
      TripPhase.delivering => ListView(
        padding: EdgeInsets.zero,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: CorsoColors.successSoft,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.verified_user_outlined,
                  size: 20,
                  color: CorsoColors.success,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '${formatFcfa(trip.price)} payés, sécurisés par CORSO',
                    style: CorsoFonts.manrope(
                      size: 14,
                      weight: FontWeight.w700,
                      color: CorsoColors.successText,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          _Title('En route vers ${trip.destination.name}'),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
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
                        'Code de livraison',
                        style: CorsoFonts.manrope(
                          size: 12,
                          color: CorsoColors.asphalt,
                        ),
                      ),
                      Text(
                        'À donner à l\'arrivée',
                        style: CorsoFonts.manrope(
                          size: 13,
                          color: CorsoColors.asphalt,
                        ),
                      ),
                    ],
                  ),
                ),
                DeliveryCodeText(trip.deliveryCode, size: 24),
              ],
            ),
          ),
          const SizedBox(height: 14),
          OutlineAction(
            icon: Icons.share_outlined,
            label: 'Partager le suivi avec le destinataire',
            onTap: () => showNotYet(context, 'Le partage du suivi'),
          ),
          _Photos(trip.photos),
        ],
      ),
      TripPhase.delivered => _Delivered(trip: trip),
    };
  }
}

/// « Votre marchandise » : les photos ajoutées dans Votre demande.
class _Photos extends StatelessWidget {
  const _Photos(this.photos);

  final List<Uint8List> photos;

  @override
  Widget build(BuildContext context) {
    if (photos.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(
              'Votre marchandise',
              style: CorsoFonts.manrope(
                size: 17,
                weight: FontWeight.w800,
                color: CorsoColors.navy,
              ),
            ),
          ),
          const SizedBox(height: 10),
          GoodsPhotoStrip(photos: photos),
        ],
      ),
    );
  }
}

class _Title extends StatelessWidget {
  const _Title(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Text(
        text,
        style: CorsoFonts.saira(
          size: 24,
          color: CorsoColors.navy,
          height: 1.15,
        ),
      ),
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint(this.text, {this.center = false});

  final String text;
  final bool center;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      textAlign: center ? TextAlign.center : TextAlign.start,
      style: CorsoFonts.manrope(
        size: 14,
        color: CorsoColors.asphalt,
        height: 1.5,
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({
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
        boxShadow: [
          BoxShadow(
            color: CorsoColors.navy.withValues(alpha: 0.15),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: IconButton(
        onPressed: onTap,
        tooltip: label,
        style: IconButton.styleFrom(
          backgroundColor: Colors.white,
          foregroundColor: CorsoColors.navy,
          minimumSize: const Size.square(48),
        ),
        icon: Icon(icon, size: 22),
      ),
    );
  }
}

/// Les 4 étapes : Arrivée, Paiement, Livraison, Livré.
class _Steps extends StatelessWidget {
  const _Steps({required this.phase});

  final TripPhase phase;

  static const _names = ['Arrivée', 'Paiement', 'Livraison', 'Livré'];

  @override
  Widget build(BuildContext context) {
    final current = switch (phase) {
      TripPhase.searching || TripPhase.booked || TripPhase.enRoute => 0,
      TripPhase.loading || TripPhase.paying => 1,
      TripPhase.delivering => 2,
      TripPhase.delivered => 3,
    };
    return Semantics(
      label: 'Étape ${current + 1} sur 4 : ${_names[current]}',
      excludeSemantics: true,
      child: Row(
        children: [
          for (var i = 0; i < _names.length; i++) ...[
            if (i > 0) const SizedBox(width: 6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 300),
                    height: 5,
                    decoration: BoxDecoration(
                      color: i < current
                          ? CorsoColors.navy
                          : i == current
                          ? CorsoColors.orange
                          : CorsoColors.border,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _names[i],
                    style: CorsoFonts.manrope(
                      size: 12,
                      weight: i == current ? FontWeight.w800 : FontWeight.w600,
                      color: i <= current
                          ? CorsoColors.navy
                          : const Color(0xFF8A8986),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _CarrierRow extends StatelessWidget {
  const _CarrierRow({required this.carrier});

  final CarrierInfo carrier;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: CorsoColors.background,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          CarrierAvatar(carrier: carrier, size: 44),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  carrier.name,
                  style: CorsoFonts.manrope(
                    size: 15,
                    weight: FontWeight.w700,
                    color: CorsoColors.navy,
                  ),
                ),
                Text(
                  [carrier.vehicle, ?carrier.plate].join(' · '),
                  style: CorsoFonts.manrope(
                    size: 13,
                    color: CorsoColors.asphalt,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: () => showNotYet(context, 'L\'appel au chauffeur'),
            tooltip: 'Appeler ${carrier.shortName}',
            style: IconButton.styleFrom(
              backgroundColor: CorsoColors.orangeSoft,
              foregroundColor: CorsoColors.orangeDark,
              minimumSize: const Size.square(44),
            ),
            icon: const Icon(Icons.call_outlined, size: 20),
          ),
        ],
      ),
    );
  }
}

class _Payment extends StatelessWidget {
  const _Payment({required this.trip});

  final TripController trip;

  @override
  Widget build(BuildContext context) {
    final name = trip.carrier?.shortName ?? 'le chauffeur';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              const _Title('Marchandise chargée ?'),
              const SizedBox(height: 8),
              _Hint(
                'Payez maintenant. CORSO garde l\'argent et ne le verse à '
                '$name qu\'après la livraison.',
              ),
              const SizedBox(height: 14),
              Text(
                'Payer avec',
                style: CorsoFonts.manrope(
                  size: 14,
                  weight: FontWeight.w700,
                  color: CorsoColors.navy,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  for (final op in MobileMoney.values) ...[
                    if (op != MobileMoney.values.first)
                      const SizedBox(width: 8),
                    Expanded(
                      child: _OperatorTile(
                        operator: op,
                        selected: op == trip.operator,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          trip.operator = op;
                        },
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: CorsoColors.orange.withValues(alpha: 0.3),
                blurRadius: 22,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: FilledButton(
            key: const Key('pay-button'),
            onPressed: trip.pay,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
              padding: const EdgeInsets.symmetric(horizontal: 20),
            ),
            child: Row(
              children: [
                const Expanded(child: Text('Payer')),
                Text(
                  formatFcfa(trip.price),
                  style: CorsoFonts.saira(size: 20, color: CorsoColors.navy),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _OperatorTile extends StatelessWidget {
  const _OperatorTile({
    required this.operator,
    required this.selected,
    required this.onTap,
  });

  final MobileMoney operator;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: operator.label,
      excludeSemantics: true,
      child: GestureDetector(
        key: Key('operator-${operator.name}'),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          height: 76,
          decoration: BoxDecoration(
            color: selected ? CorsoColors.orangeSoft : Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? CorsoColors.orange : CorsoColors.border,
              width: 2,
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedScale(
                scale: selected ? 1.08 : 1,
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutBack,
                child: Container(
                  width: 36,
                  height: 36,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: operator.color,
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    operator.short,
                    style: CorsoFonts.manrope(
                      size: 11,
                      weight: FontWeight.w800,
                      color: operator.onColor,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                operator.label,
                style: CorsoFonts.manrope(
                  size: 12,
                  weight: FontWeight.w700,
                  color: CorsoColors.navy,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Delivered extends StatelessWidget {
  const _Delivered({required this.trip});

  final TripController trip;

  @override
  Widget build(BuildContext context) {
    final at = trip.deliveredAt ?? DateTime.now();
    final time =
        '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}';
    final name = trip.carrier?.shortName ?? 'le chauffeur';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 4),
        Center(
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0.4, end: 1),
            duration: const Duration(milliseconds: 500),
            curve: Curves.elasticOut,
            builder: (context, s, child) =>
                Transform.scale(scale: s, child: child),
            child: Container(
              width: 72,
              height: 72,
              decoration: const BoxDecoration(
                color: CorsoColors.orange,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.check_rounded,
                size: 40,
                color: CorsoColors.navy,
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        _TitleCentered('Livré à $time'),
        const SizedBox(height: 6),
        _Hint(
          'Le destinataire a donné le code. $name reçoit son paiement.',
          center: true,
        ),
        const Spacer(),
        FilledButton(
          onPressed: () => context.push('/notation'),
          child: Text('Noter $name'),
        ),
        const SizedBox(height: 4),
        TextButton(
          onPressed: () => context.go('/accueil'),
          child: const Text('Retour à l\'accueil'),
        ),
      ],
    );
  }
}

class _TitleCentered extends StatelessWidget {
  const _TitleCentered(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: CorsoFonts.saira(size: 26, color: CorsoColors.navy),
      ),
    );
  }
}
