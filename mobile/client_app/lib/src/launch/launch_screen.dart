import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:corso_core/corso_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../auth/welcome_screen.dart';

/// Écran de chargement : fond orange et logo, puis transition animée vers
/// l'écran Bienvenue. L'orange se replie dans le bandeau du haut et le logo
/// glisse jusqu'à sa place dans ce bandeau.
class LaunchScreen extends StatefulWidget {
  const LaunchScreen({
    super.key,
    required this.auth,
    this.minimumDisplay = const Duration(milliseconds: 1600),
  });

  /// Pendant l'animation, on reprend la session enregistrée : un client déjà
  /// connecté va directement à l'Accueil.
  final AuthService auth;

  /// Durée minimale d'affichage.
  final Duration minimumDisplay;

  @override
  State<LaunchScreen> createState() => _LaunchScreenState();
}

class _LaunchScreenState extends State<LaunchScreen>
    with TickerProviderStateMixin {
  static const tagline = 'L\'appli qui transporte vos ambitions';

  final _headerKey = GlobalKey();
  final _markKey = GlobalKey();

  late final _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );
  late final _exit = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );
  late final _dots = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );
  bool _done = false;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    // Animations réduites dans les réglages d'accessibilité : on va droit au but.
    if (MediaQuery.disableAnimationsOf(context)) {
      _intro.duration = _exit.duration = const Duration(milliseconds: 1);
    }
    _intro.forward();
    _dots.repeat();
    _start();
  }

  Future<void> _start() async {
    final results = await Future.wait([
      Future<void>.delayed(widget.minimumDisplay).then((_) => true),
      widget.auth.restoreSession().catchError((_) => false),
    ]);
    if (!mounted) return;
    if (results[1]) {
      // Déjà connecté : pas de page Bienvenue, direction l'Accueil.
      _dots.stop();
      context.go('/accueil');
      return;
    }
    await _exit.forward();
    if (!mounted) return;
    _dots.stop();
    setState(() => _done = true);
  }

  @override
  void dispose() {
    _intro.dispose();
    _exit.dispose();
    _dots.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(
          child: IgnorePointer(
            ignoring: !_done,
            child: WelcomeScreen(
              headerKey: _headerKey,
              markKey: _markKey,
              showMark: _done,
            ),
          ),
        ),
        if (!_done)
          Positioned.fill(
            child: AnimatedBuilder(
              animation: Listenable.merge([_intro, _exit, _dots]),
              builder: (context, _) => _overlay(context),
            ),
          ),
      ],
    );
  }

  Rect? _globalRect(GlobalKey key) {
    final box = key.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  Widget _overlay(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final t = Curves.easeInOutCubic.transform(_exit.value);
    final intro = _intro.value;

    // Point de départ : grand logo au centre. Arrivée : logo du bandeau.
    const startSize = 128.0;
    final start = Rect.fromLTWH(
      (screen.width - startSize) / 2,
      screen.height / 2 - startSize - 8,
      startSize,
      startSize,
    );
    final target =
        _globalRect(_markKey) ??
        Rect.fromLTWH(24, MediaQuery.paddingOf(context).top + 24, 40, 40);
    final mark = Rect.lerp(start, target, t)!;
    final headerBottom = _globalRect(_headerKey)?.bottom ?? screen.height * 0.4;

    final layerHeight = lerpDouble(screen.height, headerBottom, t)!;
    final layerOpacity = t < 0.75 ? 1.0 : 1 - (t - 0.75) / 0.25;
    final markScale = _exit.value > 0
        ? 1.0
        : lerpDouble(0.6, 1, Curves.easeOutBack.transform(intro))!;
    final textIn = const Interval(
      0.45,
      1,
      curve: Curves.easeOut,
    ).transform(intro);
    final textOpacity = textIn * (1 - (t * 2.5).clamp(0.0, 1.0));

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Material(
        type: MaterialType.transparency,
        child: Stack(
          children: [
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: layerHeight,
              child: Opacity(
                opacity: layerOpacity.clamp(0.0, 1.0),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: CorsoColors.orange,
                    borderRadius: BorderRadius.vertical(
                      bottom: Radius.circular(32 * t),
                    ),
                  ),
                ),
              ),
            ),
            Positioned.fromRect(
              rect: mark,
              child: Opacity(
                opacity: _exit.value > 0 ? 1 : intro.clamp(0.0, 1.0),
                child: Transform.scale(
                  scale: markScale,
                  child: CorsoMark(
                    size: mark.width,
                    withTile: false,
                    withRoadHighlight: true,
                  ),
                ),
              ),
            ),
            Positioned(
              left: 24,
              right: 24,
              top: start.bottom + 20,
              child: Opacity(
                opacity: textOpacity,
                child: Transform.translate(
                  offset: Offset(0, 12 * (1 - textIn)),
                  child: Column(
                    children: [
                      const CorsoWordmark(
                        size: 48,
                        color: CorsoColors.ink,
                        accent: Colors.white,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        tagline.toUpperCase(),
                        textAlign: TextAlign.center,
                        style: CorsoFonts.manrope(
                          size: 12,
                          weight: FontWeight.w700,
                          color: CorsoColors.navy.withValues(alpha: 0.8),
                          letterSpacing: 1.6,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: MediaQuery.paddingOf(context).bottom + 56,
              child: Opacity(
                opacity: textOpacity,
                child: _LoadingDots(progress: _dots.value),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Trois points blancs qui pulsent l'un après l'autre.
class _LoadingDots extends StatelessWidget {
  const _LoadingDots({required this.progress});

  final double progress;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Chargement',
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < 3; i++) ...[
            if (i > 0) const SizedBox(width: 10),
            Builder(
              builder: (context) {
                final phase = (progress - i * 0.18) * 2 * math.pi;
                final pulse = (math.sin(phase) + 1) / 2;
                return Transform.scale(
                  scale: 0.75 + 0.35 * pulse,
                  child: Container(
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.4 + 0.6 * pulse),
                      shape: BoxShape.circle,
                    ),
                  ),
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}
