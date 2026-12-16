import 'package:corso_core/corso_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../widgets/fill_scroll_view.dart';

/// Écran 1 : Bienvenue (première ouverture).
class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({
    super.key,
    this.headerKey,
    this.markKey,
    this.showMark = true,
  });

  /// Utilisés par l'animation de lancement pour mesurer le bandeau et le logo.
  final Key? headerKey;
  final Key? markKey;
  final bool showMark;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: CorsoColors.isDark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: CorsoColors.background,
        body: FillScrollView(
          children: [
            _Header(key: headerKey, markKey: markKey, showMark: showMark),
            Expanded(
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text.rich(
                        TextSpan(
                          text: 'Un camion pour vos marchandises, ',
                          children: [
                            TextSpan(
                              text: 'en 2 minutes.',
                              style: TextStyle(color: CorsoColors.orangeDark),
                            ),
                          ],
                        ),
                        style: text.headlineMedium,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Partout en Côte d\'Ivoire, au prix annoncé, '
                        'avec le suivi en direct.',
                        style: text.bodyLarge,
                      ),
                      const SizedBox(height: 16),
                      const _Perk('Prix connu avant de commander'),
                      const SizedBox(height: 10),
                      const _Perk('Transporteurs vérifiés par CORSO'),
                      const SizedBox(height: 10),
                      const _Perk('Paiement par Mobile Money'),
                      const Spacer(),
                      const SizedBox(height: 24),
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
                          onPressed: () => context.push('/connexion'),
                          child: const Text('Commencer'),
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: () =>
                            context.push('/connexion?compte=existant'),
                        child: const Text('J\'ai déjà un compte'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({super.key, this.markKey, this.showMark = true});

  final Key? markKey;
  final bool showMark;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(32)),
      child: ColoredBox(
        color: CorsoColors.orange,
        child: Stack(
          children: [
            // Anneau décoratif en haut à droite.
            Positioned(
              right: -170,
              top: -70,
              child: Container(
                width: 360,
                height: 360,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.1),
                    width: 44,
                  ),
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(24, top + 24, 24, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CorsoLogo(
                    markSize: 40,
                    withTile: false,
                    withRoadHighlight: true,
                    textColor: CorsoColors.ink,
                    accent: Colors.white,
                    markKey: markKey,
                    showMark: showMark,
                  ),
                  const SizedBox(height: 24),
                  const _ExampleTrip(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Une course d'exemple : le client comprend le produit sans lire.
class _ExampleTrip extends StatelessWidget {
  const _ExampleTrip();

  @override
  Widget build(BuildContext context) {
    final small = CorsoFonts.manrope(size: 12, color: CorsoColors.asphalt);
    final place = CorsoFonts.manrope(
      size: 15,
      weight: FontWeight.w700,
      color: CorsoColors.navy,
    );
    return Semantics(
      label:
          'Exemple : de Zone 4 Marcory à Port-Bouët Vridi, 14,2 km, '
          'environ 45 minutes, camion 3,5 tonnes, 38 500 francs CFA',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: CorsoColors.surface,
          borderRadius: BorderRadius.circular(24),
          boxShadow: const [
            BoxShadow(
              color: Color(0x388C3800),
              blurRadius: 28,
              offset: Offset(0, 12),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const _Stop(origin: true),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Zone 4, Marcory', style: place),
                      Text('Chargement · 08:30', style: small),
                    ],
                  ),
                ),
              ],
            ),
            Container(
              margin: const EdgeInsets.only(left: 11, top: 4, bottom: 4),
              height: 14,
              alignment: Alignment.centerLeft,
              child: CustomPaint(
                size: const Size(2, 14),
                painter: _DashedLinePainter(),
              ),
            ),
            Row(
              children: [
                const _Stop(origin: false),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Port-Bouët, Vridi', style: place),
                      Text('Livraison · 14,2 km', style: small),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: CorsoColors.ink,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '~45 min',
                    style: CorsoFonts.manrope(
                      size: 12,
                      weight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: CorsoColors.orangeSoft,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Camion 3,5 t · bâché', style: small),
                        Text(
                          'Exemple de prix',
                          style: CorsoFonts.manrope(
                            size: 14,
                            weight: FontWeight.w700,
                            color: CorsoColors.navy,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Text.rich(
                    TextSpan(
                      text: '38 500 ',
                      children: [
                        TextSpan(
                          text: 'FCFA',
                          style: CorsoFonts.saira(
                            size: 13,
                            weight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    style: CorsoFonts.saira(size: 24, color: CorsoColors.navy),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Stop extends StatelessWidget {
  const _Stop({required this.origin});

  final bool origin;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 24,
      height: 24,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: origin ? CorsoColors.orangeSoft : CorsoColors.ink,
        shape: BoxShape.circle,
      ),
      child: Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(
          color: origin ? CorsoColors.orange : Colors.white,
          borderRadius: BorderRadius.circular(origin ? 4 : 2),
        ),
      ),
    );
  }
}

class _DashedLinePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = CorsoColors.border
      ..strokeWidth = 2;
    for (double y = 0; y < size.height; y += 6) {
      canvas.drawLine(Offset(1, y), Offset(1, y + 3), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _Perk extends StatelessWidget {
  const _Perk(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 22,
          height: 22,
          decoration: BoxDecoration(
            color: CorsoColors.orangeSoft,
            shape: BoxShape.circle,
          ),
          child: Icon(
            Icons.check_rounded,
            size: 15,
            color: CorsoColors.orangeDark,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            label,
            style: CorsoFonts.manrope(
              size: 15,
              weight: FontWeight.w700,
              color: CorsoColors.navy,
            ),
          ),
        ),
      ],
    );
  }
}
