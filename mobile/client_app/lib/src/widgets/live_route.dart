import 'dart:math' as math;

import 'package:corso_core/corso_core.dart';
import 'package:flutter/material.dart';

import '../order/trip.dart';

/// Avancée d'une course en cours, de 0 (commandée) à 1 (livrée). L'étape
/// vue par l'appli ([phase]) prime sur celle du serveur.
double courseProgress(CourseState state, {TripPhase? phase}) {
  if (phase != null) {
    return switch (phase) {
      TripPhase.searching => 0.06,
      TripPhase.booked => 0.12,
      TripPhase.enRoute => 0.28,
      TripPhase.loading => 0.45,
      TripPhase.paying => 0.5,
      TripPhase.delivering => 0.72,
      TripPhase.delivered => 1,
    };
  }
  return switch (state) {
    CourseState.created || CourseState.searching => 0.06,
    CourseState.accepted => 0.15,
    CourseState.enRoute => 0.28,
    CourseState.arrivedAtPickup => 0.45,
    CourseState.loaded || CourseState.disputed => 0.72,
    _ => 1,
  };
}

/// Petite route animée d'une course en cours : la partie parcourue en
/// orange, le reste en pointillés qui défilent vers la livraison, et le
/// camion qui roule doucement en tête avec un halo qui respire.
///
/// Purement décoratif (l'étape est écrite à côté) : ignoré par le lecteur
/// d'écran. Immobile si l'animation est réduite sur le téléphone.
class LiveRoute extends StatefulWidget {
  const LiveRoute({super.key, required this.progress, this.height = 26});

  /// Entre 0 et 1 ; un changement glisse jusqu'à la nouvelle position.
  final double progress;
  final double height;

  @override
  State<LiveRoute> createState() => _LiveRouteState();
}

class _LiveRouteState extends State<LiveRoute>
    with SingleTickerProviderStateMixin {
  late final _loop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _loop.stop();
      _loop.value = 0;
    } else if (!_loop.isAnimating) {
      _loop.repeat();
    }
  }

  @override
  void dispose() {
    _loop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return ExcludeSemantics(
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: widget.progress.clamp(0.0, 1.0)),
        duration: still ? Duration.zero : const Duration(milliseconds: 900),
        curve: Curves.easeInOutCubic,
        builder: (context, progress, _) => SizedBox(
          height: widget.height,
          child: AnimatedBuilder(
            animation: _loop,
            builder: (context, _) => CustomPaint(
              size: Size.infinite,
              painter: _RoutePainter(
                progress: progress,
                t: _loop.value,
                done: CorsoColors.orange,
                rest: CorsoColors.asphalt.withValues(alpha: 0.45),
                truck: CorsoColors.orangeDark,
                halo: CorsoColors.orange,
                end: CorsoColors.navy,
              ),
              child: const SizedBox.expand(),
            ),
          ),
        ),
      ),
    );
  }
}

class _RoutePainter extends CustomPainter {
  _RoutePainter({
    required this.progress,
    required this.t,
    required this.done,
    required this.rest,
    required this.truck,
    required this.halo,
    required this.end,
  });

  final double progress;
  final double t;
  final Color done;
  final Color rest;
  final Color truck;
  final Color halo;
  final Color end;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    const pad = 6.0;
    final left = pad;
    final right = size.width - pad;
    final head = left + (right - left) * progress;

    // Reste du trajet : pointillés qui avancent vers la livraison.
    final dash = Paint()
      ..color = rest
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;
    const step = 9.0;
    final shift = t * step;
    for (var x = head + 10 + shift; x < right - 6; x += step) {
      canvas.drawLine(
        Offset(x, y),
        Offset(math.min(x + 3, right - 6), y),
        dash,
      );
    }

    // Partie parcourue.
    canvas.drawLine(
      Offset(left, y),
      Offset(head, y),
      Paint()
        ..color = done
        ..strokeWidth = 3.5
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(Offset(left, y), 4.5, Paint()..color = done);

    // Arrivée : anneau bleu nuit.
    canvas.drawCircle(
      Offset(right, y),
      4.5,
      Paint()
        ..color = end
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );

    // Halo qui respire autour du camion.
    final breath = (math.sin(t * 2 * math.pi) + 1) / 2; // 0..1
    canvas.drawCircle(
      Offset(head, y),
      9 + 4 * breath,
      Paint()..color = halo.withValues(alpha: 0.10 + 0.12 * (1 - breath)),
    );

    // Camion : léger roulis vertical.
    final bob = math.sin(t * 4 * math.pi) * 0.8;
    final icon = Icons.local_shipping_rounded;
    final tp = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(
          fontFamily: icon.fontFamily,
          package: icon.fontPackage,
          fontSize: 18,
          color: truck,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final dx = (head - tp.width / 2).clamp(0.0, size.width - tp.width);
    tp.paint(canvas, Offset(dx, y - tp.height / 2 + bob));
  }

  @override
  bool shouldRepaint(_RoutePainter old) =>
      old.t != t ||
      old.progress != progress ||
      old.done != done ||
      old.rest != rest ||
      old.end != end;
}

/// Bordure orange qui respire doucement autour d'une carte de course en
/// cours. Immobile si l'animation est réduite.
class BreathingBorder extends StatefulWidget {
  const BreathingBorder({
    super.key,
    required this.child,
    this.radius = 18,
    this.enabled = true,
  });

  final Widget child;
  final double radius;
  final bool enabled;

  @override
  State<BreathingBorder> createState() => _BreathingBorderState();
}

class _BreathingBorderState extends State<BreathingBorder>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(BreathingBorder old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    final run = widget.enabled && !MediaQuery.disableAnimationsOf(context);
    if (run && !_c.isAnimating) {
      _c.repeat(reverse: true);
    } else if (!run) {
      _c.stop();
      _c.value = 0;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) {
        final v = Curves.easeInOut.transform(_c.value);
        return DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.radius),
            boxShadow: [
              BoxShadow(
                color: CorsoColors.orange.withValues(alpha: 0.10 + 0.16 * v),
                blurRadius: 10 + 10 * v,
                spreadRadius: 0.5 + 1.5 * v,
              ),
            ],
          ),
          child: child,
        );
      },
      child: widget.child,
    );
  }
}
