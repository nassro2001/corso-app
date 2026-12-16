import 'package:corso_core/corso_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../widgets/adaptive.dart';
import '../widgets/fade_slide_in.dart';
import '../order/order_draft.dart';
import '../order/trip.dart';
import 'course_sheet.dart';
import 'vehicle_visuals.dart';

/// Onglet « Courses » : les commandes du client, en cours puis passées.
class CoursesTab extends StatefulWidget {
  const CoursesTab({
    super.key,
    required this.courses,
    required this.bottomInset,
    required this.onOrder,
    this.quotes,
    this.refresh = 0,
    this.trip,
  });

  final CourseService courses;

  /// Demandes de devis encore ouvertes, en tête de liste.
  final QuoteService? quotes;

  /// Place laissée en bas pour la barre de navigation flottante.
  final double bottomInset;

  /// « Commander un camion » quand la liste est vide.
  final VoidCallback onOrder;

  /// Change à chaque ouverture de l'onglet : la liste est rechargée.
  final int refresh;

  /// Course suivie par l'appli (pour la rouvrir depuis la liste).
  final TripController? trip;

  @override
  State<CoursesTab> createState() => _CoursesTabState();
}

class _CoursesTabState extends State<CoursesTab> {
  List<Course>? _courses;
  List<QuoteRequest> _quotes = const [];
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(CoursesTab old) {
    super.didUpdateWidget(old);
    if (old.refresh != widget.refresh) _load();
  }

  /// Déjà livrée sur ce téléphone (le serveur l'apprendra du transporteur).
  bool _deliveredHere(Course c) =>
      (widget.trip?.follows(c.id) ?? false) &&
      widget.trip!.phase == TripPhase.delivered;

  bool _isOngoing(Course c) => c.state.isActive && !_deliveredHere(c);

  Future<void> _load() async {
    // Devis : une erreur ne cache pas la liste des courses.
    final quotes = widget.quotes?.mine().then<List<QuoteRequest>?>(
      (l) => l,
      onError: (Object _) => null,
    );
    try {
      final courses = await widget.courses.mine();
      final open = await quotes;
      if (mounted) {
        setState(() {
          // En cours d'abord (ordre du serveur conservé dans chaque groupe).
          _courses = [
            ...courses.where(_isOngoing),
            ...courses.where((c) => !_isOngoing(c)),
          ];
          if (open != null) {
            _quotes = [
              for (final q in open)
                if (q.state == QuoteState.open) q,
            ];
          }
          _error = null;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _withdraw(QuoteRequest q) async {
    final ok = await confirm(
      context,
      title: 'Retirer cette demande ?',
      message:
          'Les transporteurs ne pourront plus y répondre. '
          'Vous pourrez en envoyer une nouvelle.',
      confirmLabel: 'Retirer',
      destructive: true,
    );
    if (!ok || !mounted) return;
    try {
      await widget.quotes!.withdraw(q.id);
    } on ApiException catch (e) {
      if (e.code != 'DEVIS_CLOS' && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.message),
            behavior: SnackBarBehavior.floating,
            backgroundColor: CorsoColors.ink,
          ),
        );
        return;
      }
    }
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final courses = _courses;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: CorsoColors.isDark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      child: ColoredBox(
        color: CorsoColors.background,
        child: RefreshIndicator(
          color: CorsoColors.orange,
          onRefresh: _load,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(20, 20, 20, widget.bottomInset),
            children: [
              Text(
                'Vos courses',
                style: CorsoFonts.saira(size: 28, color: CorsoColors.navy),
              ),
              const SizedBox(height: 16),
              if (_error != null && courses == null)
                _Message(
                  icon: Icons.wifi_off_rounded,
                  title: 'Liste indisponible',
                  text: _error!,
                  action: TextButton(
                    onPressed: _load,
                    child: const Text('Réessayer'),
                  ),
                )
              else if (courses == null)
                const Padding(
                  padding: EdgeInsets.only(top: 48),
                  child: Center(
                    child: CircularProgressIndicator(color: CorsoColors.orange),
                  ),
                )
              else if (courses.isEmpty && _quotes.isEmpty)
                _Message(
                  icon: Icons.local_shipping_outlined,
                  title: 'Aucune commande pour l\'instant',
                  text:
                      'Vos commandes en cours et passées apparaîtront ici, '
                      'avec leur code de livraison.',
                  action: FilledButton(
                    key: const Key('courses-order'),
                    onPressed: widget.onOrder,
                    child: const Text('Commander un camion'),
                  ),
                )
              else ...[
                for (final q in _quotes)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _QuoteCard(quote: q, onWithdraw: () => _withdraw(q)),
                  ),
                for (final (i, c) in courses.indexed)
                  FadeSlideIn(
                    delay: FadeSlideIn.step(i),
                    offset: 10,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _CourseCard(
                        course: c,
                        ongoing: _isOngoing(c),
                        label: (widget.trip?.follows(c.id) ?? false)
                            ? widget.trip!.stateLabel
                            : null,
                        onTap: () => showCourseSheet(
                          context,
                          course: c,
                          courses: widget.courses,
                          trip: widget.trip,
                          onChanged: _load,
                        ),
                      ),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _CourseCard extends StatelessWidget {
  const _CourseCard({
    required this.course,
    required this.onTap,
    required this.ongoing,
    this.label,
  });

  /// Encadrée en orange tant qu'elle n'est pas terminée.
  final bool ongoing;

  /// Étape vue par l'appli, si elle en sait plus que le serveur.
  final String? label;

  final Course course;
  final VoidCallback onTap;

  static const _days = ['lun.', 'mar.', 'mer.', 'jeu.', 'ven.', 'sam.', 'dim.'];

  static String _when(DateTime at) {
    final d = at.toLocal();
    final now = DateTime.now();
    final days = DateTime(
      d.year,
      d.month,
      d.day,
    ).difference(DateTime(now.year, now.month, now.day)).inDays;
    final day = switch (days) {
      0 => 'Aujourd\'hui',
      -1 => 'Hier',
      1 => 'Demain',
      _ =>
        '${_days[d.weekday - 1]} ${d.day}/${d.month.toString().padLeft(2, '0')}',
    };
    return '$day · ${d.hour.toString().padLeft(2, '0')}:'
        '${d.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final c = course;
    final active = ongoing;
    final (chipBg, chipFg) = courseStateColors(
      c.state.isActive && !ongoing ? CourseState.delivered : c.state,
    );
    // Toute la carte s'ouvre : détail, code, suivi ou annulation.
    return Material(
      color: CorsoColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: active ? CorsoColors.orange : CorsoColors.border,
          width: 2,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: Key('course-${c.id}'),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: _content(c, active, chipBg, chipFg),
        ),
      ),
    );
  }

  Widget _content(Course c, bool active, Color chipBg, Color chipFg) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 48,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: CorsoColors.background,
                borderRadius: BorderRadius.circular(12),
              ),
              child: VehicleIcon(
                category: c.vehicle,
                width: 36,
                color: active ? CorsoColors.orangeDark : CorsoColors.navy,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    c.dropoff.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: CorsoFonts.manrope(
                      size: 15,
                      weight: FontWeight.w700,
                      color: CorsoColors.navy,
                    ),
                  ),
                  Text(
                    [
                      ?c.carrierName,
                      _when(c.scheduledAt ?? c.createdAt),
                    ].join(' · '),
                    style: CorsoFonts.manrope(
                      size: 13,
                      color: CorsoColors.asphalt,
                    ),
                  ),
                ],
              ),
            ),
            Text(
              formatFcfa(c.price),
              style: CorsoFonts.saira(size: 16, color: CorsoColors.navy),
            ),
          ],
        ),
        const SizedBox(height: 12),
        // Statut à gauche, code de livraison à droite ; passe à la ligne
        // si l'écran est étroit ou le texte agrandi.
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 6,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: chipBg,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                label ?? c.state.label,
                style: CorsoFonts.manrope(
                  size: 12,
                  weight: FontWeight.w700,
                  color: chipFg,
                ),
              ),
            ),
            if (active)
              Text.rich(
                TextSpan(
                  text: 'Code de livraison ',
                  children: [
                    TextSpan(
                      text: c.deliveryCode,
                      style: CorsoFonts.manrope(
                        size: 13,
                        weight: FontWeight.w800,
                        color: CorsoColors.navy,
                        letterSpacing: 1.5,
                      ),
                    ),
                  ],
                ),
                style: CorsoFonts.manrope(size: 13, color: CorsoColors.asphalt),
              ),
          ],
        ),
      ],
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({
    required this.icon,
    required this.title,
    required this.text,
    required this.action,
  });

  final IconData icon;
  final String title;
  final String text;
  final Widget action;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 40),
      child: Column(
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: CorsoColors.orangeSoft,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Icon(icon, color: CorsoColors.orangeDark, size: 34),
          ),
          const SizedBox(height: 18),
          Text(
            title,
            textAlign: TextAlign.center,
            style: CorsoFonts.manrope(
              size: 18,
              weight: FontWeight.w800,
              color: CorsoColors.navy,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            text,
            textAlign: TextAlign.center,
            style: CorsoFonts.manrope(
              size: 14,
              color: CorsoColors.asphalt,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 20),
          action,
        ],
      ),
    );
  }
}

/// Demande de devis en attente : les transporteurs n'ont pas encore répondu.
class _QuoteCard extends StatelessWidget {
  const _QuoteCard({required this.quote, required this.onWithdraw});

  final QuoteRequest quote;
  final VoidCallback onWithdraw;

  @override
  Widget build(BuildContext context) {
    final q = quote;
    final details = [
      q.goods.shortLabel,
      q.trips == 1 ? '1 trajet' : '${q.trips} trajets',
      q.scheduledAt == null ? 'dès que possible' : formatWhen(q.scheduledAt!),
    ].join(' · ');
    return Container(
      key: Key('quote-${q.id}'),
      padding: const EdgeInsets.fromLTRB(16, 14, 8, 8),
      decoration: BoxDecoration(
        color: CorsoColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: CorsoColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.request_quote_outlined,
                size: 20,
                color: CorsoColors.orangeDark,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Devis demandé · ${q.state.label}',
                  style: CorsoFonts.manrope(
                    size: 15,
                    weight: FontWeight.w700,
                    color: CorsoColors.orangeDark,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Text(
              'Vers ${q.dropoffName}',
              style: CorsoFonts.manrope(
                size: 17,
                weight: FontWeight.w800,
                color: CorsoColors.navy,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Text(
              details,
              style: CorsoFonts.manrope(size: 15, color: CorsoColors.asphalt),
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              key: Key('quote-withdraw-${q.id}'),
              onPressed: onWithdraw,
              style: TextButton.styleFrom(
                minimumSize: const Size(64, 44),
                foregroundColor: CorsoColors.error,
              ),
              child: const Text('Retirer la demande'),
            ),
          ),
        ],
      ),
    );
  }
}
