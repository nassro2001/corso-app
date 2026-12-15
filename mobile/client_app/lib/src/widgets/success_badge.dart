import 'dart:math' as math;

import 'package:corso_core/corso_core.dart';
import 'package:flutter/material.dart';

/// Cercle orange qui se trace, coche qui se dessine, puis deux ondes.
class SuccessBadge extends StatefulWidget {
  const SuccessBadge({super.key, this.label = 'Compte créé'});

  /// Annoncé par les lecteurs d'écran.
  final String label;

  @override
  State<SuccessBadge> createState() => _SuccessBadgeState();
}

class _SuccessBadgeState extends State<SuccessBadge>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
    } else if (!_controller.isAnimating && _controller.value == 0) {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: widget.label,
      child: SizedBox.square(
        dimension: 160,
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) =>
              CustomPaint(painter: _SuccessPainter(_controller.value)),
        ),
      ),
    );
  }
}

class _SuccessPainter extends CustomPainter {
  _SuccessPainter(this.t);

  final double t;

  double _phase(double start, double end, [Curve curve = Curves.easeOut]) =>
      curve.transform(((t - start) / (end - start)).clamp(0.0, 1.0));

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    const r = 44.0;

    // Ondes qui s'élargissent et s'effacent.
    for (final start in const [0.45, 0.6]) {
      final p = _phase(start, start + 0.4);
      if (p > 0 && p < 1) {
        canvas.drawCircle(
          c,
          r + 32 * p,
          Paint()
            ..color = CorsoColors.orange.withValues(alpha: 0.35 * (1 - p))
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3,
        );
      }
    }

    // Disque qui grossit avec un léger rebond.
    final fill = _phase(0.2, 0.5, Curves.easeOutBack);
    if (fill > 0) {
      canvas.drawCircle(c, r * fill, Paint()..color = CorsoColors.orange);
    }

    // Cercle tracé autour.
    final ring = _phase(0, 0.35);
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: r + 10),
      -math.pi / 2,
      2 * math.pi * ring,
      false,
      Paint()
        ..color = CorsoColors.orangeLine
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round,
    );

    // Coche dessinée trait par trait.
    final check = _phase(0.45, 0.75);
    if (check > 0) {
      final path = Path()
        ..moveTo(c.dx - 18, c.dy + 1)
        ..lineTo(c.dx - 5, c.dy + 14)
        ..lineTo(c.dx + 20, c.dy - 12);
      final metric = path.computeMetrics().first;
      canvas.drawPath(
        metric.extractPath(0, metric.length * check),
        Paint()
          ..color = CorsoColors.navy
          ..style = PaintingStyle.stroke
          ..strokeWidth = 7
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }
  }

  @override
  bool shouldRepaint(_SuccessPainter old) => old.t != t;
}
