import 'dart:math' as math;

import 'package:corso_core/corso_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../widgets/adaptive.dart';
import '../widgets/fade_slide_in.dart';
import '../widgets/live_route.dart';
import '../order/order_draft.dart';
import '../order/trip.dart';
import 'course_filters.dart';
import 'course_sheet.dart';
import '../order/trip_widgets.dart';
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

  final _search = TextEditingController();
  CourseScope _scope = CourseScope.all;
  DateFilter _date = DateFilter.any;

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

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  /// Déjà livrée sur ce téléphone (le serveur l'apprendra du transporteur).
  bool _deliveredHere(Course c) =>
      (widget.trip?.follows(c.id) ?? false) &&
      widget.trip!.phase == TripPhase.delivered;

  CourseKind _kind(Course c, DateTime now) =>
      courseKind(c, now: now, deliveredHere: _deliveredHere(c));

  /// Étape vue par l'appli, si elle en sait plus que le serveur.
  String? _label(Course c) =>
      (widget.trip?.follows(c.id) ?? false) ? widget.trip!.stateLabel : null;

  bool get _filtered => _search.text.trim().isNotEmpty || !_date.isAny;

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
          _courses = courses;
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

  void _setScope(CourseScope scope) {
    if (scope == _scope) return;
    HapticFeedback.selectionClick();
    setState(() => _scope = scope);
  }

  Future<void> _pickDate() async {
    FocusScope.of(context).unfocus();
    final picked = await showDateFilterSheet(context, current: _date);
    if (picked != null && mounted) setState(() => _date = picked);
  }

  void _clearFilters() {
    _search.clear();
    setState(() => _date = DateFilter.any);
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
    final courses = _courses;
    final hasAny =
        courses != null && (courses.isNotEmpty || _quotes.isNotEmpty);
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
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: EdgeInsets.fromLTRB(20, 20, 20, widget.bottomInset),
            children: [
              Semantics(
                header: true,
                child: Text(
                  'Vos courses',
                  style: CorsoFonts.saira(size: 28, color: CorsoColors.navy),
                ),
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
              else if (!hasAny)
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
              else
                ..._results(courses),
            ],
          ),
        ),
      ),
    );
  }

  /// Barre de recherche, filtres, puis les courses en sections.
  List<Widget> _results(List<Course> courses) {
    final now = DateTime.now();
    final query = _search.text;
    final kinds = {for (final c in courses) c.id: _kind(c, now)};

    // Recherche et date d'abord : les compteurs des onglets les suivent.
    final matching = [
      for (final c in courses)
        if (_date.includes(courseDate(c)) &&
            courseMatches(c, query, stateLabel: _label(c)))
          c,
    ];
    int count(CourseScope s) =>
        matching.where((c) => scopeIncludes(s, kinds[c.id]!)).length;
    final shown = [
      for (final c in matching)
        if (scopeIncludes(_scope, kinds[c.id]!)) c,
    ];
    final quotes = [
      if (_scope == CourseScope.all || _scope == CourseScope.scheduled)
        for (final q in _quotes)
          if (_date.includes((q.scheduledAt ?? q.createdAt).toLocal()) &&
              _quoteMatches(q, query))
            q,
    ];

    final ongoing = [
      for (final c in shown)
        if (kinds[c.id] == CourseKind.ongoing) c,
    ];
    // Programmées : la plus proche en premier.
    final scheduled = [
      for (final c in shown)
        if (kinds[c.id] == CourseKind.scheduled) c,
    ]..sort((a, b) => a.scheduledAt!.compareTo(b.scheduledAt!));
    // Passées : la plus récente en premier, par mois.
    final past = [
      for (final c in shown)
        if (kinds[c.id] == CourseKind.delivered ||
            kinds[c.id] == CourseKind.other)
          c,
    ]..sort((a, b) => courseDate(b).compareTo(courseDate(a)));

    final sections = <(String?, List<Widget>)>[];
    final titled = _scope == CourseScope.all;
    if (quotes.isNotEmpty) {
      sections.add((
        'Devis en attente',
        [
          for (final q in quotes)
            _QuoteCard(
              key: Key('quote-${q.id}'),
              quote: q,
              onWithdraw: () => _withdraw(q),
            ),
        ],
      ));
    }
    Widget card(Course c) => _CourseCard(
      key: Key('course-card-${c.id}'),
      course: c,
      kind: kinds[c.id]!,
      label: _label(c),
      progress: courseProgress(
        c.state,
        phase: (widget.trip?.follows(c.id) ?? false)
            ? widget.trip!.phase
            : null,
      ),
      onTap: () => _open(c),
    );
    if (ongoing.isNotEmpty) {
      sections.add((
        titled ? 'En cours' : null,
        [for (final c in ongoing) card(c)],
      ));
    }
    if (scheduled.isNotEmpty) {
      sections.add((
        titled ? 'Programmées' : null,
        [for (final c in scheduled) card(c)],
      ));
    }
    String? month;
    for (final c in past) {
      final title = monthTitle(courseDate(c), now);
      if (title != month) {
        month = title;
        sections.add((title, []));
      }
      sections.last.$2.add(card(c));
    }

    var index = 0;
    return [
      _SearchBar(
        controller: _search,
        date: _date,
        onChanged: () => setState(() {}),
        onDate: _pickDate,
      ),
      const SizedBox(height: 12),
      _ScopeBar(
        scope: _scope,
        counts: {for (final s in CourseScope.values) s: count(s)},
        onSelect: _setScope,
      ),
      if (_filtered) ...[
        const SizedBox(height: 4),
        _FilterSummary(
          date: _date,
          results: shown.length + quotes.length,
          onClear: _clearFilters,
        ),
      ] else
        const SizedBox(height: 16),
      if (sections.isEmpty)
        _emptyResult()
      else
        for (final (title, cards) in sections) ...[
          if (title != null) _SectionTitle(title),
          for (final c in cards)
            FadeSlideIn(
              key: ValueKey('in-${c.key}'),
              delay: FadeSlideIn.step(math.min(index++, 6)),
              offset: 10,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: c,
              ),
            ),
          const SizedBox(height: 8),
        ],
    ];
  }

  bool _quoteMatches(QuoteRequest q, String query) {
    final words = fold(query.trim());
    if (words.isEmpty) return true;
    final hay = fold(
      [
        q.dropoffName,
        q.dropoffArea,
        q.pickupLabel,
        q.goods.shortLabel,
        'devis',
      ].join(' '),
    );
    return words.split(RegExp(r'\s+')).every(hay.contains);
  }

  /// Rien à montrer : soit les filtres sont trop serrés, soit l'onglet
  /// choisi est vide.
  Widget _emptyResult() {
    if (_filtered) {
      return _Message(
        icon: Icons.search_off_rounded,
        title: 'Aucune course trouvée',
        text: _search.text.trim().isEmpty
            ? 'Aucune course sur cette période. Essayez d\'autres dates.'
            : 'Rien ne correspond à « ${_search.text.trim()} ». '
                  'Vérifiez l\'orthographe ou cherchez une adresse, '
                  'un transporteur, un prix ou un code.',
        action: TextButton(
          key: const Key('courses-clear-filters'),
          onPressed: _clearFilters,
          style: TextButton.styleFrom(minimumSize: const Size(64, 44)),
          child: const Text('Effacer la recherche et les dates'),
        ),
      );
    }
    final (icon, title, text) = switch (_scope) {
      CourseScope.ongoing => (
        Icons.local_shipping_outlined,
        'Aucune course en cours',
        'Quand un transporteur prendra en charge votre commande, '
            'vous la suivrez ici.',
      ),
      CourseScope.scheduled => (
        Icons.event_outlined,
        'Aucune course programmée',
        'Pour programmer un chargement, choisissez le jour et l\'heure '
            'au moment de commander.',
      ),
      _ => (
        Icons.inventory_2_outlined,
        'Aucune course livrée',
        'Vos courses terminées resteront ici, avec leur détail.',
      ),
    };
    return _Message(
      icon: icon,
      title: title,
      text: text,
      action: TextButton(
        key: const Key('courses-show-all'),
        onPressed: () => _setScope(CourseScope.all),
        style: TextButton.styleFrom(minimumSize: const Size(64, 44)),
        child: const Text('Voir toutes les courses'),
      ),
    );
  }
}

/// Champ de recherche et bouton de période, côte à côte.
class _SearchBar extends StatelessWidget {
  const _SearchBar({
    required this.controller,
    required this.date,
    required this.onChanged,
    required this.onDate,
  });

  final TextEditingController controller;
  final DateFilter date;
  final VoidCallback onChanged;
  final VoidCallback onDate;

  @override
  Widget build(BuildContext context) {
    final dated = !date.isAny;
    return Row(
      children: [
        Expanded(
          child: TextField(
            key: const Key('courses-search'),
            controller: controller,
            onChanged: (_) => onChanged(),
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => FocusScope.of(context).unfocus(),
            style: CorsoFonts.manrope(size: 17, color: CorsoColors.navy),
            decoration: InputDecoration(
              hintText: 'Lieu, transporteur, prix',
              hintStyle: CorsoFonts.manrope(
                size: 17,
                color: CorsoColors.placeholder,
              ),
              isDense: true,
              filled: true,
              fillColor: CorsoColors.surface,
              contentPadding: const EdgeInsets.symmetric(vertical: 12),
              prefixIcon: Icon(
                Icons.search_rounded,
                color: CorsoColors.asphalt,
                semanticLabel: 'Rechercher',
              ),
              suffixIcon: ListenableBuilder(
                listenable: controller,
                builder: (context, _) => controller.text.isEmpty
                    ? const SizedBox.shrink()
                    : IconButton(
                        key: const Key('courses-search-clear'),
                        tooltip: 'Effacer la recherche',
                        icon: Icon(
                          Icons.cancel_rounded,
                          color: CorsoColors.asphalt,
                          size: 20,
                        ),
                        onPressed: () {
                          controller.clear();
                          onChanged();
                        },
                      ),
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: CorsoColors.border, width: 1.5),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: CorsoColors.border, width: 1.5),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(
                  color: CorsoColors.orange,
                  width: 2,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        // Période : orange quand une date filtre la liste.
        Semantics(
          button: true,
          label: dated ? 'Période : ${date.label}' : 'Filtrer par date',
          excludeSemantics: true,
          child: Material(
            color: dated ? CorsoColors.orangeSoft : CorsoColors.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(
                color: dated ? CorsoColors.orange : CorsoColors.border,
                width: dated ? 2 : 1.5,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              key: const Key('courses-date'),
              onTap: onDate,
              child: SizedBox(
                width: 48,
                height: 48,
                child: Icon(
                  Icons.calendar_month_rounded,
                  color: dated ? CorsoColors.orangeDark : CorsoColors.navy,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Toutes · En cours · Programmées · Livrées, chacune avec son nombre de
/// courses : les quatre tiennent sur la largeur, rien n'est caché.
class _ScopeBar extends StatelessWidget {
  const _ScopeBar({
    required this.scope,
    required this.counts,
    required this.onSelect,
  });

  final CourseScope scope;
  final Map<CourseScope, int> counts;
  final ValueChanged<CourseScope> onSelect;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: CorsoColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: CorsoColors.border, width: 1.5),
      ),
      child: Row(
        children: [
          for (final s in CourseScope.values)
            Expanded(
              child: _ScopeSegment(
                key: Key('scope-${s.name}'),
                label: s.label,
                count: counts[s] ?? 0,
                selected: s == scope,
                onTap: () => onSelect(s),
              ),
            ),
        ],
      ),
    );
  }
}

class _ScopeSegment extends StatelessWidget {
  const _ScopeSegment({
    super.key,
    required this.label,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // Choix en bleu nuit plein (inversé en sombre), texte plus gras :
    // la sélection ne repose pas sur la couleur seule.
    final fg = selected ? CorsoColors.surface : CorsoColors.navy;
    return Semantics(
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      label: '$label, ${count == 1 ? '1 course' : '$count courses'}',
      excludeSemantics: true,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        decoration: BoxDecoration(
          color: selected ? CorsoColors.navy : CorsoColors.surface,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      '$count',
                      style: CorsoFonts.saira(size: 20, color: fg, height: 1.1),
                    ),
                    // « Programmées » se réduit un peu plutôt que d'être coupé.
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        label,
                        maxLines: 1,
                        style: CorsoFonts.manrope(
                          size: 13,
                          weight: selected ? FontWeight.w800 : FontWeight.w600,
                          color: selected ? fg : CorsoColors.asphalt,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// « 3 résultats · 7 derniers jours » et « Effacer ».
class _FilterSummary extends StatelessWidget {
  const _FilterSummary({
    required this.date,
    required this.results,
    required this.onClear,
  });

  final DateFilter date;
  final int results;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Semantics(
            liveRegion: true,
            child: Text(
              [
                results == 1 ? '1 résultat' : '$results résultats',
                if (!date.isAny) date.label,
              ].join(' · '),
              style: CorsoFonts.manrope(size: 15, color: CorsoColors.asphalt),
            ),
          ),
        ),
        TextButton(
          key: const Key('courses-clear'),
          onPressed: onClear,
          style: TextButton.styleFrom(
            minimumSize: const Size(64, 44),
            foregroundColor: CorsoColors.orangeDark,
          ),
          child: const Text('Effacer'),
        ),
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 4, top: 4, bottom: 10),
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

/// Choix de la période : raccourcis, ou deux dates dans le calendrier.
Future<DateFilter?> showDateFilterSheet(
  BuildContext context, {
  required DateFilter current,
}) async {
  final preset = await showModalBottomSheet<DatePreset>(
    context: context,
    showDragHandle: true,
    useSafeArea: true,
    backgroundColor: CorsoColors.surface,
    builder: (context) => SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Semantics(
                header: true,
                child: Text(
                  'Période',
                  style: CorsoFonts.saira(size: 22, color: CorsoColors.navy),
                ),
              ),
            ),
            for (final p in DatePreset.values)
              _PresetRow(
                key: Key('date-${p.name}'),
                preset: p,
                selected: p == current.preset,
                detail: p == DatePreset.custom && current.preset == p
                    ? current.label
                    : null,
                onTap: () => Navigator.of(context).pop(p),
              ),
          ],
        ),
      ),
    ),
  );
  if (preset == null || !context.mounted) return null;
  final now = DateTime.now();
  if (preset != DatePreset.custom) return DateFilter.preset(preset, now);
  final today = DateTime(now.year, now.month, now.day);
  final range = await showDateRangePicker(
    context: context,
    firstDate: DateTime(now.year - 3),
    lastDate: DateTime(now.year + 1, 12, 31),
    initialDateRange: current.preset == DatePreset.custom
        ? DateTimeRange(start: current.start!, end: current.end!)
        : DateTimeRange(
            start: today.subtract(const Duration(days: 6)),
            end: today,
          ),
    helpText: 'Courses du … au …',
    saveText: 'Valider',
    cancelText: 'Annuler',
    builder: (context, child) {
      final theme = Theme.of(context);
      return Theme(
        data: theme.copyWith(
          // Boutons du thème en pleine largeur : « Valider » disparaîtrait
          // de la barre du haut. Période sur fond orange clair, lisible.
          textButtonTheme: TextButtonThemeData(
            style: theme.textButtonTheme.style?.copyWith(
              minimumSize: const WidgetStatePropertyAll(Size(64, 48)),
            ),
          ),
          datePickerTheme: theme.datePickerTheme.copyWith(
            rangeSelectionBackgroundColor: CorsoColors.orangeSoft,
            rangePickerHeaderForegroundColor: CorsoColors.navy,
          ),
        ),
        child: child!,
      );
    },
  );
  if (range == null) return null;
  return DateFilter.range(range.start, range.end);
}

class _PresetRow extends StatelessWidget {
  const _PresetRow({
    super.key,
    required this.preset,
    required this.selected,
    required this.onTap,
    this.detail,
  });

  final DatePreset preset;
  final bool selected;
  final String? detail;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      inMutuallyExclusiveGroup: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    preset.label,
                    style: CorsoFonts.manrope(
                      size: 17,
                      weight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: CorsoColors.navy,
                    ),
                  ),
                ),
                if (detail != null) ...[
                  Text(
                    detail!,
                    style: CorsoFonts.manrope(
                      size: 15,
                      color: CorsoColors.asphalt,
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                if (selected)
                  Icon(Icons.check_rounded, color: CorsoColors.orangeDark)
                else if (preset == DatePreset.custom)
                  Icon(Icons.chevron_right_rounded, color: CorsoColors.asphalt),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CourseCard extends StatelessWidget {
  const _CourseCard({
    super.key,
    required this.course,
    required this.onTap,
    required this.kind,
    this.label,
    this.progress = 0,
  });

  /// Avancée de la course en cours (petite route animée).
  final double progress;

  /// En cours : encadrée en orange. Programmée : jour du chargement.
  final CourseKind kind;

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
    final active = kind == CourseKind.ongoing;
    final (chipBg, chipFg) = kind == CourseKind.scheduled
        ? (CorsoColors.fill, CorsoColors.navy)
        : courseStateColors(
            kind == CourseKind.delivered ? CourseState.delivered : c.state,
          );
    // Toute la carte s'ouvre : détail, code, suivi ou annulation.
    // En cours : la bordure orange respire doucement.
    return BreathingBorder(
      enabled: active,
      child: Material(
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
        if (active) ...[
          const SizedBox(height: 10),
          LiveRoute(progress: progress),
        ],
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
                kind == CourseKind.scheduled
                    ? 'Programmée'
                    : kind == CourseKind.delivered
                    ? (c.state == CourseState.closed ? c.state.label : 'Livrée')
                    : label ?? c.state.label,
                style: CorsoFonts.manrope(
                  size: 12,
                  weight: FontWeight.w700,
                  color: chipFg,
                ),
              ),
            ),
            if (active || kind == CourseKind.scheduled)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text.rich(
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
                      style: CorsoFonts.manrope(
                        size: 13,
                        color: CorsoColors.asphalt,
                      ),
                    ),
                  ),
                  CopyCodeButton(code: c.deliveryCode, size: 18),
                ],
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
  const _QuoteCard({super.key, required this.quote, required this.onWithdraw});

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
