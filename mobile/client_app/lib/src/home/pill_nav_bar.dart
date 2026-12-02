import 'package:corso_core/corso_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class NavItem {
  const NavItem({required this.icon, required this.label});

  final IconData icon;
  final String label;
}

/// Barre flottante blanche (proposition B) : deux onglets de chaque côté et,
/// au milieu, le gros bouton orange « Commander un camion ».
///
/// Sur iPhone, une barre d'onglets ne sert qu'à naviguer (Apple, Tab bars :
/// « Use a tab bar to support navigation, not to provide actions ») : le
/// bouton du milieu n'y apparaît pas ; « Où livrer ? » reste sur l'Accueil.
class CommandNavBar extends StatelessWidget {
  const CommandNavBar({
    super.key,
    required this.items,
    required this.currentIndex,
    required this.onTap,
    required this.onOrder,
  }) : assert(items.length == 4);

  final List<NavItem> items;
  final int currentIndex;
  final ValueChanged<int> onTap;
  final VoidCallback onOrder;

  /// Bouton « Commander » au milieu de la barre (Android seulement).
  static bool showsOrderButton(BuildContext context) =>
      Theme.of(context).platform != TargetPlatform.iOS;

  /// Hauteur totale de la barre (sans la marge du bas de l'écran).
  static double heightOf(BuildContext context) =>
      showsOrderButton(context) ? 72 + 30 : 72;

  @override
  Widget build(BuildContext context) {
    final withOrder = showsOrderButton(context);
    Widget tab(int i) => Expanded(
      child: _Tab(
        item: items[i],
        selected: i == currentIndex,
        onTap: () {
          if (i != currentIndex) HapticFeedback.selectionClick();
          onTap(i);
        },
      ),
    );

    // Les libellés d'onglets gardent leur taille quand le texte est agrandi
    // (Apple, Typography : les titres d'onglets ne grandissent pas).
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1,
      child: SizedBox(
        height: heightOf(context),
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.bottomCenter,
          children: [
            Container(
              height: 72,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(26),
                boxShadow: [
                  BoxShadow(
                    color: CorsoColors.navy.withValues(alpha: 0.16),
                    blurRadius: 30,
                    offset: const Offset(0, 14),
                  ),
                ],
              ),
              child: Row(
                children: [
                  tab(0),
                  tab(1),
                  if (withOrder) const SizedBox(width: 76),
                  tab(2),
                  tab(3),
                ],
              ),
            ),
            if (withOrder)
              Positioned(top: 0, child: _OrderButton(onPressed: onOrder)),
          ],
        ),
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({required this.item, required this.selected, required this.onTap});

  final NavItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? CorsoColors.navy : const Color(0xFF8A8986);
    return Semantics(
      button: true,
      selected: selected,
      label: item.label,
      excludeSemantics: true,
      child: InkResponse(
        key: ValueKey('tab-${item.label}'),
        onTap: onTap,
        radius: 32,
        child: SizedBox(
          height: 72,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedScale(
                scale: selected ? 1.1 : 1,
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutBack,
                child: Icon(item.icon, size: 24, color: color),
              ),
              const SizedBox(height: 3),
              Text(
                item.label,
                maxLines: 1,
                overflow: TextOverflow.fade,
                softWrap: false,
                style: CorsoFonts.manrope(
                  size: 11,
                  weight: selected ? FontWeight.w800 : FontWeight.w700,
                  color: color,
                ),
              ),
              const SizedBox(height: 4),
              // Trait orange sous l'onglet actif.
              AnimatedContainer(
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutCubic,
                width: selected ? 16 : 0,
                height: 4,
                decoration: BoxDecoration(
                  color: CorsoColors.orange,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bouton rond qui dépasse de la barre ; s'enfonce légèrement au toucher.
class _OrderButton extends StatefulWidget {
  const _OrderButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  State<_OrderButton> createState() => _OrderButtonState();
}

class _OrderButtonState extends State<_OrderButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Commander un camion',
      excludeSemantics: true,
      child: Tooltip(
        message: 'Commander un camion',
        child: GestureDetector(
          key: const ValueKey('order-button'),
          onTapDown: (_) => setState(() => _down = true),
          onTapCancel: () => setState(() => _down = false),
          onTapUp: (_) => setState(() => _down = false),
          onTap: () {
            HapticFeedback.mediumImpact();
            widget.onPressed();
          },
          child: AnimatedScale(
            scale: _down ? 0.92 : 1,
            duration: const Duration(milliseconds: 120),
            child: Container(
              width: 68,
              height: 68,
              decoration: BoxDecoration(
                color: CorsoColors.orange,
                shape: BoxShape.circle,
                border: Border.all(color: CorsoColors.background, width: 4),
                boxShadow: [
                  BoxShadow(
                    color: CorsoColors.orange.withValues(alpha: 0.45),
                    blurRadius: 22,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: const Icon(
                Icons.add_rounded,
                size: 34,
                color: CorsoColors.navy,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
