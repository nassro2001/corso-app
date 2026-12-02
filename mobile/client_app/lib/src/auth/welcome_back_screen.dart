import 'dart:async';

import 'package:corso_core/corso_core.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../widgets/fade_slide_in.dart';
import '../widgets/success_badge.dart';

/// Après le code, pour un compte qui a déjà son profil : « Bienvenue, Mehdi ! »
/// animé, puis l'Accueil tout seul (ou plus tôt d'un toucher).
class WelcomeBackScreen extends StatefulWidget {
  const WelcomeBackScreen({
    super.key,
    required this.profiles,
    this.stay = const Duration(milliseconds: 2600),
  });

  final ProfileService profiles;

  /// Durée d'affichage avant l'Accueil.
  final Duration stay;

  @override
  State<WelcomeBackScreen> createState() => _WelcomeBackScreenState();
}

class _WelcomeBackScreenState extends State<WelcomeBackScreen> {
  Timer? _timer;
  bool _left = false;
  CustomerProfile? _profile;

  @override
  void initState() {
    super.initState();
    _profile = widget.profiles.current;
    _load();
  }

  /// Avec un lecteur d'écran (VoiceOver, TalkBack), pas de passage
  /// automatique : la personne continue quand elle a tout entendu
  /// (Apple, Accessibility › Cognitive : éviter les minuteries).
  bool _manual = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final manual = MediaQuery.accessibleNavigationOf(context);
    if (_timer == null && !_left) {
      _manual = manual;
      if (!manual) _timer = Timer(widget.stay, _continue);
    }
  }

  Future<void> _load() async {
    try {
      final profile = await widget.profiles.load();
      if (!mounted) return;
      if (profile == null) {
        // Profil jamais rempli : on le crée d'abord.
        _left = true;
        _timer?.cancel();
        context.go('/profil');
      } else {
        setState(() => _profile = profile);
      }
    } on ApiException {
      // Hors connexion : bienvenue sans le prénom, l'Accueil réessaiera.
    }
  }

  void _continue() {
    if (_left || !mounted) return;
    _left = true;
    _timer?.cancel();
    context.go('/accueil');
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final name = _profile?.firstName;
    final company = _profile?.type == CustomerType.business
        ? _profile?.companyName
        : null;
    return Scaffold(
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _continue,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const SuccessBadge(label: 'Connecté'),
                const SizedBox(height: 32),
                FadeSlideIn(
                  delay: const Duration(milliseconds: 550),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 300),
                    child: Text(
                      name == null || name.isEmpty
                          ? 'Bon retour !'
                          : 'Bienvenue, $name !',
                      key: ValueKey(name),
                      textAlign: TextAlign.center,
                      style: text.headlineMedium,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                FadeSlideIn(
                  delay: const Duration(milliseconds: 680),
                  child: Text(
                    company != null
                        ? 'Content de vous revoir. Votre espace $company '
                              'est prêt.'
                        : 'Content de vous revoir. Votre prochain camion '
                              'n\'attend que vous.',
                    textAlign: TextAlign.center,
                    style: text.bodyLarge,
                  ),
                ),
                const SizedBox(height: 40),
                FadeSlideIn(
                  delay: const Duration(milliseconds: 820),
                  child: _manual
                      ? FilledButton(
                          key: const Key('welcome-continue'),
                          onPressed: _continue,
                          child: const Text('Continuer'),
                        )
                      : _ProgressLine(duration: widget.stay),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Petite barre orange qui se remplit jusqu'au passage à l'Accueil.
class _ProgressLine extends StatelessWidget {
  const _ProgressLine({required this.duration});

  final Duration duration;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 72,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: duration - const Duration(milliseconds: 820),
        builder: (context, value, _) => ClipRRect(
          borderRadius: BorderRadius.circular(2),
          child: LinearProgressIndicator(
            value: value,
            minHeight: 4,
            color: CorsoColors.orange,
            backgroundColor: CorsoColors.orangeSoft,
          ),
        ),
      ),
    );
  }
}
