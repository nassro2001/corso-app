import 'package:corso_core/corso_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../home/vehicle_visuals.dart';
import 'order_draft.dart';
import 'trip.dart';

enum OfferSort {
  price('Prix'),
  rating('Note'),
  pickup('Arrivée');

  const OfferSort(this.label);

  final String label;
}

/// Écran « Offres » : chaque transporteur à son propre prix ; le client
/// compare et choisit. Une carte par transporteur, le détail du prix
/// seulement pour l'offre choisie (Apple, Layout : progressive disclosure).
class OffersScreen extends StatefulWidget {
  const OffersScreen({
    super.key,
    required this.draft,
    required this.offers,
    required this.courses,
    required this.trip,
  });

  final OrderDraft draft;
  final OfferService offers;
  final CourseService courses;
  final TripController trip;

  @override
  State<OffersScreen> createState() => _OffersScreenState();
}

class _OffersScreenState extends State<OffersScreen> {
  OfferList? _list;
  String? _error;
  bool _loading = false;
  bool _ordering = false;
  OfferSort _sort = OfferSort.price;
  String? _choice;

  OrderDraft get draft => widget.draft;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
      _list = null;
      _choice = null;
    });
    try {
      final list = await widget.offers.find(
        from: draft.pickup,
        to: draft.destination!.position!,
        goods: draft.goods!,
        vehicle: draft.vehicle!,
        handlers: draft.handlers,
        scheduledAt: draft.scheduledAt,
      );
      if (mounted) setState(() => _list = list);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _order(CarrierOffer offer) async {
    if (_ordering) return;
    if (_list!.isExpired) {
      _say('Ces offres ont expiré. En voici de nouvelles.');
      await _load();
      return;
    }
    setState(() => _ordering = true);
    try {
      // Aucun paiement ici. Le serveur reprend le prix de l'offre, jamais un
      // prix envoyé par l'appli.
      final course = await widget.courses.order(
        offer: offer,
        pickupLabel: draft.pickupLabel,
        destination: draft.destination!,
        landmark: draft.landmark,
        photoIds: draft.photoIds,
      );
      if (!mounted) return;
      widget.trip.start(
        draft,
        offer,
        courseId: course.id,
        deliveryCode: course.deliveryCode,
      );
      context.push('/recherche');
      // Une demande ne sert qu'une fois : de nouvelles offres sont prêtes si
      // le client revient (annulation).
      _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      _say(e.message);
      if (e.code == 'OFFRE_EXPIREE' ||
          e.code == 'DEMANDE_DEJA_UTILISEE' ||
          e.code == 'OFFRE_INTROUVABLE') {
        _load();
      }
    } finally {
      if (mounted) setState(() => _ordering = false);
    }
  }

  void _say(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
          backgroundColor: CorsoColors.ink,
        ),
      );
  }

  List<CarrierOffer> get _sorted => [...?_list?.offers]
    ..sort(
      (a, b) => switch (_sort) {
        OfferSort.price => a.price.compareTo(b.price),
        // Les transporteurs pas encore notés passent en dernier.
        OfferSort.rating => (b.rating ?? 0).compareTo(a.rating ?? 0),
        OfferSort.pickup => a.pickupMinutes.compareTo(b.pickupMinutes),
      },
    );

  @override
  Widget build(BuildContext context) {
    final list = _list;
    final offers = _sorted;
    final chosen = offers.where((o) => o.id == _choice).firstOrNull;
    final bigText = MediaQuery.textScalerOf(context).scale(10) > 13;
    // Course programmée : le temps d'arrivée « maintenant » n'a pas de sens.
    final now = draft.scheduledAt == null;
    final payLater = Text(
      'Vous payez au chargement, pas maintenant.',
      textAlign: bigText ? TextAlign.start : TextAlign.center,
      style: CorsoFonts.manrope(size: 15, color: CorsoColors.asphalt),
    );
    return Scaffold(
      backgroundColor: CorsoColors.background,
      appBar: AppBar(
        backgroundColor: CorsoColors.surface,
        surfaceTintColor: Colors.transparent,
        foregroundColor: CorsoColors.navy,
        centerTitle: false,
        leading: IconButton(
          onPressed: () => context.pop(),
          tooltip: 'Retour à votre demande',
          icon: const Icon(Icons.arrow_back_ios_new_rounded),
        ),
        title: Text(switch (offers.length) {
          0 => 'Offres',
          1 => '1 offre',
          final n => '$n offres',
        }, style: CorsoFonts.saira(size: 22, color: CorsoColors.navy)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          Text(
            '${draft.pickupLabel} → ${draft.destination!.name}',
            style: CorsoFonts.manrope(
              size: 17,
              weight: FontWeight.w800,
              color: CorsoColors.navy,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            [?list?.kmLabel, draft.summary].join(' · '),
            style: CorsoFonts.manrope(size: 15, color: CorsoColors.asphalt),
          ),
          if (_error != null)
            _Notice(
              icon: Icons.wifi_off_rounded,
              title: 'Offres indisponibles',
              text: _error!,
              actionKey: const Key('offers-retry'),
              action: 'Réessayer',
              onAction: _load,
            )
          else if (list == null)
            Padding(
              padding: const EdgeInsets.only(top: 72),
              child: Semantics(
                liveRegion: true,
                child: Column(
                  children: [
                    const CircularProgressIndicator(color: CorsoColors.orange),
                    const SizedBox(height: 18),
                    Text(
                      'Nous demandons leurs prix aux transporteurs…',
                      textAlign: TextAlign.center,
                      style: CorsoFonts.manrope(
                        size: 16,
                        color: CorsoColors.asphalt,
                      ),
                    ),
                  ],
                ),
              ),
            )
          else if (offers.isEmpty) ...[
            _Notice(
              icon: Icons.local_shipping_outlined,
              title: 'Aucun transporteur disponible',
              text:
                  'Personne n\'est libre près du chargement avec ce véhicule. '
                  'Réessayez dans un moment, ou programmez votre course.',
              actionKey: const Key('offers-edit'),
              action: 'Modifier ma demande',
              onAction: () => context.pop(),
            ),
            // Personne de libre : un devis laisse les transporteurs répondre
            // plus tard.
            Center(
              child: TextButton(
                key: const Key('ask-quote-empty'),
                onPressed: () => context.push('/devis'),
                style: TextButton.styleFrom(
                  foregroundColor: CorsoColors.orangeDark,
                  minimumSize: const Size(48, 48),
                  textStyle: CorsoFonts.manrope(
                    size: 16,
                    weight: FontWeight.w700,
                  ),
                ),
                child: const Text('Demander un devis'),
              ),
            ),
          ] else ...[
            if (bigText) ...[const SizedBox(height: 8), payLater],
            const SizedBox(height: 16),
            if (offers.length > 1) ...[
              _SortControl(
                values: [
                  OfferSort.price,
                  OfferSort.rating,
                  if (now) OfferSort.pickup,
                ],
                value: _sort,
                onChanged: (s) => setState(() => _sort = s),
              ),
              const SizedBox(height: 14),
            ],
            for (final o in offers) ...[
              _OfferCard(
                key: Key('offer-${o.name}'),
                offer: o,
                freeWaitingMinutes: list.freeWaitingMinutes,
                showPickup: now,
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
              onPressed: () => context.push('/devis'),
              style: TextButton.styleFrom(
                foregroundColor: CorsoColors.orangeDark,
                minimumSize: const Size(48, 48),
                textStyle: CorsoFonts.manrope(
                  size: 16,
                  weight: FontWeight.w700,
                ),
              ),
              child: const Text('Demander un devis'),
            ),
          ],
        ],
      ),
      bottomNavigationBar: offers.isEmpty
          ? null
          : DecoratedBox(
              decoration: BoxDecoration(
                color: CorsoColors.surface,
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
                        key: const Key('order-button'),
                        onPressed: chosen == null || _ordering
                            ? null
                            : () => _order(chosen),
                        child: _ordering
                            ? SizedBox.square(
                                dimension: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                  color: CorsoColors.onDisabled,
                                ),
                              )
                            : Text(
                                chosen == null
                                    ? 'Choisissez une offre'
                                    : 'Choisir ${chosen.shortName} · '
                                          '${formatFcfa(chosen.price)}',
                                textAlign: TextAlign.center,
                              ),
                      ),
                      // En grand texte, la place va aux offres : la phrase
                      // est alors en haut de la liste.
                      if (!bigText) ...[const SizedBox(height: 8), payLater],
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}

/// Pas d'offres à montrer : pourquoi, et quoi faire.
class _Notice extends StatelessWidget {
  const _Notice({
    required this.icon,
    required this.title,
    required this.text,
    required this.actionKey,
    required this.action,
    required this.onAction,
  });

  final IconData icon;
  final String title;
  final String text;
  final Key actionKey;
  final String action;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 56, 8, 0),
      child: Column(
        children: [
          Icon(icon, size: 44, color: CorsoColors.orangeDark),
          const SizedBox(height: 14),
          Text(
            title,
            textAlign: TextAlign.center,
            style: CorsoFonts.manrope(
              size: 19,
              weight: FontWeight.w800,
              color: CorsoColors.navy,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            text,
            textAlign: TextAlign.center,
            style: CorsoFonts.manrope(
              size: 16,
              color: CorsoColors.asphalt,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 22),
          FilledButton(
            key: actionKey,
            onPressed: onAction,
            child: Text(action),
          ),
        ],
      ),
    );
  }
}

/// Contrôle segmenté : « Trier par ».
class _SortControl extends StatelessWidget {
  const _SortControl({
    required this.values,
    required this.value,
    required this.onChanged,
  });

  final List<OfferSort> values;
  final OfferSort value;
  final ValueChanged<OfferSort> onChanged;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Trier les offres',
      container: true,
      explicitChildNodes: true,
      child: Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: CorsoColors.fill,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            for (final s in values)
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
                        // Comme iOS : en sombre, le segment choisi est plus clair que le rail.
                        color: s == value
                            ? (CorsoColors.isDark
                                  ? const Color(0xFF3A4757)
                                  : CorsoColors.surface)
                            : null,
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
    required this.freeWaitingMinutes,
    required this.showPickup,
    required this.selected,
    required this.onTap,
  });

  final CarrierOffer offer;
  final int freeWaitingMinutes;
  final bool showPickup;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final o = offer;
    final rating = o.ratingLabel;
    final secondary = CorsoFonts.manrope(
      size: 15,
      color: CorsoColors.asphalt,
      height: 1.35,
    );
    final price = Text(
      formatFcfa(o.price),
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
        color: CorsoColors.surface,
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
                            [
                              o.vehicle.label,
                              if (showPickup) 'dans ${o.pickupMinutes} min',
                            ].join(' · '),
                            style: secondary.copyWith(color: CorsoColors.navy),
                          ),
                          if (rating == null)
                            Text('Nouveau sur CORSO', style: secondary)
                          else
                            Text.rich(
                              TextSpan(
                                children: [
                                  WidgetSpan(
                                    alignment: PlaceholderAlignment.middle,
                                    child: Icon(
                                      Icons.star_rounded,
                                      size: 18,
                                      color: CorsoColors.orangeDark,
                                    ),
                                  ),
                                  TextSpan(
                                    text: ' $rating · ${o.trips} courses',
                                  ),
                                ],
                              ),
                              semanticsLabel:
                                  'Note $rating sur 5, ${o.trips} courses',
                              style: secondary,
                            ),
                        ],
                      ),
                    ),
                    if (selected)
                      Icon(
                        Icons.check_circle_rounded,
                        color: CorsoColors.orangeDark,
                      ),
                  ],
                ),
                if (selected) ...[
                  Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Divider(height: 1, color: CorsoColors.border),
                  ),
                  _Line('Transport', formatFcfa(o.transport)),
                  if (o.handling > 0)
                    _Line('Manutention', formatFcfa(o.handling)),
                  if (o.waitingPer15Min > 0)
                    _Line(
                      'Attente après $freeWaitingMinutes min',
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
