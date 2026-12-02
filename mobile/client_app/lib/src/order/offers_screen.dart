import 'package:corso_core/corso_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../home/vehicle_visuals.dart';

/// Offre d'un transporteur, calculée avec SES tarifs.
class CarrierOffer {
  const CarrierOffer({
    required this.id,
    required this.firstName,
    required this.name,
    required this.rating,
    required this.trips,
    required this.vehicle,
    required this.pickupMinutes,
    required this.transport,
    required this.handling,
    required this.waitingPer15Min,
  });

  final String id;
  final String firstName;
  final String name;
  final double rating;
  final int trips;
  final VehicleCategory vehicle;

  /// Temps pour arriver au chargement.
  final int pickupMinutes;

  /// Détail du prix, en FCFA.
  final int transport;
  final int handling;
  final int waitingPer15Min;

  int get total => transport + handling;

  String get ratingLabel => rating.toStringAsFixed(1).replaceAll('.', ',');
}

enum OfferSort {
  price('Prix'),
  rating('Note'),
  pickup('Arrivée');

  const OfferSort(this.label);

  final String label;
}

/// MAQUETTE, pas encore reliée à l'appli : « Offres ».
///
/// Comparer puis choisir : une ligne par transporteur, le détail du prix
/// seulement pour l'offre choisie (Apple, Layout : progressive disclosure).
class OffersScreen extends StatefulWidget {
  const OffersScreen({
    super.key,
    required this.offers,
    required this.route,
    required this.summary,
    this.initialChoice,
    this.onChoose,
    this.onAskQuote,
  });

  final List<CarrierOffer> offers;

  /// « Marcory → Port autonome, Vridi ».
  final String route;

  /// « Meubles · 3,5 t · maintenant ».
  final String summary;
  final String? initialChoice;
  final ValueChanged<CarrierOffer>? onChoose;
  final VoidCallback? onAskQuote;

  @override
  State<OffersScreen> createState() => _OffersScreenState();
}

class _OffersScreenState extends State<OffersScreen> {
  OfferSort _sort = OfferSort.price;
  late String? _choice = widget.initialChoice;

  List<CarrierOffer> get _sorted => [...widget.offers]
    ..sort(
      (a, b) => switch (_sort) {
        OfferSort.price => a.total.compareTo(b.total),
        OfferSort.rating => b.rating.compareTo(a.rating),
        OfferSort.pickup => a.pickupMinutes.compareTo(b.pickupMinutes),
      },
    );

  @override
  Widget build(BuildContext context) {
    final offers = _sorted;
    final chosen = offers.where((o) => o.id == _choice).firstOrNull;
    final bigText = MediaQuery.textScalerOf(context).scale(10) > 13;
    final payLater = Text(
      'Vous payez au chargement, pas maintenant.',
      textAlign: bigText ? TextAlign.start : TextAlign.center,
      style: CorsoFonts.manrope(size: 15, color: CorsoColors.asphalt),
    );
    return Scaffold(
      backgroundColor: CorsoColors.background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        foregroundColor: CorsoColors.navy,
        centerTitle: false,
        leading: IconButton(
          onPressed: () => Navigator.of(context).maybePop(),
          tooltip: 'Retour à la marchandise',
          icon: const Icon(Icons.arrow_back_ios_new_rounded),
        ),
        title: Text(
          offers.length > 1 ? '${offers.length} offres' : 'Votre offre',
          style: CorsoFonts.saira(size: 22, color: CorsoColors.navy),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          Text(
            widget.route,
            style: CorsoFonts.manrope(
              size: 17,
              weight: FontWeight.w800,
              color: CorsoColors.navy,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            widget.summary,
            style: CorsoFonts.manrope(size: 15, color: CorsoColors.asphalt),
          ),
          if (bigText) ...[const SizedBox(height: 8), payLater],
          const SizedBox(height: 16),
          _SortControl(
            value: _sort,
            onChanged: (s) => setState(() => _sort = s),
          ),
          const SizedBox(height: 14),
          for (final o in offers) ...[
            _OfferCard(
              key: Key('offer-${o.id}'),
              offer: o,
              selected: o.id == _choice,
              onTap: () => setState(() => _choice = o.id),
            ),
            const SizedBox(height: 10),
          ],
          const SizedBox(height: 10),
          Text(
            'Chargement particulier, plusieurs trajets ?',
            textAlign: TextAlign.center,
            style: CorsoFonts.manrope(size: 15, color: CorsoColors.asphalt),
          ),
          TextButton(
            key: const Key('ask-quote'),
            onPressed: widget.onAskQuote ?? () {},
            style: TextButton.styleFrom(
              foregroundColor: CorsoColors.orangeDark,
              minimumSize: const Size(48, 48),
              textStyle: CorsoFonts.manrope(size: 16, weight: FontWeight.w700),
            ),
            child: const Text('Demander un devis'),
          ),
        ],
      ),
      bottomNavigationBar: DecoratedBox(
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: CorsoColors.border)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FilledButton(
                  key: const Key('choose-offer'),
                  onPressed: chosen == null
                      ? null
                      : () => widget.onChoose?.call(chosen),
                  child: Text(
                    chosen == null
                        ? 'Choisissez une offre'
                        : 'Choisir ${chosen.firstName} · ${formatFcfa(chosen.total)}',
                    textAlign: TextAlign.center,
                  ),
                ),
                // En grand texte, la place va aux offres : la phrase est
                // alors en haut de la liste.
                if (!bigText) ...[const SizedBox(height: 8), payLater],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Contrôle segmenté : « Trier par ».
class _SortControl extends StatelessWidget {
  const _SortControl({required this.value, required this.onChanged});

  final OfferSort value;
  final ValueChanged<OfferSort> onChanged;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Trier les offres',
      container: true,
      child: Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: const Color(0xFFE7E4DE),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            for (final s in OfferSort.values)
              Expanded(
                child: Semantics(
                  button: true,
                  selected: s == value,
                  child: GestureDetector(
                    key: Key('sort-${s.name}'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      onChanged(s);
                    },
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 44),
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      decoration: BoxDecoration(
                        color: s == value ? Colors.white : null,
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Text(
                        s.label,
                        style: CorsoFonts.manrope(
                          size: 15,
                          weight: s == value
                              ? FontWeight.w800
                              : FontWeight.w600,
                          color: CorsoColors.navy,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _OfferCard extends StatelessWidget {
  const _OfferCard({
    super.key,
    required this.offer,
    required this.selected,
    required this.onTap,
  });

  final CarrierOffer offer;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final o = offer;
    final secondary = CorsoFonts.manrope(
      size: 15,
      color: CorsoColors.asphalt,
      height: 1.35,
    );
    final price = Text(
      formatFcfa(o.total),
      style: CorsoFonts.saira(size: 20, color: CorsoColors.navy),
    );
    final name = Text(
      o.name,
      style: CorsoFonts.manrope(
        size: 17,
        weight: FontWeight.w800,
        color: CorsoColors.navy,
      ),
    );
    final bigText = MediaQuery.textScalerOf(context).scale(10) > 13;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(
            color: selected ? CorsoColors.orangeDark : CorsoColors.border,
            width: selected ? 2 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (bigText) ...[
                  name,
                  price,
                ] else
                  Row(
                    children: [
                      Expanded(child: name),
                      const SizedBox(width: 8),
                      price,
                    ],
                  ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    VehicleIcon(
                      category: o.vehicle,
                      width: 40,
                      color: CorsoColors.navy,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${o.vehicle.label} · dans ${o.pickupMinutes} min',
                            style: secondary.copyWith(color: CorsoColors.navy),
                          ),
                          Text.rich(
                            TextSpan(
                              children: [
                                const WidgetSpan(
                                  alignment: PlaceholderAlignment.middle,
                                  child: Icon(
                                    Icons.star_rounded,
                                    size: 18,
                                    color: CorsoColors.orangeDark,
                                  ),
                                ),
                                TextSpan(
                                  text:
                                      ' ${o.ratingLabel} · ${o.trips} courses',
                                ),
                              ],
                            ),
                            semanticsLabel:
                                'Note ${o.ratingLabel} sur 5, ${o.trips} courses',
                            style: secondary,
                          ),
                        ],
                      ),
                    ),
                    if (selected)
                      const Icon(
                        Icons.check_circle_rounded,
                        color: CorsoColors.orangeDark,
                      ),
                  ],
                ),
                if (selected) ...[
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Divider(height: 1, color: CorsoColors.border),
                  ),
                  _Line('Transport', formatFcfa(o.transport)),
                  if (o.handling > 0)
                    _Line('Manutention', formatFcfa(o.handling)),
                  _Line(
                    'Attente après 30 min',
                    '${formatFcfa(o.waitingPer15Min)} / 15 min',
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        spacing: 12,
        children: [
          Text(
            label,
            style: CorsoFonts.manrope(size: 15, color: CorsoColors.asphalt),
          ),
          Text(
            value,
            style: CorsoFonts.manrope(
              size: 15,
              weight: FontWeight.w700,
              color: CorsoColors.navy,
            ),
          ),
        ],
      ),
    );
  }
}
