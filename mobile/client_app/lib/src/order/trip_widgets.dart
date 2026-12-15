import 'package:corso_core/corso_core.dart';
import 'package:flutter/material.dart';

import 'trip.dart';

/// Éléments communs aux écrans Recherche et Suivi.

void showNotYet(BuildContext context, String what) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text('$what arrive à la prochaine étape.'),
        behavior: SnackBarBehavior.floating,
        backgroundColor: CorsoColors.navy,
      ),
    );
}

class CarrierAvatar extends StatelessWidget {
  const CarrierAvatar({
    super.key,
    required this.carrier,
    this.size = 56,
    this.verified = false,
  });

  final CarrierInfo carrier;
  final double size;
  final bool verified;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: size,
            height: size,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: CorsoColors.navy,
              shape: BoxShape.circle,
            ),
            child: Text(
              carrier.initials,
              style: CorsoFonts.saira(size: size * 0.36, color: Colors.white),
            ),
          ),
          if (verified)
            Positioned(
              right: -2,
              bottom: -2,
              child: Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: CorsoColors.success,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2),
                ),
                child: const Icon(
                  Icons.check_rounded,
                  size: 12,
                  color: Colors.white,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// « 4 7 2 9 » en grand, orange foncé.
class DeliveryCodeText extends StatelessWidget {
  const DeliveryCodeText(this.code, {super.key, this.size = 22});

  final String code;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Code de livraison ${code.split('').join(' ')}',
      excludeSemantics: true,
      child: Text(
        code,
        style: CorsoFonts.saira(
          size: size,
          color: CorsoColors.orangeDark,
          letterSpacing: size * 0.3,
        ),
      ),
    );
  }
}

/// Bulle bleu nuit au-dessus de la carte (« Arrive dans 8 min »).
class MapPill extends StatelessWidget {
  const MapPill({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
      decoration: BoxDecoration(
        color: CorsoColors.navy,
        borderRadius: BorderRadius.circular(999),
        boxShadow: [
          BoxShadow(
            color: CorsoColors.navy.withValues(alpha: 0.3),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: DefaultTextStyle(
        style: CorsoFonts.manrope(
          size: 15,
          weight: FontWeight.w800,
          color: Colors.white,
        ),
        child: child,
      ),
    );
  }
}

/// Panneau blanc à coins arrondis qui recouvre le bas de la carte.
class TripSheet extends StatelessWidget {
  const TripSheet({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        boxShadow: [
          BoxShadow(
            color: CorsoColors.navy.withValues(alpha: 0.08),
            blurRadius: 24,
            offset: const Offset(0, -8),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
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
              Expanded(child: child),
            ],
          ),
        ),
      ),
    );
  }
}

class SoftAction extends StatelessWidget {
  const SoftAction({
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
    return Material(
      color: CorsoColors.orangeSoft,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: SizedBox(
          height: 52,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 20, color: CorsoColors.orangeDark),
              const SizedBox(width: 8),
              Text(
                label,
                style: CorsoFonts.manrope(
                  size: 15,
                  weight: FontWeight.w800,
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

class OutlineAction extends StatelessWidget {
  const OutlineAction({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
  });

  final String label;
  final IconData? icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        foregroundColor: CorsoColors.navy,
        side: const BorderSide(color: CorsoColors.border, width: 2),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: CorsoFonts.manrope(size: 15, weight: FontWeight.w700),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 20, color: CorsoColors.orangeDark),
            const SizedBox(width: 8),
          ],
          Flexible(child: Text(label, textAlign: TextAlign.center)),
        ],
      ),
    );
  }
}
