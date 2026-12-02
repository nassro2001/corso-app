import 'package:corso_core/corso_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../home/vehicle_visuals.dart';

/// Ce que le client fait transporter.
enum GoodsType {
  furniture('Meubles, déménagement', Icons.chair_outlined),
  materials('Matériaux de construction', Icons.foundation_outlined),
  food('Sacs, vivres', Icons.shopping_bag_outlined),
  parcels('Cartons, colis', Icons.inventory_2_outlined),
  appliances('Électroménager', Icons.kitchen_outlined),
  other('Autre', Icons.more_horiz_rounded);

  const GoodsType(this.label, this.icon);

  final String label;
  final IconData icon;
}

/// MAQUETTE, pas encore reliée à l'appli : « Votre demande » (marchandise,
/// poids, date, aide, photos) : tout ce qui change le prix des offres.
///
/// Que des choix, rien à taper (Apple, Entering data : « offer choices
/// instead of requiring text entry »). Le camion dessiné grandit avec le
/// poids : c'est lui qui répond à « quel véhicule me faut-il ? ».
class GoodsScreen extends StatefulWidget {
  const GoodsScreen({
    super.key,
    this.initialType,
    this.initialWeight,
    this.initialHelpers = 0,
    this.photos = const [],
    this.onContinue,
    this.onAddPhoto,
  });

  final GoodsType? initialType;

  /// Le poids est choisi par paliers : ceux des véhicules.
  final VehicleCategory? initialWeight;
  final int initialHelpers;
  final List<Widget> photos;
  final void Function(GoodsType type, VehicleCategory weight)? onContinue;
  final VoidCallback? onAddPhoto;

  @override
  State<GoodsScreen> createState() => _GoodsScreenState();
}

class _GoodsScreenState extends State<GoodsScreen> {
  late GoodsType? _type = widget.initialType;
  late VehicleCategory? _weight = widget.initialWeight;
  bool _later = false;
  late int _helpers = widget.initialHelpers;

  @override
  Widget build(BuildContext context) {
    final type = _type;
    final weight = _weight;
    final ready = type != null && weight != null;
    final bigText = MediaQuery.textScalerOf(context).scale(10) > 13;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        foregroundColor: CorsoColors.navy,
        centerTitle: false,
        leading: IconButton(
          onPressed: () => Navigator.of(context).maybePop(),
          tooltip: 'Retour à l\'adresse',
          icon: const Icon(Icons.arrow_back_ios_new_rounded),
        ),
        title: Text(
          'Votre demande',
          style: CorsoFonts.saira(size: 22, color: CorsoColors.navy),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        children: [
          const _Title('Que transportez-vous ?'),
          LayoutBuilder(
            builder: (context, box) {
              final width = bigText ? box.maxWidth : (box.maxWidth - 10) / 2;
              return Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final t in GoodsType.values)
                    SizedBox(
                      width: width,
                      child: _Choice(
                        key: Key('goods-${t.name}'),
                        selected: t == type,
                        onTap: () => setState(() => _type = t),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(t.icon, size: 26, color: CorsoColors.navy),
                            const SizedBox(height: 8),
                            Text(
                              t.label,
                              style: CorsoFonts.manrope(
                                size: 15,
                                weight: FontWeight.w700,
                                color: CorsoColors.navy,
                                height: 1.2,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 28),
          const _Title('Quel poids, environ ?'),
          _VehicleForWeight(weight: weight),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, box) {
              final columns = bigText ? 2 : 3;
              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final v in VehicleCategory.values)
                    SizedBox(
                      width: (box.maxWidth - 8 * (columns - 1)) / columns,
                      child: _Choice(
                        key: Key('weight-${v.apiValue}'),
                        selected: v == weight,
                        onTap: () => setState(() => _weight = v),
                        child: Text(
                          v.load.replaceAll(' ', '\u00A0'),
                          style: CorsoFonts.manrope(
                            size: 16,
                            weight: FontWeight.w700,
                            color: CorsoColors.navy,
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 28),
          const _Title('Quand ?'),
          Row(
            children: [
              for (final (i, label) in const [
                'Maintenant',
                'Programmer',
              ].indexed) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(
                  child: _Choice(
                    key: Key('when-$i'),
                    selected: _later == (i == 1),
                    onTap: () => setState(() => _later = i == 1),
                    child: Text(
                      label,
                      style: CorsoFonts.manrope(
                        size: 15,
                        weight: FontWeight.w700,
                        color: CorsoColors.navy,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 28),
          const _Title('Aide pour charger et décharger'),
          _Helpers(
            count: _helpers,
            onChanged: (n) => setState(() => _helpers = n),
          ),
          const SizedBox(height: 28),
          const _Title('Photos', note: 'facultatif'),
          Text(
            'Elles aident le transporteur à venir avec le bon matériel.',
            style: CorsoFonts.manrope(
              size: 15,
              color: CorsoColors.asphalt,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final p in widget.photos)
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: SizedBox.square(dimension: 88, child: p),
                ),
              _AddPhoto(onTap: widget.onAddPhoto ?? () {}),
            ],
          ),
        ],
      ),
      bottomNavigationBar: _BottomBar(
        child: FilledButton(
          key: const Key('see-offers'),
          onPressed: ready ? () => widget.onContinue?.call(type, weight) : null,
          child: const Text('Voir les offres'),
        ),
      ),
    );
  }
}

class _Title extends StatelessWidget {
  const _Title(this.text, {this.note});

  final String text;
  final String? note;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Semantics(
        header: true,
        child: Text.rich(
          TextSpan(
            text: text,
            children: [
              if (note != null)
                TextSpan(
                  text: '  $note',
                  style: CorsoFonts.manrope(
                    size: 15,
                    color: CorsoColors.asphalt,
                  ),
                ),
            ],
          ),
          style: CorsoFonts.manrope(
            size: 18,
            weight: FontWeight.w800,
            color: CorsoColors.navy,
          ),
        ),
      ),
    );
  }
}

/// Choix : contour épais ET coche quand il est pris (jamais la couleur seule).
class _Choice extends StatelessWidget {
  const _Choice({
    super.key,
    required this.selected,
    required this.onTap,
    required this.child,
  });

  final bool selected;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? CorsoColors.orangeSoft : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: selected ? CorsoColors.orangeDark : CorsoColors.fieldBorder,
            width: selected ? 2 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 52),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: child is Column
                    ? CrossAxisAlignment.start
                    : CrossAxisAlignment.center,
                children: [
                  Flexible(child: child),
                  if (selected) ...[
                    const SizedBox(width: 4),
                    const Icon(
                      Icons.check_rounded,
                      size: 18,
                      color: CorsoColors.orangeDark,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Le véhicule qu'il faut pour ce poids, dessiné à sa taille.
class _VehicleForWeight extends StatelessWidget {
  const _VehicleForWeight({required this.weight});

  final VehicleCategory? weight;

  @override
  Widget build(BuildContext context) {
    final v = weight;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: CorsoColors.background,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 108,
            height: 64,
            child: Align(
              alignment: Alignment.bottomLeft,
              child: AnimatedSize(
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 250),
                curve: Curves.easeOutCubic,
                alignment: Alignment.bottomLeft,
                child: VehicleIcon(
                  category: v ?? VehicleCategory.tricycle,
                  width: v == null ? 58 : 58 + v.index * 10,
                  color: v == null ? CorsoColors.fieldBorder : CorsoColors.navy,
                ),
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              v == null
                  ? 'Choisissez un poids : on vous dit quel véhicule il faut.'
                  : '${v.label.replaceAll(' t', '\u00A0t')} ou plus grand',
              style: CorsoFonts.manrope(
                size: 15,
                weight: v == null ? FontWeight.w500 : FontWeight.w700,
                color: v == null ? CorsoColors.asphalt : CorsoColors.navy,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Nombre de manutentionnaires : 0 à 4, deux gros boutons.
class _Helpers extends StatelessWidget {
  const _Helpers({required this.count, required this.onChanged});

  final int count;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget step(IconData icon, String label, int next) => IconButton(
      onPressed: next < 0 || next > 4 ? null : () => onChanged(next),
      tooltip: label,
      style: IconButton.styleFrom(
        minimumSize: const Size.square(48),
        backgroundColor: CorsoColors.orangeSoft,
        foregroundColor: CorsoColors.orangeDark,
        disabledBackgroundColor: CorsoColors.background,
      ),
      icon: Icon(icon),
    );
    return Row(
      children: [
        Expanded(
          child: Text(
            switch (count) {
              0 => 'Aucune aide',
              1 => '1 personne',
              _ => '$count personnes',
            },
            style: CorsoFonts.manrope(
              size: 17,
              weight: FontWeight.w700,
              color: CorsoColors.navy,
            ),
          ),
        ),
        step(Icons.remove_rounded, 'Une personne de moins', count - 1),
        const SizedBox(width: 12),
        step(Icons.add_rounded, 'Une personne de plus', count + 1),
      ],
    );
  }
}

class _AddPhoto extends StatelessWidget {
  const _AddPhoto({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: CorsoColors.orangeSoft,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        key: const Key('add-photo'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 88, minHeight: 88),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Icons.add_a_photo_outlined,
                  color: CorsoColors.orangeDark,
                ),
                const SizedBox(height: 6),
                Text(
                  'Ajouter',
                  style: CorsoFonts.manrope(
                    size: 14,
                    weight: FontWeight.w700,
                    color: CorsoColors.navy,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: CorsoColors.border)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
          child: child,
        ),
      ),
    );
  }
}
