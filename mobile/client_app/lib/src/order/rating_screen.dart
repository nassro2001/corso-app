import 'package:corso_core/corso_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../widgets/fade_slide_in.dart';
import 'trip.dart';
import 'trip_widgets.dart';

/// Ce que le client a dit de la course.
class TripRating {
  const TripRating({
    required this.stars,
    required this.tags,
    required this.comment,
    required this.tip,
  });

  final int stars;
  final List<String> tags;
  final String comment;

  /// Pourboire en FCFA, versé à 100 % au chauffeur.
  final int tip;
}

/// Écran 10 : noter le transporteur après la livraison.
class RatingScreen extends StatefulWidget {
  const RatingScreen({super.key, required this.trip, this.onSend});

  final TripController trip;

  /// Envoi de la note (plus tard : l'API). Simulé pour l'instant.
  final ValueChanged<TripRating>? onSend;

  @override
  State<RatingScreen> createState() => _RatingScreenState();
}

class _RatingScreenState extends State<RatingScreen> {
  static const _moods = [
    '',
    'Très décevant',
    'Décevant',
    'Correct',
    'Bien',
    'Excellent !',
  ];
  static const _goodTags = [
    'Ponctuel',
    'Soigneux',
    'Aimable',
    'Camion propre',
    'Bon conducteur',
  ];
  static const _badTags = [
    'En retard',
    'Marchandise abîmée',
    'Impoli',
    'Camion inadapté',
    'A demandé plus',
  ];
  static const _tips = [0, 500, 1000, 2000];

  final _comment = TextEditingController();
  int _stars = 0;
  final Set<String> _tags = {};
  int _tip = 0;
  bool _sent = false;

  bool get _good => _stars >= 4;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  void _rate(int stars) {
    HapticFeedback.selectionClick();
    setState(() {
      // Changer de camp (bien / pas bien) remet les choix à zéro.
      if ((stars >= 4) != _good) _tags.clear();
      if (stars < 4) _tip = 0;
      _stars = stars;
    });
  }

  void _send() {
    FocusScope.of(context).unfocus();
    widget.onSend?.call(
      TripRating(
        stars: _stars,
        tags: _tags.toList(),
        comment: _comment.text.trim(),
        tip: _tip,
      ),
    );
    HapticFeedback.mediumImpact();
    setState(() => _sent = true);
  }

  @override
  Widget build(BuildContext context) {
    final trip = widget.trip;
    final name = trip.carrier?.shortName ?? 'le chauffeur';
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: CorsoColors.isDark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      child: Scaffold(
        body: SafeArea(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 350),
            child: _sent
                ? _Thanks(key: const ValueKey('sent'), good: _good, name: name)
                : Column(
                    key: const ValueKey('form'),
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Align(
                        alignment: Alignment.centerRight,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                          child: TextButton(
                            onPressed: () => context.go('/accueil'),
                            style: TextButton.styleFrom(
                              minimumSize: const Size(48, 44),
                              foregroundColor: CorsoColors.asphalt,
                            ),
                            child: const Text('Plus tard'),
                          ),
                        ),
                      ),
                      Expanded(child: _form(context, trip, name)),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(24, 12, 24, 16),
                        child: FilledButton(
                          key: const Key('send-rating'),
                          onPressed: _stars == 0 ? null : _send,
                          child: Text(
                            _stars == 0
                                ? 'Choisissez une note'
                                : _tip == 0
                                ? 'Envoyer'
                                : 'Envoyer + pourboire ${formatFcfa(_tip)}',
                          ),
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  Widget _form(BuildContext context, TripController trip, String name) {
    final carrier = trip.carrier;
    final at = trip.deliveredAt ?? DateTime.now();
    final time =
        '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}';
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 4, 24, 8),
      children: [
        if (carrier != null)
          Center(
            child: FadeSlideIn(
              child: CarrierAvatar(carrier: carrier, size: 80),
            ),
          ),
        const SizedBox(height: 18),
        FadeSlideIn(
          delay: FadeSlideIn.step(1),
          child: Text(
            'Comment s\'est passée la course avec $name ?',
            textAlign: TextAlign.center,
            style: CorsoFonts.saira(
              size: 26,
              color: CorsoColors.navy,
              height: 1.15,
            ),
          ),
        ),
        const SizedBox(height: 4),
        FadeSlideIn(
          delay: FadeSlideIn.step(2),
          child: Text(
            'Marcory → ${trip.destination.name} · Livré à $time',
            textAlign: TextAlign.center,
            style: CorsoFonts.manrope(size: 14, color: CorsoColors.asphalt),
          ),
        ),
        const SizedBox(height: 18),
        FadeSlideIn(
          delay: FadeSlideIn.step(3),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var n = 1; n <= 5; n++)
                _Star(
                  key: Key('star-$n'),
                  index: n,
                  on: n <= _stars,
                  rating: _stars,
                  onTap: () => _rate(n),
                ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Semantics(
          liveRegion: true,
          child: SizedBox(
            height: 22,
            child: Text(
              _moods[_stars],
              textAlign: TextAlign.center,
              style: CorsoFonts.manrope(
                size: 15,
                weight: FontWeight.w800,
                color: CorsoColors.orangeDark,
              ),
            ),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: _stars == 0
              ? const SizedBox(width: double.infinity)
              : FadeSlideIn(key: ValueKey(_good), child: _details(name)),
        ),
      ],
    );
  }

  Widget _details(String name) {
    final label = CorsoFonts.manrope(
      size: 15,
      weight: FontWeight.w700,
      color: CorsoColors.navy,
    );
    final inputStyle = CorsoFonts.manrope(size: 15, color: CorsoColors.navy);
    OutlineInputBorder border(Color c) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: c, width: 2),
    );
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            _good
                ? 'Qu\'avez-vous apprécié ?'
                : 'Qu\'est-ce qui n\'a pas été ?',
            style: label,
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final tag in _good ? _goodTags : _badTags)
                _Chip(
                  label: tag,
                  on: _tags.contains(tag),
                  onTap: () => setState(
                    () => _tags.contains(tag)
                        ? _tags.remove(tag)
                        : _tags.add(tag),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _comment,
            minLines: 2,
            maxLines: 4,
            textCapitalization: TextCapitalization.sentences,
            style: inputStyle,
            decoration: InputDecoration(
              hintText: 'Un mot pour $name ou pour CORSO (facultatif)',
              hintStyle: inputStyle.copyWith(color: CorsoColors.placeholder),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 12,
              ),
              enabledBorder: border(CorsoColors.border),
              focusedBorder: border(CorsoColors.orange),
            ),
          ),
          if (_good) ...[
            const SizedBox(height: 14),
            Text.rich(
              TextSpan(
                text: 'Un pourboire pour $name ? ',
                children: [
                  TextSpan(
                    text: '(facultatif)',
                    style: CorsoFonts.manrope(
                      size: 15,
                      color: CorsoColors.asphalt,
                    ),
                  ),
                ],
              ),
              style: label,
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                for (final v in _tips) ...[
                  if (v != _tips.first) const SizedBox(width: 8),
                  Expanded(
                    child: _TipButton(
                      key: Key('tip-$v'),
                      label: v == 0
                          ? 'Non'
                          : formatFcfa(v).replaceAll(' FCFA', ''),
                      on: v == _tip,
                      onTap: () => setState(() => _tip = v),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 6),
            Text(
              '100 % du pourboire va au chauffeur, payé en Mobile Money.',
              style: CorsoFonts.manrope(size: 12, color: CorsoColors.asphalt),
            ),
          ],
        ],
      ),
    );
  }
}

/// Étoile qui « saute » quand elle s'allume, les unes après les autres.
class _Star extends StatelessWidget {
  const _Star({
    super.key,
    required this.index,
    required this.on,
    required this.rating,
    required this.onTap,
  });

  final int index;
  final bool on;
  final int rating;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: index == rating,
      label: '$index étoile${index > 1 ? 's' : ''}',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: SizedBox.square(
          dimension: 56,
          child: TweenAnimationBuilder<double>(
            // Nouvelle clé à chaque note : l'animation se rejoue.
            key: ValueKey('$index-$rating-$on'),
            tween: Tween(begin: on ? 0.5 : 1, end: 1),
            duration: Duration(milliseconds: on ? 320 + index * 40 : 1),
            curve: Curves.elasticOut,
            builder: (context, s, _) => Transform.scale(
              scale: s,
              child: Icon(
                on ? Icons.star_rounded : Icons.star_outline_rounded,
                size: 48,
                color: on ? CorsoColors.orange : CorsoColors.fieldBorder,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.on, required this.onTap});

  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: on,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: on ? CorsoColors.ink : CorsoColors.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: on ? CorsoColors.ink : CorsoColors.border,
              width: 2,
            ),
          ),
          // Row « min » : la pastille prend la largeur du texte.
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: CorsoFonts.manrope(
                  size: 14,
                  weight: FontWeight.w700,
                  color: on ? Colors.white : CorsoColors.navy,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TipButton extends StatelessWidget {
  const _TipButton({
    super.key,
    required this.label,
    required this.on,
    required this.onTap,
  });

  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: on,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          height: 48,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: on ? CorsoColors.orangeSoft : CorsoColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: on ? CorsoColors.orange : CorsoColors.border,
              width: 2,
            ),
          ),
          child: Text(
            label,
            style: CorsoFonts.manrope(
              size: 15,
              weight: FontWeight.w800,
              color: CorsoColors.navy,
            ),
          ),
        ),
      ),
    );
  }
}

class _Thanks extends StatelessWidget {
  const _Thanks({super.key, required this.good, required this.name});

  final bool good;
  final String name;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Spacer(),
          Center(
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0.5, end: 1),
              duration: const Duration(milliseconds: 500),
              curve: Curves.elasticOut,
              builder: (context, s, child) =>
                  Transform.scale(scale: s, child: child),
              child: Container(
                width: 88,
                height: 88,
                decoration: const BoxDecoration(
                  color: CorsoColors.orange,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.check_rounded,
                  size: 48,
                  color: CorsoColors.navy,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Semantics(
            liveRegion: true,
            child: Text(
              'Merci !',
              textAlign: TextAlign.center,
              style: CorsoFonts.saira(size: 28, color: CorsoColors.navy),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            good
                ? 'Votre avis aide $name à recevoir plus de courses.'
                : 'Notre équipe va examiner votre retour. Si besoin, nous '
                      'vous contacterons.',
            textAlign: TextAlign.center,
            style: CorsoFonts.manrope(
              size: 15,
              color: CorsoColors.asphalt,
              height: 1.5,
            ),
          ),
          const Spacer(),
          FilledButton(
            onPressed: () => context.go('/accueil'),
            child: const Text('Retour à l\'accueil'),
          ),
          const SizedBox(height: 4),
          TextButton(
            onPressed: () => showNotYet(context, 'Le reçu'),
            style: TextButton.styleFrom(
              foregroundColor: CorsoColors.orangeDark,
            ),
            child: const Text('Voir le reçu'),
          ),
        ],
      ),
    );
  }
}
