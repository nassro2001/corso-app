import 'dart:async';

import 'package:corso_core/corso_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../home/vehicle_visuals.dart';
import '../widgets/fade_slide_in.dart';
import 'order_draft.dart';
import 'trip.dart';

/// Écran 7 : prix fixe. Le serveur calcule le prix de chaque véhicule
/// (devis valable 15 min) ; choix du véhicule, du moment, des
/// manutentionnaires, puis « Commander ».
class QuoteScreen extends StatefulWidget {
  const QuoteScreen({
    super.key,
    required this.draft,
    required this.quotes,
    required this.auth,
    required this.trip,
    required this.courses,
  });

  final OrderDraft draft;
  final QuoteService quotes;
  final CourseService courses;
  final AuthService auth;
  final TripController trip;

  @override
  State<QuoteScreen> createState() => _QuoteScreenState();
}

class _QuoteScreenState extends State<QuoteScreen> {
  Quote? _quote;
  String? _error;
  bool _loading = false;

  /// Commande en cours d'envoi.
  bool _ordering = false;
  Timer? _debounce;

  /// Dernière demande envoyée : une réponse plus ancienne est ignorée.
  int _request = 0;

  OrderDraft get draft => widget.draft;

  @override
  void initState() {
    super.initState();
    draft.addListener(_onDraftChanged);
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    draft.removeListener(_onDraftChanged);
    super.dispose();
  }

  void _onDraftChanged() {
    // Seuls les manutentionnaires changent le prix : nouveau devis, après
    // un court délai pour regrouper les appuis rapides sur + / −.
    if (_quote == null || _quote!.handlers == draft.handlers) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), _load);
    if (!_loading) setState(() => _loading = true);
  }

  Future<void> _load() async {
    final request = ++_request;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final quote = await widget.quotes.quote(
        from: draft.pickup,
        to: draft.destination!.position!,
        handlers: draft.handlers,
      );
      if (!mounted || request != _request) return;
      setState(() {
        _quote = quote;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted || request != _request) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    }
  }

  Future<void> _order() async {
    final quote = _quote;
    if (quote == null || _loading || _ordering) return;
    if (quote.isExpired) {
      // Devis de plus de 15 min : on recalcule avant de commander.
      await _load();
      return;
    }
    setState(() => _ordering = true);
    try {
      // Aucun paiement ici : la commande part en recherche de transporteur,
      // au prix du devis (le serveur ne prend jamais le prix de l'appli).
      final course = await widget.courses.order(
        quote: quote,
        vehicle: draft.vehicle,
        pickupLabel: draft.pickupLabel,
        destination: draft.destination!,
        landmark: draft.landmark,
        scheduledAt: draft.scheduledAt,
      );
      if (!mounted) return;
      draft.quoteId = quote.id;
      widget.trip.start(
        draft,
        course.price,
        courseId: course.id,
        deliveryCode: course.deliveryCode,
      );
      context.push('/recherche');
      // Un devis ne sert qu'une fois : un nouveau est prêt si le client
      // revient (annulation).
      _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(e.message),
            behavior: SnackBarBehavior.floating,
            backgroundColor: CorsoColors.navy,
          ),
        );
      if (e.code == 'DEVIS_EXPIRE' || e.code == 'DEVIS_DEJA_UTILISE') _load();
    } finally {
      if (mounted) setState(() => _ordering = false);
    }
  }

  void _notYet(BuildContext context, String what) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('$what arrive à la prochaine étape.'),
          behavior: SnackBarBehavior.floating,
          backgroundColor: CorsoColors.navy,
        ),
      );
  }

  Future<void> _pickSchedule(BuildContext context) async {
    final now = DateTime.now();
    final initial =
        draft.scheduledAt ?? DateTime(now.year, now.month, now.day + 1, 8);
    final day = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 30)),
      helpText: 'Jour du chargement',
      cancelText: 'Annuler',
      confirmText: 'Suivant',
    );
    if (day == null || !context.mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
      helpText: 'Heure du chargement',
      cancelText: 'Annuler',
      confirmText: 'Valider',
    );
    if (time == null) return;
    draft.scheduledAt = DateTime(
      day.year,
      day.month,
      day.day,
      time.hour,
      time.minute,
    );
  }

  @override
  Widget build(BuildContext context) {
    final place = draft.destination!;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: CorsoColors.background,
        body: ListenableBuilder(
          listenable: draft,
          builder: (context, _) {
            final quote = _quote;
            // Pendant un recalcul, les anciens prix restent affichés mais
            // on ne peut pas commander.
            final ready = quote != null && !_loading;
            var i = 0;
            Widget item(Widget child) => FadeSlideIn(
              delay: FadeSlideIn.step(i++),
              offset: 12,
              child: child,
            );

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Header(place: place, quote: quote, pickup: draft.pickupLabel),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                    children: [
                      if (_error != null)
                        _QuoteError(message: _error!, onRetry: _load),
                      item(const _SectionTitle('Véhicule')),
                      for (final v in VehicleCategory.values) ...[
                        item(
                          _VehicleOption(
                            key: Key('quote-${v.apiValue}'),
                            category: v,
                            price: quote?.priceFor(v),
                            updating: _loading,
                            recommended: v == VehicleCategory.truck3_5t,
                            selected: v == draft.vehicle,
                            onTap: () {
                              HapticFeedback.selectionClick();
                              draft.vehicle = v;
                            },
                          ),
                        ),
                        const SizedBox(height: 8),
                      ],
                      const SizedBox(height: 10),
                      item(const _SectionTitle('Quand ?')),
                      item(
                        _When(
                          scheduledAt: draft.scheduledAt,
                          onNow: () => draft.scheduledAt = null,
                          onLater: () {
                            if (draft.scheduledAt == null) {
                              final n = DateTime.now();
                              draft.scheduledAt = DateTime(
                                n.year,
                                n.month,
                                n.day + 1,
                                8,
                              );
                            }
                          },
                          onChange: () => _pickSchedule(context),
                        ),
                      ),
                      const SizedBox(height: 18),
                      item(
                        _Handlers(
                          count: draft.handlers,
                          unitPrice: quote?.handlingPerPerson[draft.vehicle],
                          onMinus: () => draft.handlers = draft.handlers - 1,
                          onPlus: () => draft.handlers = draft.handlers + 1,
                        ),
                      ),
                    ],
                  ),
                ),
                _Footer(
                  total: quote?.priceFor(draft.vehicle),
                  enabled: ready && !_ordering,
                  loading: _loading || _ordering,
                  payer: widget.auth.verifiedContact,
                  onChangePayment: () =>
                      _notYet(context, 'Le choix du moyen de paiement'),
                  onOrder: _order,
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Devis impossible (réseau, hors zone…) : message et nouvel essai.
class _QuoteError extends StatelessWidget {
  const _QuoteError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
      decoration: BoxDecoration(
        color: const Color(0xFFFDECEC),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline_rounded, color: CorsoColors.error),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: CorsoFonts.manrope(size: 14, color: CorsoColors.navy),
            ),
          ),
          TextButton(
            key: const Key('quote-retry'),
            onPressed: onRetry,
            style: TextButton.styleFrom(
              foregroundColor: CorsoColors.orangeDark,
              minimumSize: const Size(48, 48),
            ),
            child: const Text('Réessayer'),
          ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.place,
    required this.quote,
    required this.pickup,
  });

  /// Texte du point de chargement.
  final String pickup;

  final Place place;

  /// Distance et durée du devis ; estimation du lieu en attendant.
  final Quote? quote;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final bold = CorsoFonts.manrope(
      size: 14,
      weight: FontWeight.w700,
      color: CorsoColors.navy,
    );
    return Container(
      color: Colors.white,
      padding: EdgeInsets.fromLTRB(8, top + 8, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconButton(
                onPressed: () => context.pop(),
                tooltip: 'Retour à l\'adresse',
                style: IconButton.styleFrom(
                  minimumSize: const Size.square(48),
                  foregroundColor: CorsoColors.navy,
                ),
                icon: const Icon(Icons.arrow_back_ios_new_rounded),
              ),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  'Votre prix fixe',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: CorsoFonts.saira(size: 24, color: CorsoColors.navy),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            margin: const EdgeInsets.only(left: 12),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: CorsoColors.background,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                Column(
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: const BoxDecoration(
                        color: CorsoColors.orange,
                        shape: BoxShape.circle,
                      ),
                    ),
                    Container(
                      width: 2,
                      height: 14,
                      margin: const EdgeInsets.symmetric(vertical: 3),
                      color: const Color(0xFFC9C6C0),
                    ),
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: CorsoColors.navy,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        pickup,
                        style: bold,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        place.name,
                        style: bold,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(quote?.kmLabel ?? place.kmLabel, style: bold),
                    const SizedBox(height: 2),
                    Text(
                      quote?.minutesLabel ?? place.minutesLabel,
                      style: CorsoFonts.manrope(
                        size: 13,
                        color: CorsoColors.asphalt,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text,
        style: CorsoFonts.manrope(
          size: 16,
          weight: FontWeight.w800,
          color: CorsoColors.navy,
        ),
      ),
    );
  }
}

class _VehicleOption extends StatelessWidget {
  const _VehicleOption({
    super.key,
    required this.category,
    required this.price,
    required this.updating,
    required this.recommended,
    required this.selected,
    required this.onTap,
  });

  final VehicleCategory category;

  /// `null` : devis en cours de calcul.
  final int? price;

  /// Recalcul en cours : le prix affiché est l'ancien.
  final bool updating;
  final bool recommended;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label:
          '${category.quoteName}, '
          '${price == null ? 'prix en cours de calcul' : formatFcfa(price!)}'
          '${recommended ? ', conseillé' : ''}',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          constraints: const BoxConstraints(minHeight: 68),
          padding: const EdgeInsets.fromLTRB(10, 10, 14, 10),
          decoration: BoxDecoration(
            color: selected ? CorsoColors.orangeSoft : Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected ? CorsoColors.orange : CorsoColors.border,
              width: 2,
            ),
          ),
          child: Row(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 52,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: selected ? Colors.white : CorsoColors.background,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: VehicleIcon(
                  category: category,
                  width: 40,
                  color: selected ? CorsoColors.orange : CorsoColors.navy,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      category.quoteName,
                      style: CorsoFonts.manrope(
                        size: 15,
                        weight: FontWeight.w700,
                        color: CorsoColors.navy,
                      ),
                    ),
                    Text(
                      category.useCase,
                      style: CorsoFonts.manrope(
                        size: 13,
                        color: CorsoColors.asphalt,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (price == null)
                    Container(
                      width: 76,
                      height: 18,
                      margin: const EdgeInsets.symmetric(vertical: 3),
                      decoration: BoxDecoration(
                        color: CorsoColors.background,
                        borderRadius: BorderRadius.circular(6),
                      ),
                    )
                  else
                    AnimatedOpacity(
                      opacity: updating ? 0.4 : 1,
                      duration: const Duration(milliseconds: 150),
                      child: Text(
                        formatFcfa(price!),
                        style: CorsoFonts.saira(
                          size: 17,
                          color: CorsoColors.navy,
                        ),
                      ),
                    ),
                  if (recommended)
                    Text(
                      'CONSEILLÉ',
                      style: CorsoFonts.manrope(
                        size: 11,
                        weight: FontWeight.w800,
                        color: CorsoColors.orangeDark,
                        letterSpacing: 0.4,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _When extends StatelessWidget {
  const _When({
    required this.scheduledAt,
    required this.onNow,
    required this.onLater,
    required this.onChange,
  });

  final DateTime? scheduledAt;
  final VoidCallback onNow;
  final VoidCallback onLater;
  final VoidCallback onChange;

  static const _days = ['lun.', 'mar.', 'mer.', 'jeu.', 'ven.', 'sam.', 'dim.'];

  String _label(DateTime d) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final diff = DateTime(d.year, d.month, d.day).difference(today).inDays;
    final day = switch (diff) {
      0 => 'Aujourd\'hui',
      1 => 'Demain',
      _ =>
        '${_days[d.weekday - 1]} ${d.day}/${d.month.toString().padLeft(2, '0')}',
    };
    final time =
        '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
    return '$day · $time';
  }

  @override
  Widget build(BuildContext context) {
    final later = scheduledAt != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: _Segment(label: 'Maintenant', on: !later, onTap: onNow),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _Segment(label: 'Programmer', on: later, onTap: onLater),
            ),
          ],
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: later
              ? Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Container(
                    padding: const EdgeInsets.only(left: 14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: CorsoColors.border, width: 2),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            _label(scheduledAt!),
                            style: CorsoFonts.manrope(
                              size: 15,
                              weight: FontWeight.w700,
                              color: CorsoColors.navy,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: onChange,
                          style: TextButton.styleFrom(
                            minimumSize: const Size(48, 48),
                            foregroundColor: CorsoColors.orangeDark,
                            textStyle: CorsoFonts.manrope(
                              size: 14,
                              weight: FontWeight.w700,
                            ),
                          ),
                          child: const Text('Changer'),
                        ),
                      ],
                    ),
                  ),
                )
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }
}

class _Segment extends StatelessWidget {
  const _Segment({required this.label, required this.on, required this.onTap});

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
          duration: const Duration(milliseconds: 200),
          height: 48,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: on ? CorsoColors.navy : Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: on ? CorsoColors.navy : CorsoColors.border,
              width: 2,
            ),
          ),
          child: Text(
            label,
            style: CorsoFonts.manrope(
              size: 15,
              weight: FontWeight.w700,
              color: on ? Colors.white : CorsoColors.navy,
            ),
          ),
        ),
      ),
    );
  }
}

class _Handlers extends StatelessWidget {
  const _Handlers({
    required this.count,
    required this.unitPrice,
    required this.onMinus,
    required this.onPlus,
  });

  final int count;

  /// `null` tant que le devis n'est pas arrivé.
  final int? unitPrice;
  final VoidCallback onMinus;
  final VoidCallback onPlus;

  @override
  Widget build(BuildContext context) {
    Widget step(IconData icon, String tip, VoidCallback? onTap) => IconButton(
      onPressed: onTap,
      tooltip: tip,
      style: IconButton.styleFrom(
        minimumSize: const Size.square(44),
        backgroundColor: CorsoColors.orangeSoft,
        foregroundColor: CorsoColors.orangeDark,
        disabledBackgroundColor: CorsoColors.background,
        disabledForegroundColor: const Color(0xFFA9A7A3),
      ),
      icon: Icon(icon, size: 20),
    );

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: CorsoColors.border, width: 2),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Manutentionnaires',
                  style: CorsoFonts.manrope(
                    size: 15,
                    weight: FontWeight.w700,
                    color: CorsoColors.navy,
                  ),
                ),
                Text(
                  unitPrice == null
                      ? 'Chargement et déchargement'
                      : '+ ${formatFcfa(unitPrice!)} par personne',
                  style: CorsoFonts.manrope(
                    size: 13,
                    color: CorsoColors.asphalt,
                  ),
                ),
              ],
            ),
          ),
          step(
            Icons.remove_rounded,
            'Retirer un manutentionnaire',
            count > 0 ? onMinus : null,
          ),
          SizedBox(
            width: 32,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 180),
              transitionBuilder: (child, a) =>
                  ScaleTransition(scale: a, child: child),
              child: Text(
                '$count',
                key: ValueKey(count),
                textAlign: TextAlign.center,
                style: CorsoFonts.saira(size: 20, color: CorsoColors.navy),
              ),
            ),
          ),
          step(
            Icons.add_rounded,
            'Ajouter un manutentionnaire',
            count < OrderDraft.maxHandlers ? onPlus : null,
          ),
        ],
      ),
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer({
    required this.total,
    required this.enabled,
    required this.loading,
    required this.payer,
    required this.onChangePayment,
    required this.onOrder,
  });

  /// `null` : devis en cours de calcul.
  final int? total;
  final bool enabled;
  final bool loading;
  final String? payer;
  final VoidCallback onChangePayment;
  final VoidCallback onOrder;

  /// « 07 •• •• 56 » : on ne montre pas tout le numéro.
  static String? _masked(String? contact) {
    if (contact == null || !RegExp(r'^\d{10}$').hasMatch(contact)) return null;
    return '${contact.substring(0, 2)} •• •• ${contact.substring(8)}';
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    final masked = _masked(payer);
    return Container(
      padding: EdgeInsets.fromLTRB(20, 16, 20, bottom + 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        boxShadow: [
          BoxShadow(
            color: CorsoColors.navy.withValues(alpha: 0.12),
            blurRadius: 30,
            offset: const Offset(0, -10),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: onChangePayment,
            borderRadius: BorderRadius.circular(12),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: CorsoColors.orangeSoft,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.smartphone_rounded,
                    color: CorsoColors.orangeDark,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Paiement',
                        style: CorsoFonts.manrope(
                          size: 12,
                          color: CorsoColors.asphalt,
                        ),
                      ),
                      Text(
                        masked == null
                            ? 'Mobile Money'
                            : 'Mobile Money · $masked',
                        style: CorsoFonts.manrope(
                          size: 15,
                          weight: FontWeight.w700,
                          color: CorsoColors.navy,
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 12,
                  ),
                  child: Text(
                    'Changer',
                    style: CorsoFonts.manrope(
                      size: 14,
                      weight: FontWeight.w700,
                      color: CorsoColors.orangeDark,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              const Icon(
                Icons.verified_user_outlined,
                size: 18,
                color: CorsoColors.success,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Prix garanti : pas de négociation avec le chauffeur.',
                  style: CorsoFonts.manrope(
                    size: 13,
                    weight: FontWeight.w600,
                    color: CorsoColors.successText,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: CorsoColors.orange.withValues(alpha: 0.3),
                  blurRadius: 22,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: FilledButton(
              key: const Key('order-button'),
              onPressed: enabled ? onOrder : null,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(58),
                padding: const EdgeInsets.symmetric(horizontal: 20),
              ),
              child: Row(
                children: [
                  const Expanded(child: Text('Commander')),
                  // Le total défile vers sa nouvelle valeur.
                  if (total == null && !loading)
                    Text(
                      '—',
                      style: CorsoFonts.saira(
                        size: 20,
                        color: CorsoColors.onDisabled,
                      ),
                    )
                  else if (total == null)
                    const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: CorsoColors.onDisabled,
                      ),
                    )
                  else
                    TweenAnimationBuilder<double>(
                      tween: Tween(end: total!.toDouble()),
                      duration: const Duration(milliseconds: 350),
                      curve: Curves.easeOutCubic,
                      builder: (context, value, _) => Text(
                        formatFcfa((value / 100).round() * 100),
                        style: CorsoFonts.saira(
                          size: 20,
                          color: CorsoColors.navy,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
