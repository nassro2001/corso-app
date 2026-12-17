import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../corso_theme.dart';

/// Marque CORSO : le « C » bleu nuit, le camion et les traits de vitesse.
///
/// Dessinée en vectoriel (repère 120 × 120 du canevas) pour rester nette à
/// toutes les tailles sans image à charger.
class CorsoMark extends StatelessWidget {
  const CorsoMark({
    super.key,
    this.size = 40,
    this.withTile = true,
    this.withRoadHighlight = false,
  });

  final double size;

  /// Carré orange arrondi derrière la marque (icône d'appli).
  final bool withTile;

  /// Portion claire de la route, utilisée sur fond orange.
  final bool withRoadHighlight;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'CORSO',
      image: true,
      child: SizedBox.square(
        dimension: size,
        child: CustomPaint(
          painter: CorsoMarkPainter(
            withTile: withTile,
            withRoadHighlight: withRoadHighlight,
          ),
        ),
      ),
    );
  }
}

/// Dessin de la marque, réutilisé pour générer les icônes de l'appli.
class CorsoMarkPainter extends CustomPainter {
  CorsoMarkPainter({required this.withTile, required this.withRoadHighlight});

  final bool withTile;
  final bool withRoadHighlight;

  static double _deg(double d) => d * math.pi / 180;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 120, size.height / 120);
    final white = Paint()..color = Colors.white;
    // Sur la tuile orange : bleu nuit fixe, en clair comme en sombre.
    final navy = Paint()..color = CorsoColors.ink;

    if (withTile) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(0, 0, 120, 120),
          const Radius.circular(28),
        ),
        Paint()..color = CorsoColors.orange,
      );
    }

    // Le « C » : arc de 118 sur une circonférence de 2π·34.
    final ring = Rect.fromCircle(center: const Offset(62, 60), radius: 34);
    canvas.drawArc(
      ring,
      _deg(155),
      118 / 34,
      false,
      Paint()
        ..color = CorsoColors.ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 15,
    );
    if (withRoadHighlight) {
      canvas.drawArc(
        ring,
        _deg(-10),
        48 / 34,
        false,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.55)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 15,
      );
    }

    // Camion.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(48, 49, 27, 17),
        const Radius.circular(2.5),
      ),
      white,
    );
    final cab = Path()
      ..moveTo(76, 53)
      ..lineTo(84.5, 53)
      ..quadraticBezierTo(87.4, 53, 88.1, 55.2)
      ..lineTo(91.3, 61.4)
      ..quadraticBezierTo(91.8, 62.4, 91.8, 63.3)
      ..lineTo(91.8, 66)
      ..lineTo(76, 66)
      ..close();
    canvas.drawPath(cab, white);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(80, 55.5, 5.5, 4),
        const Radius.circular(1),
      ),
      navy,
    );
    for (final x in const [55.0, 84.0]) {
      canvas.drawCircle(Offset(x, 68.5), 3.6, navy);
      canvas.drawCircle(
        Offset(x, 68.5),
        3.6,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );
    }

    // Traits de vitesse.
    final speed = Paint()
      ..color = Colors.white
      ..strokeWidth = 3.4
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(const Offset(24, 52), const Offset(42, 52), speed);
    canvas.drawLine(const Offset(18, 58.5), const Offset(42, 58.5), speed);
    canvas.drawLine(const Offset(26, 65), const Offset(42, 65), speed);
  }

  @override
  bool shouldRepaint(CorsoMarkPainter old) =>
      old.withTile != withTile || old.withRoadHighlight != withRoadHighlight;
}

/// Le mot CORSO en Saira italique, « SO » mis en valeur.
class CorsoWordmark extends StatelessWidget {
  const CorsoWordmark({
    super.key,
    this.size = 26,
    this.color,
    this.accent = CorsoColors.orange,
  });

  final double size;

  /// Par défaut, la couleur du texte du mode affiché.
  final Color? color;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final style = CorsoFonts.sairaItalic(
      size: size,
      color: color ?? CorsoColors.navy,
      letterSpacing: size * 0.02,
    );
    return Text.rich(
      TextSpan(
        text: 'COR',
        style: style,
        children: [
          TextSpan(
            text: 'SO',
            style: style.copyWith(color: accent),
          ),
        ],
      ),
      semanticsLabel: 'CORSO',
    );
  }
}

/// Marque + mot, en ligne (en-têtes d'écran).
class CorsoLogo extends StatelessWidget {
  const CorsoLogo({
    super.key,
    this.markSize = 36,
    this.textSize = 26,
    this.withTile = true,
    this.withRoadHighlight = false,
    this.textColor,
    this.accent = CorsoColors.orange,
    this.markKey,
    this.showMark = true,
  });

  final double markSize;
  final double textSize;
  final bool withTile;
  final bool withRoadHighlight;
  final Color? textColor;
  final Color accent;

  /// Permet de mesurer la position de la marque (animation de lancement).
  final Key? markKey;

  /// Masque la marque sans changer la mise en page.
  final bool showMark;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ExcludeSemantics(
            child: Opacity(
              key: markKey,
              opacity: showMark ? 1 : 0,
              child: CorsoMark(
                size: markSize,
                withTile: withTile,
                withRoadHighlight: withRoadHighlight,
              ),
            ),
          ),
          const SizedBox(width: 10),
          CorsoWordmark(size: textSize, color: textColor, accent: accent),
        ],
      ),
    );
  }
}
