import 'package:corso_core/corso_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:go_router/go_router.dart';

import '../home/vehicle_visuals.dart';
import '../widgets/adaptive.dart';
import 'goods_photos.dart';
import 'order_draft.dart';

extension on GoodsType {
  IconData get icon => switch (this) {
    GoodsType.furniture => Icons.chair_outlined,
    GoodsType.materials => Icons.foundation_outlined,
    GoodsType.food => Icons.shopping_bag_outlined,
    GoodsType.parcels => Icons.inventory_2_outlined,
    GoodsType.appliances => Icons.kitchen_outlined,
    GoodsType.other => Icons.more_horiz_rounded,
  };
}

/// Écran « Votre demande » : marchandise, poids, date et aide, c'est-à-dire
/// tout ce qui change le prix des offres.
///
/// Que des choix, rien à taper (Apple, Entering data : « offer choices
/// instead of requiring text entry »). Le camion dessiné grandit avec le
/// poids : c'est lui qui répond à « quel véhicule me faut-il ? ».
class GoodsScreen extends StatefulWidget {
  const GoodsScreen({
    super.key,
    required this.draft,
    required this.courses,
    this.photoPicker = systemPhotoPicker,
  });

  final OrderDraft draft;

  /// Envoi des photos de la marchandise.
  final CourseService courses;
  final PhotoPicker photoPicker;

  @override
  State<GoodsScreen> createState() => _GoodsScreenState();
}

class _GoodsScreenState extends State<GoodsScreen> {
  OrderDraft get draft => widget.draft;

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final chosen = await pickDateTime(
      context,
      initial:
          draft.scheduledAt ?? DateTime(now.year, now.month, now.day + 1, 8),
      first: now,
      last: now.add(const Duration(days: 30)),
    );
    if (chosen == null || !mounted) return;
    if (chosen.isBefore(DateTime.now())) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              'Cette heure est déjà passée : choisissez-en une autre.',
            ),
            behavior: SnackBarBehavior.floating,
            backgroundColor: CorsoColors.ink,
          ),
        );
      return;
    }
    draft.scheduledAt = chosen;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: draft,
    builder: (context, _) => _page(context),
  );

  Widget _page(BuildContext context) {
    final type = draft.goods;
    final weight = draft.vehicle;
    final when = draft.scheduledAt;
    final bigText = MediaQuery.textScalerOf(context).scale(10) > 13;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: CorsoColors.surface,
        surfaceTintColor: Colors.transparent,
        foregroundColor: CorsoColors.navy,
        centerTitle: false,
        leading: IconButton(
          onPressed: () => context.pop(),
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
                        onTap: () => draft.goods = t,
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
                        onTap: () => draft.vehicle = v,
                        child: Text(
                          v.weightLabel,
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
                    selected: (when != null) == (i == 1),
                    onTap: () =>
                        i == 0 ? draft.scheduledAt = null : _pickDate(),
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
          if (when != null) ...[
            const SizedBox(height: 10),
            Text(
              formatWhen(when),
              key: const Key('scheduled-at'),
              style: CorsoFonts.manrope(
                size: 17,
                weight: FontWeight.w700,
                color: CorsoColors.navy,
              ),
            ),
          ],
          const SizedBox(height: 28),
          const _Title('Aide pour charger et décharger'),
          _Helpers(count: draft.handlers, onChanged: (n) => draft.handlers = n),
          const SizedBox(height: 28),
          const _Title('Photos de la marchandise'),
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              'Facultatif. Le transporteur voit ce qu\'il va charger.',
              style: CorsoFonts.manrope(size: 15, color: CorsoColors.asphalt),
            ),
          ),
          GoodsPhotosField(
            draft: draft,
            courses: widget.courses,
            picker: widget.photoPicker,
          ),
        ],
      ),
      bottomNavigationBar: _BottomBar(
        child: FilledButton(
          key: const Key('see-offers'),
          onPressed: draft.isReady ? () => context.push('/offres') : null,
          child: const Text('Voir les offres'),
        ),
      ),
    );
  }
}

class _Title extends StatelessWidget {
  const _Title(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Semantics(
        header: true,
        child: Text(
          text,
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
        color: selected ? CorsoColors.orangeSoft : CorsoColors.surface,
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
                    Icon(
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
            height: 56,
            child: Align(
              alignment: Alignment.bottomCenter,
              child: AnimatedSize(
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 250),
                curve: Curves.easeOutCubic,
                alignment: Alignment.bottomCenter,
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
                size: 17,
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

class _BottomBar extends StatelessWidget {
  const _BottomBar({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: CorsoColors.surface,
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
