import 'package:corso_core/corso_core.dart';
import 'package:flutter/material.dart';

/// Libellés courts et silhouettes des 6 véhicules du cadrage.
extension VehicleVisuals on VehicleCategory {
  String get shortName => switch (this) {
    VehicleCategory.tricycle => 'Tricycle',
    VehicleCategory.pickup => 'Pick-up',
    VehicleCategory.van => 'Fourgon',
    VehicleCategory.truck3_5t ||
    VehicleCategory.truck5t ||
    VehicleCategory.truck10t => 'Camion',
  };

  String get load => switch (this) {
    VehicleCategory.tricycle => '500 kg',
    VehicleCategory.pickup => '1 t',
    VehicleCategory.van => '1,5 t',
    VehicleCategory.truck3_5t => '3,5 t',
    VehicleCategory.truck5t => '5 t',
    VehicleCategory.truck10t => '10 t',
  };

  /// Nom complet, dans le résumé de la demande.
  String get quoteName => switch (this) {
    //   : espace insécable, « 1,5 t » ne se coupe pas en fin de ligne.
    VehicleCategory.tricycle => 'Tricycle · 500 kg',
    VehicleCategory.pickup => 'Pick-up · 1 t',
    VehicleCategory.van => 'Fourgonnette · 1,5 t',
    VehicleCategory.truck3_5t => 'Camion 3,5 t · bâché',
    VehicleCategory.truck5t => 'Camion 5 t',
    VehicleCategory.truck10t => 'Camion 10 t',
  };

  /// Pour quoi on le choisit, affiché quand il est sélectionné.
  String get useCase => switch (this) {
    VehicleCategory.tricycle => 'Petits colis, marché',
    VehicleCategory.pickup => 'Sacs, petits meubles',
    VehicleCategory.van => 'Colis, électroménager',
    VehicleCategory.truck3_5t => 'Déménagement, stock',
    VehicleCategory.truck5t => 'Marchandises en gros',
    VehicleCategory.truck10t => 'Matériaux, palettes',
  };
}

/// Silhouette du véhicule, dessinée dans un repère de 44 × 26.
class VehicleIcon extends StatelessWidget {
  const VehicleIcon({
    super.key,
    required this.category,
    required this.color,
    this.width = 44,
  });

  final VehicleCategory category;
  final Color color;
  final double width;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      height: width * 26 / 44,
      child: CustomPaint(painter: _VehiclePainter(category, color)),
    );
  }
}

class _VehiclePainter extends CustomPainter {
  _VehiclePainter(this.category, this.color);

  final VehicleCategory category;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 44);
    final body = Paint()..color = color;

    // (largeur de la caisse, hauteur, position de la cabine, roue arrière)
    final (boxW, boxH, wheelX) = switch (category) {
      VehicleCategory.tricycle => (14.0, 10.0, 0.0),
      VehicleCategory.pickup => (17.0, 8.0, 8.0),
      VehicleCategory.van => (20.0, 13.0, 8.0),
      VehicleCategory.truck3_5t => (24.0, 15.0, 8.0),
      VehicleCategory.truck5t => (27.0, 16.0, 8.0),
      VehicleCategory.truck10t => (30.0, 17.0, 10.0),
    };
    const ground = 20.0;
    final boxTop = ground - boxH;

    // Caisse.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(1, boxTop, boxW, boxH),
        const Radius.circular(2.5),
      ),
      body,
    );

    // Cabine.
    final cabX = boxW + 2;
    if (category == VehicleCategory.tricycle) {
      // Selle et guidon de tricycle.
      final frame = Paint()
        ..color = color
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(
        Offset(cabX, ground - 4),
        Offset(cabX + 9, ground - 4),
        frame,
      );
      canvas.drawLine(
        Offset(cabX + 9, ground - 4),
        Offset(cabX + 12, ground - 13),
        frame,
      );
      canvas.drawLine(
        Offset(cabX + 9, ground - 13),
        Offset(cabX + 15, ground - 13),
        frame,
      );
    } else {
      final cabH = (boxH + 2).clamp(11.0, 15.0);
      final cab = Path()
        ..moveTo(cabX, ground - cabH)
        ..lineTo(cabX + 6, ground - cabH)
        ..quadraticBezierTo(
          cabX + 7.6,
          ground - cabH,
          cabX + 8.4,
          ground - cabH + 1.4,
        )
        ..lineTo(cabX + 11.2, ground - 5.4)
        ..quadraticBezierTo(
          cabX + 11.6,
          ground - 4.6,
          cabX + 11.6,
          ground - 3.8,
        )
        ..lineTo(cabX + 11.6, ground)
        ..lineTo(cabX, ground)
        ..close();
      canvas.drawPath(cab, body);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(cabX + 2.5, ground - cabH + 2.2, 4.5, 3.6),
          const Radius.circular(0.8),
        ),
        Paint()..color = Colors.white,
      );
    }

    // Roues.
    final wheels = category == VehicleCategory.tricycle
        ? [5.0, 12.0, cabX + 13.0]
        : [
            7.0,
            if (category == VehicleCategory.truck10t) 14.0,
            boxW - wheelX + 20.0,
          ];
    for (final x in wheels) {
      final c = Offset(x, ground + 1.5);
      canvas.drawCircle(c, 3.2, Paint()..color = CorsoColors.navy);
      canvas.drawCircle(
        c,
        3.2,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4,
      );
    }
  }

  @override
  bool shouldRepaint(_VehiclePainter old) =>
      old.category != category || old.color != color;
}
