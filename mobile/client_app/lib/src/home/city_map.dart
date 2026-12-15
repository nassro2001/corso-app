import 'dart:math' as math;

import 'package:corso_core/corso_core.dart';
import 'package:flutter/material.dart';

/// Carte stylisée du quartier (en attendant la vraie carte) : routes,
/// lagune, camions autour et position du client qui pulse.
class CityMap extends StatefulWidget {
  const CityMap({super.key});

  @override
  State<CityMap> createState() => _CityMapState();
}

class _CityMapState extends State<CityMap> with SingleTickerProviderStateMixin {
  late final _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _pulse.value = 0.5;
    } else if (!_pulse.isAnimating) {
      _pulse.repeat();
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: _pulse,
          builder: (context, _) => CustomPaint(
            painter: _MapPainter(_pulse.value),
            size: Size.infinite,
          ),
        ),
      ),
    );
  }
}

class _MapPainter extends CustomPainter {
  _MapPainter(this.pulse);

  final double pulse;

  @override
  void paint(Canvas canvas, Size size) {
    // Dessin conçu sur 390 × 330, étiré en largeur.
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFFEDEBE6),
    );
    canvas.save();
    canvas.scale(size.width / 390, size.height / 330);

    final water = Path()
      ..moveTo(0, 250)
      ..cubicTo(80, 230, 120, 260, 200, 240)
      ..cubicTo(280, 220, 330, 200, 390, 215)
      ..lineTo(390, 330)
      ..lineTo(0, 330)
      ..close();
    canvas.drawPath(water, Paint()..color = const Color(0xFFCFE3EE));

    Paint road(double w) => Paint()
      ..color = Colors.white
      ..strokeWidth = w
      ..style = PaintingStyle.stroke;
    canvas.drawLine(const Offset(-20, 90), const Offset(410, 150), road(14));
    canvas.drawLine(const Offset(120, -10), const Offset(170, 340), road(12));
    canvas.drawPath(
      Path()
        ..moveTo(-10, 190)
        ..cubicTo(100, 170, 220, 210, 400, 160),
      road(10),
    );
    canvas.drawLine(const Offset(280, -10), const Offset(250, 230), road(9));
    canvas.drawLine(const Offset(30, 20), const Offset(60, 200), road(6));
    canvas.drawLine(const Offset(190, 40), const Offset(360, 60), road(6));

    void block(double x, double y, double w, double h, Color c) =>
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x, y, w, h),
            const Radius.circular(6),
          ),
          Paint()..color = c,
        );
    const building = Color(0xFFE3E0D9);
    block(185, 70, 52, 38, building);
    block(300, 80, 60, 46, building);
    block(40, 110, 60, 44, const Color(0xFFDCE8D5));
    block(62, 215, 46, 20, building);

    // Camions disponibles autour.
    for (final p in const [
      Offset(92, 76),
      Offset(320, 196),
      Offset(205, 222),
    ]) {
      _truck(canvas, p);
    }

    // Position du client : halo qui pulse.
    const me = Offset(212, 150);
    final wave = Curves.easeOut.transform(pulse);
    canvas.drawCircle(
      me,
      14 + 30 * wave,
      Paint()..color = CorsoColors.orange.withValues(alpha: 0.28 * (1 - wave)),
    );
    canvas.drawCircle(
      me,
      34 * 0.5 + 6,
      Paint()..color = CorsoColors.orange.withValues(alpha: 0.16),
    );
    canvas.drawCircle(me, 12, Paint()..color = Colors.white);
    canvas.drawCircle(me, 8, Paint()..color = CorsoColors.orange);
    canvas.restore();
  }

  void _truck(Canvas canvas, Offset c) {
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(-math.pi / 40);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-15, -10, 30, 20),
        const Radius.circular(6),
      ),
      Paint()..color = CorsoColors.navy,
    );
    final white = Paint()..color = Colors.white;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-9, -5, 12, 9),
        const Radius.circular(1.5),
      ),
      white,
    );
    canvas.drawPath(
      Path()
        ..moveTo(3, -3)
        ..lineTo(7.5, -3)
        ..lineTo(10, 1)
        ..lineTo(10, 4)
        ..lineTo(3, 4)
        ..close(),
      white,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_MapPainter old) => old.pulse != pulse;
}
