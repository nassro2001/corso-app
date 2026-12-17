import 'package:corso_core/corso_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import 'goods_photos.dart';
import 'order_draft.dart';

/// « Demander un devis » : pour un chargement que les offres immédiates ne
/// couvrent pas (déménagement, plusieurs trajets, machine…).
///
/// Le trajet, la marchandise, le poids, la date et l'aide viennent de
/// « Votre demande » (Apple, Entering data : « pre-gathering as much
/// information as possible ») ; il ne reste qu'à décrire le chargement et
/// à dire combien de trajets il faut.
class QuoteScreen extends StatefulWidget {
  const QuoteScreen({
    super.key,
    required this.draft,
    required this.quotes,
    required this.courses,
    this.photoPicker = systemPhotoPicker,
  });

  final OrderDraft draft;
  final QuoteService quotes;

  /// Envoi des photos de la marchandise.
  final CourseService courses;
  final PhotoPicker photoPicker;

  @override
  State<QuoteScreen> createState() => _QuoteScreenState();
}

class _QuoteScreenState extends State<QuoteScreen> {
  final _description = TextEditingController();
  var _trips = 1;

  /// Véhicule souhaité ; `false` : au choix du transporteur.
  var _keepVehicle = true;
  var _sending = false;
  String? _error;
  QuoteRequest? _sent;

  OrderDraft get draft => widget.draft;

  @override
  void initState() {
    super.initState();
    _description.addListener(() => setState(() => _error = null));
  }

  @override
  void dispose() {
    _description.dispose();
    super.dispose();
  }

  int get _length => _description.text.trim().length;
  bool get _uploading => draft.photos.any((p) => p.uploading);
  bool get _canSend =>
      !_sending && !_uploading && _length >= QuoteDraft.minDescription;

  Future<void> _send() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final sent = await widget.quotes.request(
        QuoteDraft(
          pickupLabel: draft.pickupLabel,
          pickup: draft.pickup,
          dropoff: draft.destination!,
          goods: draft.goods ?? GoodsType.other,
          vehicle: _keepVehicle ? draft.vehicle : null,
          trips: _trips,
          handlers: draft.handlers,
          scheduledAt: draft.scheduledAt,
          description: _description.text.trim(),
          photoIds: draft.photoIds,
        ),
      );
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      setState(() => _sent = sent);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(
        () => _error = switch (e.code) {
          'TROP_DE_DEVIS' => e.message,
          'DATE_PASSEE' =>
            'La date choisie est passée. Revenez à « Votre demande » pour '
                'en choisir une autre.',
          'HORS_ZONE' => "CORSO livre uniquement en Côte d'Ivoire.",
          'PHOTO_INTROUVABLE' =>
            'Une photo a expiré. Retirez-la puis ajoutez-la de nouveau.',
          'RESEAU' => 'Pas de connexion. Vérifiez le réseau et réessayez.',
          _ => 'La demande n\'est pas partie. Réessayez dans un moment.',
        },
      );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  /// Retour à l'accueil, demande terminée : la prochaine commande repart
  /// d'une page blanche.
  void _done() {
    draft.startNew();
    context.go('/accueil');
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: draft,
    builder: (context, _) => _sent == null ? _form(context) : _confirmation(),
  );

  Widget _form(BuildContext context) {
    final vehicle = draft.vehicle;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: CorsoColors.surface,
        surfaceTintColor: Colors.transparent,
        foregroundColor: CorsoColors.navy,
        centerTitle: false,
        leading: IconButton(
          onPressed: () => context.pop(),
          tooltip: 'Retour aux offres',
          icon: const Icon(Icons.arrow_back_ios_new_rounded),
        ),
        title: Text(
          'Demander un devis',
          style: CorsoFonts.saira(size: 22, color: CorsoColors.navy),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        children: [
          Text(
            'Les transporteurs vous répondent avec un prix. Vous comparez, '
            'puis vous choisissez.',
            style: CorsoFonts.manrope(
              size: 17,
              color: CorsoColors.asphalt,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 18),
          _Recap(
            from: draft.pickupLabel,
            to: draft.destination?.name ?? '',
            summary: draft.summary,
          ),
          const SizedBox(height: 26),
          const _Title('Décrivez votre chargement'),
          TextField(
            key: const Key('quote-description'),
            controller: _description,
            minLines: 4,
            maxLines: 8,
            maxLength: QuoteDraft.maxDescription,
            keyboardType: TextInputType.multiline,
            textCapitalization: TextCapitalization.sentences,
            style: CorsoFonts.manrope(size: 17, color: CorsoColors.navy),
            decoration: InputDecoration(
              hintText:
                  'Ex. : déménagement 3 pièces, un frigo, une armoire, '
                  '20 cartons. 2e étage sans ascenseur.',
              hintMaxLines: 3,
              helperText: _length >= QuoteDraft.minDescription
                  ? null
                  : 'Quelques mots suffisent : ce qu\'il faut transporter, '
                        'les étages, ce qui est fragile.',
              helperMaxLines: 3,
              helperStyle: CorsoFonts.manrope(
                size: 15,
                color: CorsoColors.asphalt,
              ),
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: 22),
          const _Title('Combien de trajets ?'),
          _Trips(
            count: _trips,
            onChanged: (n) {
              HapticFeedback.selectionClick();
              setState(() => _trips = n);
            },
          ),
          if (vehicle != null) ...[
            const SizedBox(height: 22),
            const _Title('Véhicule'),
            _Option(
              key: const Key('quote-vehicle-keep'),
              selected: _keepVehicle,
              title: vehicle.label,
              subtitle: 'Celui de votre demande (${vehicle.capacity})',
              onTap: () => setState(() => _keepVehicle = true),
            ),
            const SizedBox(height: 10),
            _Option(
              key: const Key('quote-vehicle-any'),
              selected: !_keepVehicle,
              title: 'Au choix du transporteur',
              subtitle: 'Il propose le véhicule qui convient',
              onTap: () => setState(() => _keepVehicle = false),
            ),
          ],
          const SizedBox(height: 22),
          const _Title('Photos (facultatif)'),
          GoodsPhotosField(
            draft: draft,
            courses: widget.courses,
            picker: widget.photoPicker,
          ),
        ],
      ),
      bottomNavigationBar: DecoratedBox(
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
                if (_error != null) ...[
                  Semantics(
                    liveRegion: true,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: EdgeInsets.only(top: 2),
                          child: Icon(
                            Icons.error_outline_rounded,
                            color: CorsoColors.error,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _error!,
                            key: const Key('quote-error'),
                            style: CorsoFonts.manrope(
                              size: 15,
                              color: CorsoColors.error,
                              weight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                FilledButton(
                  key: const Key('quote-send'),
                  onPressed: _canSend ? _send : null,
                  child: _sending
                      ? SizedBox.square(
                          dimension: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: CorsoColors.surface,
                          ),
                        )
                      : Text(
                          _uploading
                              ? 'Envoi des photos…'
                              : 'Envoyer la demande',
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _confirmation() {
    final q = _sent!;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _done();
      },
      child: Scaffold(
        backgroundColor: CorsoColors.surface,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 32, 24, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Spacer(),
                Center(
                  child: Container(
                    width: 84,
                    height: 84,
                    decoration: BoxDecoration(
                      color: CorsoColors.orangeSoft,
                      borderRadius: BorderRadius.circular(26),
                    ),
                    child: Icon(
                      Icons.request_quote_outlined,
                      color: CorsoColors.orangeDark,
                      size: 40,
                    ),
                  ),
                ),
                const SizedBox(height: 22),
                Semantics(
                  header: true,
                  liveRegion: true,
                  child: Text(
                    'Demande envoyée',
                    key: const Key('quote-sent'),
                    textAlign: TextAlign.center,
                    style: CorsoFonts.saira(size: 28, color: CorsoColors.navy),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'Les transporteurs vont étudier votre chargement '
                  '(${q.trips} trajet${q.trips > 1 ? 's' : ''} vers '
                  '${q.dropoffName}) et vous répondre avec un prix. '
                  'Retrouvez votre demande dans l\'onglet Courses.',
                  textAlign: TextAlign.center,
                  style: CorsoFonts.manrope(
                    size: 17,
                    color: CorsoColors.asphalt,
                    height: 1.45,
                  ),
                ),
                const Spacer(flex: 2),
                FilledButton(
                  key: const Key('quote-done'),
                  onPressed: _done,
                  child: const Text('Terminé'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Le trajet et « Votre demande », en rappel.
class _Recap extends StatelessWidget {
  const _Recap({required this.from, required this.to, required this.summary});

  final String from;
  final String to;
  final String summary;

  @override
  Widget build(BuildContext context) {
    TextStyle style(FontWeight w) =>
        CorsoFonts.manrope(size: 17, weight: w, color: CorsoColors.navy);
    Widget line(IconData icon, Color color, String label, String text) =>
        Semantics(
          label: '$label : $text',
          excludeSemantics: true,
          child: Row(
            children: [
              Icon(icon, size: 20, color: color),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  text,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: style(FontWeight.w700),
                ),
              ),
            ],
          ),
        );
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: CorsoColors.background,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          line(
            Icons.radio_button_checked_rounded,
            CorsoColors.navy,
            'Chargement',
            from,
          ),
          const SizedBox(height: 10),
          line(
            Icons.location_on_rounded,
            CorsoColors.orangeDark,
            'Livraison',
            to,
          ),
          const SizedBox(height: 12),
          Text(
            summary,
            style: CorsoFonts.manrope(size: 15, color: CorsoColors.asphalt),
          ),
        ],
      ),
    );
  }
}

class _Title extends StatelessWidget {
  const _Title(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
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

/// Nombre de trajets : 1 à 20, valeur affichée à côté du « − / + ».
class _Trips extends StatelessWidget {
  const _Trips({required this.count, required this.onChanged});

  final int count;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget step(Key key, IconData icon, String label, int next) => IconButton(
      key: key,
      onPressed: next < 1 || next > QuoteDraft.maxTrips
          ? null
          : () => onChanged(next),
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
          child: Semantics(
            liveRegion: true,
            child: Text(
              count == 1 ? '1 trajet' : '$count trajets',
              key: const Key('quote-trips'),
              style: CorsoFonts.manrope(
                size: 17,
                weight: FontWeight.w700,
                color: CorsoColors.navy,
              ),
            ),
          ),
        ),
        step(
          const Key('quote-trips-less'),
          Icons.remove_rounded,
          'Un trajet de moins',
          count - 1,
        ),
        const SizedBox(width: 12),
        step(
          const Key('quote-trips-more'),
          Icons.add_rounded,
          'Un trajet de plus',
          count + 1,
        ),
      ],
    );
  }
}

/// Choix exclusif : contour épais ET coche quand il est pris.
class _Option extends StatelessWidget {
  const _Option({
    super.key,
    required this.selected,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final bool selected;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    inMutuallyExclusiveGroup: true,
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
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: CorsoFonts.manrope(
                        size: 17,
                        weight: FontWeight.w700,
                        color: CorsoColors.navy,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: CorsoFonts.manrope(
                        size: 15,
                        color: CorsoColors.asphalt,
                      ),
                    ),
                  ],
                ),
              ),
              if (selected)
                Icon(
                  Icons.check_rounded,
                  size: 22,
                  color: CorsoColors.orangeDark,
                ),
            ],
          ),
        ),
      ),
    ),
  );
}
