import 'package:corso_core/corso_core.dart';
import 'package:flutter/material.dart';

/// Carte stylisée de la course (en attendant la vraie carte) : itinéraire
/// orange qui se remplit, camion qui avance, cercles de recherche.
class TripMap extends StatelessWidget {
  const TripMap({
    super.key,
    this.pulse,
    this.showRoute = true,
    this.routeProgress = 0,
    this.truckAt,
    this.centerOnPickup = false,
    this.topInset = 0,
  });

  /// 0 → 1 en boucle pendant la recherche ; `null` sinon.
  final double? pulse;
  final bool showRoute;

  /// Part de l'itinéraire déjà parcourue (0 → 1).
  final double routeProgress;

  /// Position du camion le long de l'itinéraire, `null` : pas de camion.
  final double? truckAt;

  /// Centre la vue sur le point de chargement (écran de recherche).
  final bool centerOnPickup;

  /// Décale le dessin vers le bas (place laissée aux boutons du haut).
  final double topInset;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size.infinite,
          painter: _TripMapPainter(
            pulse,
            showRoute,
            routeProgress,
            truckAt,
            centerOnPickup,
            topInset,
          ),
        ),
      ),
    );
  }
}

/// Itinéraire de la maquette (repère 390 × 360) : départ Zone 4, arrivée
/// en bas à droite.
Path tripRoute() => Path()
  ..moveTo(90, 118)
  ..cubicTo(150, 130, 160, 170, 220, 196)
  ..cubicTo(280, 222, 300, 230, 330, 300);

class _TripMapPainter extends CustomPainter {
  _TripMapPainter(
    this.pulse,
    this.showRoute,
    this.progress,
    this.truckAt,
    this.centerOnPickup,
    this.topInset,
  );

  final double? pulse;
  final bool showRoute;
  final double progress;
  final double? truckAt;
  final bool centerOnPickup;

  /// Décale le dessin vers le bas (place laissée aux boutons du haut).
  final double topInset;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFFEDEBE6),
    );
    canvas.save();
    // Couvre toute la zone en gardant les proportions.
    final scale = size.width / 390 > size.height / 360
        ? size.width / 390
        : size.height / 360;
    if (centerOnPickup) {
      // Point de chargement (90, 118) au centre de la zone visible.
      canvas.translate(
        size.width / 2 - 90 * scale,
        size.height * 0.42 - 118 * scale,
      );
    } else {
      canvas.translate((size.width - 390 * scale) / 2, topInset);
    }
    canvas.scale(scale);

    canvas.drawPath(
      Path()
        ..moveTo(0, 270)
        ..cubicTo(80, 250, 140, 285, 220, 262)
        ..cubicTo(300, 240, 340, 232, 390, 242)
        ..lineTo(390, 400)
        ..lineTo(0, 400)
        ..close(),
      Paint()..color = const Color(0xFFCFE3EE),
    );
    Paint road(double w) => Paint()
      ..color = Colors.white
      ..strokeWidth = w
      ..style = PaintingStyle.stroke;
    canvas.drawLine(const Offset(-20, 100), const Offset(410, 150), road(14));
    canvas.drawLine(const Offset(130, -10), const Offset(170, 370), road(12));
    canvas.drawPath(
      Path()
        ..moveTo(-10, 205)
        ..cubicTo(100, 185, 240, 225, 400, 175),
      road(10),
    );
    canvas.drawLine(const Offset(300, -10), const Offset(270, 260), road(9));
    for (final (r, c) in const [
      (Rect.fromLTWH(200, 62, 56, 40), Color(0xFFE3E0D9)),
      (Rect.fromLTWH(36, 128, 62, 44), Color(0xFFDCE8D5)),
      (Rect.fromLTWH(300, 170, 56, 40), Color(0xFFE3E0D9)),
    ]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(r, const Radius.circular(6)),
        Paint()..color = c,
      );
    }

    const origin = Offset(90, 118);
    final route = tripRoute();
    final metric = route.computeMetrics().first;

    if (showRoute) {
      final stroke = Paint()
        ..color = CorsoColors.orange.withValues(alpha: 0.35)
        ..strokeWidth = 6
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;
      canvas.drawPath(route, stroke);
      if (progress > 0) {
        canvas.drawPath(
          metric.extractPath(0, metric.length * progress),
          stroke..color = CorsoColors.orange,
        );
      }
      // Arrivée.
      final pin = Path()
        ..moveTo(330, 313)
        ..cubicTo(330, 313, 317.5, 302, 317.5, 292.5)
        ..arcToPoint(
          const Offset(342.5, 292.5),
          radius: const Radius.circular(12.5),
        )
        ..cubicTo(342.5, 302, 330, 313, 330, 313)
        ..close();
      canvas.drawPath(pin, Paint()..color = CorsoColors.navy);
      canvas.drawCircle(
        const Offset(330, 292.5),
        4.5,
        Paint()..color = Colors.white,
      );
    }

    // Point de chargement.
    if (pulse != null) {
      for (final shift in const [0.0, 0.5]) {
        final p = (pulse! + shift) % 1;
        canvas.drawCircle(
          origin,
          45 + 85 * p,
          Paint()..color = CorsoColors.orange.withValues(alpha: 0.5 * (1 - p)),
        );
      }
      canvas.drawCircle(origin, 18, Paint()..color = Colors.white);
      canvas.drawCircle(origin, 8, Paint()..color = CorsoColors.orange);
    } else {
      canvas.drawCircle(origin, 9, Paint()..color = Colors.white);
      canvas.drawCircle(
        origin,
        9,
        Paint()
          ..color = CorsoColors.orange
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5,
      );
    }

    if (truckAt != null) {
      final t = truckAt!.clamp(-0.4, 1.0);
      final Offset at;
      if (t >= 0) {
        at = metric.getTangentForOffset(metric.length * t)!.position;
      } else {
        // Avant le chargement : le camion arrive par la grande rue verticale.
        at = Offset.lerp(origin, const Offset(148, 250), -t / 0.4)!;
      }
      _truck(canvas, at);
    }
    canvas.restore();
  }

  void _truck(Canvas canvas, Offset c) {
    final rect = Rect.fromCenter(
      center: c - const Offset(0, 22),
      width: 44,
      height: 34,
    );
    canvas.drawShadow(
      Path()
        ..addRRect(RRect.fromRectAndRadius(rect, const Radius.circular(10))),
      CorsoColors.navy,
      6,
      false,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(10)),
      Paint()..color = CorsoColors.navy,
    );
    final o = rect.topLeft + const Offset(8, 9);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(o.dx, o.dy, 17, 10),
        const Radius.circular(1.6),
      ),
      Paint()..color = Colors.white,
    );
    canvas.drawPath(
      Path()
        ..moveTo(o.dx + 18, o.dy + 2.5)
        ..lineTo(o.dx + 22.5, o.dy + 2.5)
        ..lineTo(o.dx + 26, o.dy + 7)
        ..lineTo(o.dx + 26, o.dy + 10)
        ..lineTo(o.dx + 18, o.dy + 10)
        ..close(),
      Paint()..color = CorsoColors.orange,
    );
    for (final dx in const [5.0, 22.0]) {
      canvas.drawCircle(
        o + Offset(dx, 12),
        2.2,
        Paint()..color = CorsoColors.orange,
      );
    }
  }

  @override
  bool shouldRepaint(_TripMapPainter old) =>
      old.pulse != pulse ||
      old.topInset != topInset ||
      old.progress != progress ||
      old.truckAt != truckAt ||
      old.showRoute != showRoute ||
      old.centerOnPickup != centerOnPickup;
}
