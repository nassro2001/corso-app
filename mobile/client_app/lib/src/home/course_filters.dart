import 'package:corso_core/corso_core.dart';

/// Les trois familles de l'onglet Courses, plus « Toutes ».
enum CourseScope {
  all('Toutes'),
  ongoing('En cours'),
  scheduled('Programmées'),
  delivered('Livrées');

  const CourseScope(this.label);

  final String label;
}

/// Où se range une course : en cours, programmée, livrée, ou ailleurs
/// (annulée), visible seulement dans « Toutes ».
enum CourseKind { ongoing, scheduled, delivered, other }

/// Classe une course. [deliveredHere] : l'appli sait déjà qu'elle est
/// livrée (le serveur l'apprendra du transporteur).
CourseKind courseKind(
  Course c, {
  required DateTime now,
  bool deliveredHere = false,
}) {
  if (deliveredHere ||
      c.state == CourseState.delivered ||
      c.state == CourseState.closed) {
    return CourseKind.delivered;
  }
  if (!c.state.isActive) return CourseKind.other;
  // Programmée : un chargement prévu plus tard, pas encore commencé.
  final at = c.scheduledAt;
  final notStarted = switch (c.state) {
    CourseState.created ||
    CourseState.searching ||
    CourseState.accepted => true,
    _ => false,
  };
  if (at != null && notStarted && at.isAfter(now)) return CourseKind.scheduled;
  return CourseKind.ongoing;
}

bool scopeIncludes(CourseScope scope, CourseKind kind) => switch (scope) {
  CourseScope.all => true,
  CourseScope.ongoing => kind == CourseKind.ongoing,
  CourseScope.scheduled => kind == CourseKind.scheduled,
  CourseScope.delivered => kind == CourseKind.delivered,
};

/// Date retenue pour les filtres et les sections : le chargement prévu,
/// sinon le jour de la commande.
DateTime courseDate(Course c) => (c.scheduledAt ?? c.createdAt).toLocal();

/// Périodes proposées dans le choix de date.
enum DatePreset {
  any('Toutes les dates'),
  today('Aujourd\'hui'),
  week('7 derniers jours'),
  month('30 derniers jours'),
  thisMonth('Ce mois-ci'),
  custom('Choisir les dates…');

  const DatePreset(this.label);

  final String label;
}

/// Période choisie : du jour [start] au jour [end] inclus.
class DateFilter {
  const DateFilter._(this.preset, this.start, this.end);

  static const any = DateFilter._(DatePreset.any, null, null);

  /// Période d'un raccourci, calculée par rapport à [now].
  factory DateFilter.preset(DatePreset preset, DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    return switch (preset) {
      DatePreset.any || DatePreset.custom => any,
      DatePreset.today => DateFilter._(preset, today, today),
      DatePreset.week => DateFilter._(
        preset,
        today.subtract(const Duration(days: 6)),
        today,
      ),
      DatePreset.month => DateFilter._(
        preset,
        today.subtract(const Duration(days: 29)),
        today,
      ),
      DatePreset.thisMonth => DateFilter._(
        preset,
        DateTime(now.year, now.month),
        DateTime(now.year, now.month + 1, 0),
      ),
    };
  }

  /// Période choisie dans le calendrier.
  factory DateFilter.range(DateTime start, DateTime end) => DateFilter._(
    DatePreset.custom,
    DateTime(start.year, start.month, start.day),
    DateTime(end.year, end.month, end.day),
  );

  final DatePreset preset;
  final DateTime? start;
  final DateTime? end;

  bool get isAny => preset == DatePreset.any;

  bool includes(DateTime at) {
    if (isAny) return true;
    final day = DateTime(at.year, at.month, at.day);
    return !day.isBefore(start!) && !day.isAfter(end!);
  }

  /// Texte du bouton : « Date », « 7 derniers jours », « 3 – 12 déc. ».
  String get label {
    if (isAny) return 'Date';
    if (preset != DatePreset.custom) return preset.label;
    final s = start!, e = end!;
    if (s == e) return '${s.day} ${shortMonths[s.month - 1]}';
    if (s.year == e.year && s.month == e.month) {
      return '${s.day} – ${e.day} ${shortMonths[e.month - 1]}';
    }
    return '${s.day} ${shortMonths[s.month - 1]} – '
        '${e.day} ${shortMonths[e.month - 1]}';
  }

  @override
  bool operator ==(Object other) =>
      other is DateFilter &&
      other.preset == preset &&
      other.start == start &&
      other.end == end;

  @override
  int get hashCode => Object.hash(preset, start, end);
}

const shortMonths = [
  'janv.',
  'févr.',
  'mars',
  'avr.',
  'mai',
  'juin',
  'juil.',
  'août',
  'sept.',
  'oct.',
  'nov.',
  'déc.',
];

const months = [
  'Janvier',
  'Février',
  'Mars',
  'Avril',
  'Mai',
  'Juin',
  'Juillet',
  'Août',
  'Septembre',
  'Octobre',
  'Novembre',
  'Décembre',
];

/// Minuscules sans accents : « Bouaké » se trouve en tapant « bouake ».
String fold(String s) {
  const from = 'àâäáãçéèêëíìîïñóòôöõúùûüÿœ';
  const to = 'aaaaaceeeeiiiinooooouuuuyœ';
  final out = StringBuffer();
  for (final ch in s.toLowerCase().split('')) {
    final i = from.indexOf(ch);
    out.write(i < 0 ? ch : to[i]);
  }
  return out.toString().replaceAll('œ', 'oe');
}

/// La course correspond-elle à la recherche ? Chaque mot tapé doit se
/// retrouver quelque part : adresse, quartier, transporteur, véhicule,
/// statut, prix (« 45000 », « 45 000 ») ou code de livraison.
bool courseMatches(Course c, String query, {String? stateLabel}) {
  final q = fold(query.trim());
  if (q.isEmpty) return true;
  final haystack = fold(
    [
      c.dropoff.name,
      c.dropoff.area,
      c.pickupLabel,
      c.landmark,
      c.carrierName ?? '',
      c.vehicle.label,
      stateLabel ?? c.state.label,
    ].join(' '),
  );
  // Chiffres collés : « 45 000 » et « 45.000 » trouvent 45000.
  final digits = RegExp(r'^[\d\s.,]+$');
  if (digits.hasMatch(q)) {
    final n = q.replaceAll(RegExp(r'[\s.,]'), '');
    return c.price.toString().contains(n) ||
        c.deliveryCode.contains(n) ||
        haystack.contains(q);
  }
  for (final word in q.split(RegExp(r'\s+'))) {
    if (!haystack.contains(word) &&
        !c.price.toString().contains(word) &&
        !c.deliveryCode.contains(word)) {
      return false;
    }
  }
  return true;
}

/// Titre de section pour une course passée : « Ce mois-ci » ou
/// « Novembre 2026 ».
String monthTitle(DateTime at, DateTime now) {
  if (at.year == now.year && at.month == now.month) return 'Ce mois-ci';
  return at.year == now.year
      ? months[at.month - 1]
      : '${months[at.month - 1]} ${at.year}';
}
