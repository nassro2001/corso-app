import 'package:corso_core/corso_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../order/trip.dart';
import 'course_sheet.dart';

/// Où en est l'argent d'une course, vu par le client.
enum PaymentStatus {
  /// Course pas encore chargée : rien n'a été payé.
  toPay('À payer au chargement'),

  /// Payé au chargement, gardé par CORSO jusqu'au code de livraison.
  held('Sécurisé par CORSO'),

  /// Livrée : l'argent est versé au transporteur.
  paid('Payé');

  const PaymentStatus(this.label);

  final String label;
}

/// Statut de paiement d'une course. L'appli peut en savoir plus que le
/// serveur pour la course qu'elle suit (paiement simulé sur le téléphone).
/// `null` : course annulée, aucun mouvement d'argent.
PaymentStatus? paymentStatusOf(Course c, TripController? trip) {
  if (trip != null && trip.follows(c.id)) {
    return switch (trip.phase) {
      TripPhase.delivered => PaymentStatus.paid,
      TripPhase.delivering => PaymentStatus.held,
      _ => PaymentStatus.toPay,
    };
  }
  return switch (c.state) {
    CourseState.cancelled => null,
    CourseState.delivered || CourseState.closed => PaymentStatus.paid,
    CourseState.loaded || CourseState.disputed => PaymentStatus.held,
    _ => PaymentStatus.toPay,
  };
}

/// Onglet Paiements : ce que le client a payé, ce qui reste à payer, et
/// comment il paie (Mobile Money au chargement, argent gardé par CORSO).
class PaymentsTab extends StatefulWidget {
  const PaymentsTab({
    super.key,
    required this.courses,
    required this.bottomInset,
    required this.refresh,
    this.trip,
  });

  final CourseService courses;
  final TripController? trip;
  final double bottomInset;

  /// Change à chaque ouverture de l'onglet : la liste est rechargée.
  final int refresh;

  @override
  State<PaymentsTab> createState() => _PaymentsTabState();
}

class _PaymentsTabState extends State<PaymentsTab> {
  List<Course>? _courses;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(PaymentsTab old) {
    super.didUpdateWidget(old);
    if (old.refresh != widget.refresh) _load();
  }

  Future<void> _load() async {
    try {
      final courses = await widget.courses.mine();
      if (mounted) {
        setState(() {
          _courses = courses;
          _error = null;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  void _open(Course c) => showCourseSheet(
    context,
    course: c,
    courses: widget.courses,
    trip: widget.trip,
    onChanged: _load,
  );

  @override
  Widget build(BuildContext context) {
    final all = _courses;
    final rows = <(Course, PaymentStatus)>[
      for (final c in all ?? const <Course>[])
        if (paymentStatusOf(c, widget.trip) case final s?) (c, s),
    ];
    final toPay = rows.where((r) => r.$2 == PaymentStatus.toPay).toList();
    final done = rows.where((r) => r.$2 != PaymentStatus.toPay).toList();
    final total = done.fold<int>(0, (sum, r) => sum + r.$1.price);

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
                'Paiements',
                style: CorsoFonts.saira(size: 28, color: CorsoColors.navy),
              ),
              const SizedBox(height: 16),
              _Total(amount: total, count: done.length),
              const SizedBox(height: 24),
              if (_error != null && all == null)
                _Note(
                  icon: Icons.wifi_off_rounded,
                  text: _error!,
                  action: TextButton(
                    onPressed: _load,
                    child: const Text('Réessayer'),
                  ),
                )
              else if (all == null)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 32),
                  child: Center(
                    child: CircularProgressIndicator(color: CorsoColors.orange),
                  ),
                )
              else ...[
                if (toPay.isNotEmpty) ...[
                  const _SectionTitle('À venir'),
                  _Group(
                    children: [
                      for (final (c, s) in toPay)
                        _PaymentRow(
                          course: c,
                          status: s,
                          onTap: () => _open(c),
                        ),
                    ],
                  ),
                  const SizedBox(height: 24),
                ],
                const _SectionTitle('Historique'),
                if (done.isEmpty)
                  const _Note(
                    icon: Icons.receipt_long_outlined,
                    text:
                        'Vos paiements apparaîtront ici dès votre première '
                        'course chargée.',
                  )
                else
                  _Group(
                    children: [
                      for (final (c, s) in done)
                        _PaymentRow(
                          course: c,
                          status: s,
                          onTap: () => _open(c),
                        ),
                    ],
                  ),
              ],
              const SizedBox(height: 24),
              const _SectionTitle('Comment vous payez'),
              const _HowYouPay(),
            ],
          ),
        ),
      ),
    );
  }
}

/// Le moment CORSO de l'onglet : total payé, sur bleu nuit.
class _Total extends StatelessWidget {
  const _Total({required this.amount, required this.count});

  final int amount;
  final int count;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label:
          'Total payé : ${formatFcfa(amount)}, '
          '$count course${count > 1 ? 's' : ''}',
      child: ExcludeSemantics(
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
          decoration: BoxDecoration(
            color: CorsoColors.ink,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Total payé',
                style: CorsoFonts.manrope(
                  size: 15,
                  weight: FontWeight.w600,
                  color: Colors.white.withValues(alpha: 0.8),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                formatFcfa(amount),
                style: CorsoFonts.saira(size: 32, color: Colors.white),
              ),
              const SizedBox(height: 4),
              Text(
                count == 0
                    ? 'Aucune course payée pour l\'instant'
                    : '$count course${count > 1 ? 's' : ''} · '
                          'payé par Mobile Money',
                style: CorsoFonts.manrope(
                  size: 15,
                  color: Colors.white.withValues(alpha: 0.8),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 4, bottom: 8),
    child: Semantics(
      header: true,
      child: Text(
        text,
        style: CorsoFonts.manrope(
          size: 17,
          weight: FontWeight.w800,
          color: CorsoColors.navy,
        ),
      ),
    ),
  );
}

/// Liste groupée (style iOS) : fond blanc, coins arrondis, séparateurs.
class _Group extends StatelessWidget {
  const _Group({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: CorsoColors.surface,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0)
              Divider(
                height: 1,
                thickness: 1,
                indent: 16,
                color: CorsoColors.divider,
              ),
            children[i],
          ],
        ],
      ),
    );
  }
}

class _PaymentRow extends StatelessWidget {
  const _PaymentRow({
    required this.course,
    required this.status,
    required this.onTap,
  });

  final Course course;
  final PaymentStatus status;
  final VoidCallback onTap;

  static const _months = [
    'janv.', 'févr.', 'mars', 'avr.', 'mai', 'juin', //
    'juil.', 'août', 'sept.', 'oct.', 'nov.', 'déc.',
  ];

  @override
  Widget build(BuildContext context) {
    final d = course.scheduledAt ?? course.createdAt;
    final date = '${d.day} ${_months[d.month - 1]}';
    final color = switch (status) {
      PaymentStatus.paid => CorsoColors.successText,
      PaymentStatus.held => CorsoColors.orangeDark,
      PaymentStatus.toPay => CorsoColors.asphalt,
    };
    final icon = switch (status) {
      PaymentStatus.paid => Icons.check_circle_rounded,
      PaymentStatus.held => Icons.verified_user_outlined,
      PaymentStatus.toPay => Icons.schedule_rounded,
    };
    // Texte agrandi : le prix passe sous le texte, qui garde toute la
    // largeur (sinon les mots se coupent).
    final big = MediaQuery.textScalerOf(context).scale(10) > 13;
    final price = Text(
      formatFcfa(course.price),
      style: CorsoFonts.manrope(
        size: 17,
        weight: FontWeight.w800,
        color: CorsoColors.navy,
      ),
    );
    return InkWell(
      key: Key('payment-${course.id}'),
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 72),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      course.dropoff.name,
                      style: CorsoFonts.manrope(
                        size: 17,
                        weight: FontWeight.w700,
                        color: CorsoColors.navy,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [date, ?course.carrierName].join(' · '),
                      style: CorsoFonts.manrope(
                        size: 15,
                        color: CorsoColors.asphalt,
                      ),
                    ),
                    const SizedBox(height: 4),
                    // Icône + texte : le statut ne passe pas que par la couleur.
                    Row(
                      children: [
                        Icon(icon, size: 16, color: color),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            status.label,
                            style: CorsoFonts.manrope(
                              size: 15,
                              weight: FontWeight.w700,
                              color: color,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (big) ...[const SizedBox(height: 6), price],
                  ],
                ),
              ),
              if (!big) ...[const SizedBox(width: 12), price],
              const SizedBox(width: 4),
              Icon(Icons.chevron_right_rounded, color: CorsoColors.fieldBorder),
            ],
          ),
        ),
      ),
    );
  }
}

/// Explication du paiement au chargement et des opérateurs acceptés.
class _HowYouPay extends StatelessWidget {
  const _HowYouPay();

  @override
  Widget build(BuildContext context) {
    final body = CorsoFonts.manrope(size: 17, color: CorsoColors.navy);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: CorsoColors.surface,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Vous payez au chargement, par Mobile Money. CORSO garde '
            'l\'argent et ne le verse au transporteur qu\'une fois le code de '
            'livraison donné.',
            style: body.copyWith(height: 1.4),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final m in MobileMoney.values)
                Semantics(
                  label: m.label,
                  child: ExcludeSemantics(
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(6, 6, 14, 6),
                      decoration: BoxDecoration(
                        color: CorsoColors.background,
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CircleAvatar(
                            radius: 18,
                            backgroundColor: m.color,
                            // Sigle sur une ligne, réduit s'il est long
                            // (« MoMo », « Flooz »).
                            child: Padding(
                              padding: const EdgeInsets.all(5),
                              child: FittedBox(
                                child: Text(
                                  m.short,
                                  maxLines: 1,
                                  style: CorsoFonts.manrope(
                                    size: 12,
                                    weight: FontWeight.w800,
                                    color: m.onColor,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            m.label,
                            style: CorsoFonts.manrope(
                              size: 15,
                              weight: FontWeight.w700,
                              color: CorsoColors.navy,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'Vous choisissez l\'opérateur au moment de payer. Les reçus '
            'arriveront avec le paiement Mobile Money réel.',
            style: CorsoFonts.manrope(size: 15, color: CorsoColors.asphalt),
          ),
        ],
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({required this.icon, required this.text, this.action});

  final IconData icon;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: CorsoColors.surface,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Icon(icon, color: CorsoColors.asphalt),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: CorsoFonts.manrope(size: 17, color: CorsoColors.navy),
            ),
          ),
          ?action,
        ],
      ),
    );
  }
}
