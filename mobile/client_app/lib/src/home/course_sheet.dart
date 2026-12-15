import 'package:corso_core/corso_core.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../order/order_draft.dart';
import '../order/trip.dart';
import '../order/trip_widgets.dart';
import '../widgets/adaptive.dart';

/// Ouvre une course de la liste : son détail, son code de livraison, et ce
/// qu'on peut encore faire (la suivre, l'annuler). [onChanged] est appelé
/// après une annulation, pour recharger la liste.
Future<void> showCourseSheet(
  BuildContext context, {
  required Course course,
  required CourseService courses,
  TripController? trip,
  VoidCallback? onChanged,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    backgroundColor: Colors.white,
    builder: (_) => _CourseSheet(
      course: course,
      courses: courses,
      trip: trip,
      onChanged: onChanged,
      // Le contexte de la page : la navigation part d'ici, pas de la feuille.
      pageContext: context,
    ),
  );
}

class _CourseSheet extends StatefulWidget {
  const _CourseSheet({
    required this.course,
    required this.courses,
    required this.trip,
    required this.onChanged,
    required this.pageContext,
  });

  final Course course;
  final CourseService courses;
  final TripController? trip;
  final VoidCallback? onChanged;
  final BuildContext pageContext;

  @override
  State<_CourseSheet> createState() => _CourseSheetState();
}

class _CourseSheetState extends State<_CourseSheet> {
  bool _cancelling = false;

  Course get course => widget.course;

  /// La course est celle que l'appli suit (en cours ou livrée) : son étape
  /// réelle est celle de l'appli, pas encore celle du serveur.
  bool get _followed => widget.trip?.follows(course.id) ?? false;

  /// Plus d'annulation une fois payé, même si le serveur ne le sait pas
  /// encore.
  bool get _canCancel =>
      course.state.canCancel && (!_followed || widget.trip!.canCancel);

  void _follow() {
    final trip = widget.trip!;
    final waiting =
        trip.phase == TripPhase.searching || trip.phase == TripPhase.booked;
    Navigator.of(context).pop();
    widget.pageContext.push(waiting ? '/recherche' : '/suivi');
  }

  Future<void> _cancel() async {
    final ok = await confirm(
      context,
      title: 'Annuler la course ?',
      message: "Vous n'avez rien payé : aucun frais ne vous sera demandé.",
      confirmLabel: 'Annuler la course',
      cancelLabel: 'Garder la course',
      destructive: true,
    );
    if (ok != true || !mounted) return;
    setState(() => _cancelling = true);
    try {
      await widget.courses.cancel(course.id);
      if (_followed) widget.trip!.cancel();
      if (!mounted) return;
      Navigator.of(context).pop();
      widget.onChanged?.call();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _cancelling = false);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(e.message),
            behavior: SnackBarBehavior.floating,
            backgroundColor: CorsoColors.navy,
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = course;
    final active = c.state.isActive;
    final when = c.scheduledAt ?? c.createdAt;
    return SingleChildScrollView(
      key: Key('course-sheet-${c.id}'),
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  c.dropoff.name,
                  style: CorsoFonts.saira(
                    size: 24,
                    color: CorsoColors.navy,
                    height: 1.15,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Fermer',
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded),
                color: CorsoColors.asphalt,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerLeft,
            child: _followed
                ? _StateChip(
                    state: widget.trip!.phase == TripPhase.delivered
                        ? CourseState.delivered
                        : c.state,
                    label: widget.trip!.stateLabel,
                  )
                : _StateChip(state: c.state),
          ),
          if (active) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: CorsoColors.background,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 4,
                children: [
                  Text(
                    'Code de livraison',
                    style: CorsoFonts.manrope(
                      size: 15,
                      weight: FontWeight.w700,
                      color: CorsoColors.navy,
                    ),
                  ),
                  DeliveryCodeText(c.deliveryCode),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'À donner au chauffeur à l\'arrivée.',
              style: CorsoFonts.manrope(size: 15, color: CorsoColors.asphalt),
            ),
          ],
          const SizedBox(height: 12),
          _Line(label: 'Chargement', value: c.pickupLabel),
          _Line(
            label: 'Livraison',
            value: [
              c.dropoff.name,
              if (c.landmark.isNotEmpty) c.landmark,
            ].join(' · '),
          ),
          _Line(
            label: c.scheduledAt == null ? 'Commandée' : 'Prévue',
            value: _capitalize(formatWhenLong(when.toLocal())),
          ),
          _Line(
            label: 'Transporteur',
            value: [?c.carrierName, c.vehicle.label].join(' · '),
          ),
          _Line(label: 'Prix', value: formatFcfa(c.price), last: true),
          if (c.cancelReason != null && c.cancelReason!.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                c.cancelReason!,
                style: CorsoFonts.manrope(size: 15, color: CorsoColors.asphalt),
              ),
            ),
          const SizedBox(height: 20),
          if (_followed)
            FilledButton(
              key: const Key('course-follow'),
              onPressed: _follow,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
              ),
              child: const Text('Voir la course'),
            ),
          if (_canCancel) ...[
            if (_followed) const SizedBox(height: 10),
            OutlinedButton(
              key: const Key('course-cancel'),
              onPressed: _cancelling ? null : _cancel,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                foregroundColor: CorsoColors.error,
                side: const BorderSide(color: CorsoColors.border, width: 2),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              child: _cancelling
                  ? const SizedBox.square(
                      dimension: 22,
                      child: CircularProgressIndicator(strokeWidth: 2.5),
                    )
                  : const Text('Annuler la course'),
            ),
          ],
        ],
      ),
    );
  }

  static String _capitalize(String s) =>
      s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
}

/// Statut d'une course, en pastille de couleur.
class _StateChip extends StatelessWidget {
  const _StateChip({required this.state, this.label});

  final CourseState state;

  /// Étape vue par l'appli, si elle en sait plus que le serveur.
  final String? label;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = courseStateColors(state);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label ?? state.label,
        style: CorsoFonts.manrope(size: 13, weight: FontWeight.w700, color: fg),
      ),
    );
  }
}

/// Couleurs (fond, texte) de la pastille de statut.
(Color, Color) courseStateColors(CourseState state) => switch (state) {
  CourseState.cancelled => (CorsoColors.background, CorsoColors.asphalt),
  CourseState.delivered ||
  CourseState.closed => (CorsoColors.successSoft, CorsoColors.successText),
  CourseState.disputed => (const Color(0xFFFDECEC), CorsoColors.error),
  _ => (CorsoColors.orangeSoft, CorsoColors.orangeDark),
};

class _Line extends StatelessWidget {
  const _Line({required this.label, required this.value, this.last = false});

  final String label;
  final String value;
  final bool last;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        border: last
            ? null
            : const Border(bottom: BorderSide(color: CorsoColors.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: CorsoFonts.manrope(size: 13, color: CorsoColors.asphalt),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: CorsoFonts.manrope(
              size: 17,
              weight: FontWeight.w600,
              color: CorsoColors.navy,
            ),
          ),
        ],
      ),
    );
  }
}
