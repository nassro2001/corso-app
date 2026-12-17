import 'dart:async';

import 'package:corso_core/corso_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../widgets/fade_slide_in.dart';
import '../location/google_map_view.dart';
import '../location/map_pick_screen.dart';
import 'order_draft.dart';
import 'trip_map.dart';

/// Écran 6 : saisie de l'adresse de livraison.
class DestinationScreen extends StatefulWidget {
  const DestinationScreen({
    super.key,
    required this.places,
    required this.draft,
    this.initialPlaceId,
    this.routes,
    this.googleMaps = false,
  });

  final PlaceSearch places;
  final OrderDraft draft;

  /// Trajet réel (route et trafic) ; sans lui, l'estimation reste affichée.
  final RouteService? routes;

  /// Vraie carte Google pour l'aperçu (désactivée dans les tests).
  final bool googleMaps;

  /// Adresse déjà choisie (raccourci de l'Accueil).
  final String? initialPlaceId;

  @override
  State<DestinationScreen> createState() => _DestinationScreenState();
}

class _DestinationScreenState extends State<DestinationScreen> {
  final _query = TextEditingController();
  final _landmark = TextEditingController();
  final _focus = FocusNode();
  List<Place> _results = const [];
  Place? _pick;

  /// Hauteur du panneau de confirmation, pour que l'aperçu du trajet
  /// occupe exactement l'espace libre au-dessus.
  final _panelKey = GlobalKey();
  double _panelHeight = 0;
  int _searchId = 0;

  /// Trajet réel du lieu choisi, et pour quel couple de points.
  RouteInfo? _route;
  String? _routeKey;

  @override
  void initState() {
    super.initState();
    // Chaque ouverture de cet écran commence une nouvelle commande.
    widget.draft.startNew();
    _focus.addListener(() => setState(() {}));
    final initial = widget.initialPlaceId == null
        ? null
        : widget.places.byId(widget.initialPlaceId!);
    if (initial != null) {
      _pick = initial.from(widget.draft.pickup);
      _query.text = initial.name;
    }
  }

  @override
  void dispose() {
    _query.dispose();
    _landmark.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _onQuery(String value) async {
    final id = ++_searchId;
    setState(() => _pick = null);
    // Petite pause : on ne cherche pas à chaque lettre tapée.
    await Future<void>.delayed(const Duration(milliseconds: 250));
    if (!mounted || id != _searchId) return;
    try {
      final found = await widget.places.search(value);
      if (mounted && id == _searchId) setState(() => _results = found);
    } on ApiException catch (e) {
      if (mounted && id == _searchId) {
        setState(() => _results = const []);
        _say(e.message);
      }
    }
  }

  Future<void> _choose(Place place) async {
    HapticFeedback.selectionClick();
    _focus.unfocus();
    _query.text = place.name;
    final id = ++_searchId;
    try {
      // Suggestion Google : on récupère sa position avant d'aller plus loin.
      final resolved = await widget.places.resolve(place);
      if (mounted && id == _searchId) {
        setState(() => _pick = resolved.from(widget.draft.pickup));
      }
    } on ApiException catch (e) {
      if (mounted) _say(e.message);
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

  void _clear() {
    _query.clear();
    _landmark.clear();
    setState(() {
      _pick = null;
      _results = const [];
    });
    _focus.requestFocus();
  }

  Future<void> _editPickup() async {
    _focus.unfocus();
    await context.push<void>('/chargement');
    if (!mounted) return;
    // Distance recalculée depuis le nouveau lieu de chargement.
    setState(() => _pick = _pick?.from(widget.draft.pickup));
  }

  Future<void> _pickOnMap() async {
    _focus.unfocus();
    final place = await context.push<Place>(
      '/carte/choisir',
      extra: (
        MapPickPurpose.destination,
        _pick?.position ?? widget.draft.pickup,
      ),
    );
    if (place == null || !mounted) return;
    ++_searchId;
    _query.text = place.name;
    setState(() => _pick = place.from(widget.draft.pickup));
  }

  /// Demande le trajet réel dès qu'un lieu est choisi (ou que le chargement
  /// change). En cas d'échec, l'estimation reste à l'écran.
  void _syncRoute() {
    final to = _pick?.position;
    final from = widget.draft.pickup;
    final key = to == null
        ? null
        : '${from.lat},${from.lng}>${to.lat},${to.lng}';
    if (key == _routeKey) return;
    _routeKey = key;
    _route = null;
    final routes = widget.routes;
    if (key == null || routes == null) return;
    routes.route(from, to!).then((r) {
      if (mounted && _routeKey == key) setState(() => _route = r);
    }, onError: (Object _) {});
  }

  @override
  Widget build(BuildContext context) {
    final query = _query.text.trim();
    _syncRoute();
    if (_pick != null) {
      // Mesure le panneau après l'affichage : l'aperçu prend le reste.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final h = _panelKey.currentContext?.size?.height ?? 0;
        if (mounted && (h - _panelHeight).abs() > 1) {
          setState(() => _panelHeight = h);
        }
      });
    }
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: CorsoColors.isDark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      child: Scaffold(
        body: SafeArea(
          bottom: false,
          child: Stack(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 8, 16, 0),
                    child: Row(
                      children: [
                        IconButton(
                          onPressed: () => context.pop(),
                          tooltip: 'Retour à l\'accueil',
                          style: IconButton.styleFrom(
                            minimumSize: const Size.square(48),
                            foregroundColor: CorsoColors.navy,
                          ),
                          icon: const Icon(Icons.arrow_back_ios_new_rounded),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Où livrer ?',
                          style: CorsoFonts.saira(
                            size: 24,
                            color: CorsoColors.navy,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: _RouteInput(
                      pickup: widget.draft.pickupLabel,
                      controller: _query,
                      focusNode: _focus,
                      autofocus: _pick == null,
                      onChanged: _onQuery,
                      onClear: _clear,
                      onEditOrigin: _editPickup,
                    ),
                  ),
                  Expanded(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 220),
                      child: KeyedSubtree(
                        key: ValueKey(
                          query.isEmpty
                              ? 'home'
                              : _pick != null
                              ? 'pick'
                              : 'results',
                        ),
                        child: _list(query),
                      ),
                    ),
                  ),
                ],
              ),
              // Panneau de confirmation, qui monte quand une adresse est choisie.
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: AnimatedSlide(
                  offset: _pick == null ? const Offset(0, 1.1) : Offset.zero,
                  duration: const Duration(milliseconds: 380),
                  curve: Curves.easeOutCubic,
                  child: _pick == null
                      ? const SizedBox(height: 300)
                      : _PickPanel(
                          key: _panelKey,
                          place: _pick!,
                          route: _route,
                          landmark: _landmark,
                          onConfirm: () {
                            widget.draft.setDestination(
                              _pick!,
                              landmark: _landmark.text,
                            );
                            context.push('/demande');
                          },
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _list(String query) {
    if (query.isEmpty) {
      var i = 0;
      Widget item(Widget child) =>
          FadeSlideIn(delay: FadeSlideIn.step(i++), offset: 10, child: child);
      return ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          item(
            PlaceRow(
              icon: Icons.location_on_outlined,
              iconColor: CorsoColors.orangeDark,
              iconBackground: CorsoColors.orangeSoft,
              title: 'Choisir sur la carte',
              divider: false,
              onTap: _pickOnMap,
            ),
          ),
          item(const PlaceSectionTitle('Enregistrées')),
          for (final p in widget.places.saved)
            item(
              PlaceRow(
                icon: Icons.star_outline_rounded,
                title: p.label ?? p.name,
                subtitle: '${p.name} · ${p.area}',
                onTap: () => _choose(p),
              ),
            ),
          item(const PlaceSectionTitle('Récentes')),
          for (final p in widget.places.recent)
            item(
              PlaceRow(
                icon: Icons.history_rounded,
                title: p.name,
                subtitle: p.area,
                onTap: () => _choose(p),
              ),
            ),
        ],
      );
    }
    if (_pick != null) {
      return _RoutePreview(
        panelHeight: _panelHeight,
        route: _route,
        from: widget.draft.pickup,
        to: _pick!.position,
        googleMaps: widget.googleMaps,
      );
    }
    if (_results.isEmpty) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Aucune adresse trouvée',
              style: CorsoFonts.manrope(
                size: 15,
                weight: FontWeight.w700,
                color: CorsoColors.navy,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Essayez un quartier ou un repère connu, ou placez le point '
              'directement sur la carte.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: CorsoColors.asphalt,
                height: 1.5,
              ),
            ),
          ],
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      children: [
        for (final p in _results)
          PlaceRow(
            icon: Icons.location_on_outlined,
            title: p.name,
            subtitle: p.area,
            trailing: p.km == null ? null : p.from(widget.draft.pickup).kmLabel,
            onTap: () => _choose(p),
          ),
      ],
    );
  }
}

class _RouteInput extends StatelessWidget {
  const _RouteInput({
    required this.controller,
    required this.focusNode,
    required this.autofocus,
    required this.onChanged,
    required this.onClear,
    required this.onEditOrigin,
    required this.pickup,
  });

  /// Texte du point de chargement.
  final String pickup;
  final TextEditingController controller;
  final FocusNode focusNode;
  final bool autofocus;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;
  final VoidCallback onEditOrigin;

  @override
  Widget build(BuildContext context) {
    final style = CorsoFonts.manrope(
      size: 17,
      weight: FontWeight.w700,
      color: CorsoColors.navy,
    );
    final big = MediaQuery.textScalerOf(context).scale(10) > 13;
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: CorsoColors.fieldBorder, width: 2),
      ),
      child: Stack(
        children: [
          // Pointillés entre les deux points. Masqués en texte agrandi : les
          // lignes grandissent et les points ne sont plus à cette hauteur.
          if (!big)
            Positioned(
              left: 24,
              top: 40,
              height: 32,
              child: CustomPaint(
                size: const Size(2, 32),
                painter: _DashPainter(),
              ),
            ),
          Column(
            children: [
              // Hauteur minimale, pas fixe : la ligne grandit avec le texte.
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 56),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 4, 8, 4),
                  child: Row(
                    children: [
                      const _Dot(origin: true),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Chargement',
                              style: CorsoFonts.manrope(
                                size: 12,
                                color: CorsoColors.asphalt,
                              ),
                            ),
                            Text(
                              pickup,
                              maxLines: big ? 2 : 1,
                              overflow: TextOverflow.ellipsis,
                              style: CorsoFonts.manrope(
                                size: 15,
                                weight: FontWeight.w700,
                                color: CorsoColors.navy,
                              ),
                            ),
                          ],
                        ),
                      ),
                      TextButton(
                        onPressed: onEditOrigin,
                        style: TextButton.styleFrom(
                          minimumSize: const Size(48, 44),
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          foregroundColor: CorsoColors.orangeDark,
                          textStyle: CorsoFonts.manrope(
                            size: 14,
                            weight: FontWeight.w700,
                          ),
                        ),
                        child: const Text('Modifier'),
                      ),
                    ],
                  ),
                ),
              ),
              Container(
                height: 1.5,
                margin: const EdgeInsets.only(left: 48),
                color: CorsoColors.border,
              ),
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 60),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 4, 6, 4),
                  child: Row(
                    children: [
                      const _Dot(origin: false),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          key: const Key('destination-input'),
                          controller: controller,
                          focusNode: focusNode,
                          autofocus: autofocus,
                          onChanged: onChanged,
                          textInputAction: TextInputAction.search,
                          autocorrect: false,
                          style: style,
                          decoration: InputDecoration(
                            hintText: 'Quartier, marché, entreprise…',
                            hintStyle: style.copyWith(
                              color: CorsoColors.placeholder,
                              fontWeight: FontWeight.w600,
                            ),
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              vertical: 12,
                            ),
                            border: InputBorder.none,
                            focusedBorder: const UnderlineInputBorder(
                              borderSide: BorderSide(
                                color: CorsoColors.orange,
                                width: 2,
                              ),
                            ),
                          ),
                        ),
                      ),
                      ListenableBuilder(
                        listenable: controller,
                        builder: (context, _) => controller.text.isEmpty
                            ? const SizedBox(width: 8)
                            : IconButton(
                                onPressed: onClear,
                                tooltip: 'Effacer l\'adresse',
                                color: CorsoColors.asphalt,
                                icon: const Icon(Icons.close_rounded),
                              ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DashPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = CorsoColors.border
      ..strokeWidth = 2;
    for (double y = 0; y < size.height; y += 6) {
      canvas.drawLine(Offset(1, y), Offset(1, y + 3), p);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _Dot extends StatelessWidget {
  const _Dot({required this.origin});

  final bool origin;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 22,
      height: 22,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: origin ? CorsoColors.orangeSoft : CorsoColors.ink,
        shape: BoxShape.circle,
      ),
      child: Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(
          color: origin ? CorsoColors.orange : Colors.white,
          borderRadius: BorderRadius.circular(origin ? 4 : 2),
        ),
      ),
    );
  }
}

class PlaceSectionTitle extends StatelessWidget {
  const PlaceSectionTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 4),
      child: Text(
        text.toUpperCase(),
        style: CorsoFonts.manrope(
          size: 13,
          weight: FontWeight.w800,
          color: CorsoColors.asphalt,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}

class PlaceRow extends StatelessWidget {
  const PlaceRow({
    super.key,
    required this.icon,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.trailing,
    this.iconColor,
    this.iconBackground,
    this.divider = true,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final String? trailing;
  final Color? iconColor;
  final Color? iconBackground;
  final bool divider;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // Texte agrandi : deux lignes plutôt qu'un nom coupé.
    final big = MediaQuery.textScalerOf(context).scale(10) > 13;
    return InkWell(
      onTap: onTap,
      child: Container(
        // Hauteur minimale : la ligne grandit avec le texte agrandi.
        constraints: BoxConstraints(minHeight: subtitle == null ? 60 : 64),
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          border: divider
              ? Border(bottom: BorderSide(color: CorsoColors.divider))
              : null,
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: iconBackground ?? CorsoColors.background,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 20, color: iconColor ?? CorsoColors.navy),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: big ? 2 : 1,
                    overflow: TextOverflow.ellipsis,
                    style: CorsoFonts.manrope(
                      size: 15,
                      weight: subtitle == null
                          ? FontWeight.w800
                          : FontWeight.w700,
                      color: CorsoColors.navy,
                    ),
                  ),
                  if (subtitle != null)
                    Text(
                      subtitle!,
                      maxLines: big ? 2 : 1,
                      overflow: TextOverflow.ellipsis,
                      style: CorsoFonts.manrope(
                        size: 13,
                        color: CorsoColors.asphalt,
                      ),
                    ),
                ],
              ),
            ),
            if (trailing != null)
              Text(
                trailing!,
                style: CorsoFonts.manrope(
                  size: 13,
                  weight: FontWeight.w700,
                  color: CorsoColors.asphalt,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _PickPanel extends StatelessWidget {
  const _PickPanel({
    super.key,
    required this.place,
    required this.landmark,
    required this.onConfirm,
    this.route,
  });

  final Place place;

  /// Trajet réel ; tant qu'il manque, l'estimation « ~ » s'affiche.
  final RouteInfo? route;
  final TextEditingController landmark;
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    final inputStyle = CorsoFonts.manrope(
      size: 16,
      weight: FontWeight.w600,
      color: CorsoColors.navy,
    );
    return Container(
      padding: EdgeInsets.fromLTRB(20, 20, 20, bottom + 20),
      decoration: BoxDecoration(
        color: CorsoColors.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        boxShadow: [
          BoxShadow(
            color: CorsoColors.ink.withValues(alpha: 0.16),
            blurRadius: 30,
            offset: const Offset(0, -10),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: CorsoColors.ink,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.location_on_outlined,
                  color: Colors.white,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      place.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: CorsoFonts.manrope(
                        size: 16,
                        weight: FontWeight.w700,
                        color: CorsoColors.navy,
                      ),
                    ),
                    Text(
                      place.area,
                      style: CorsoFonts.manrope(
                        size: 13,
                        color: CorsoColors.asphalt,
                      ),
                    ),
                  ],
                ),
              ),
              // Estimation, puis trajet réel en fondu dès qu'il arrive.
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                child: Column(
                  key: ValueKey(route == null),
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      route?.durationLabel ?? place.minutesLabel,
                      key: const Key('route-duration'),
                      style: CorsoFonts.manrope(
                        size: 15,
                        weight: FontWeight.w700,
                        color: CorsoColors.navy,
                      ),
                    ),
                    Text(
                      route?.kmLabel ?? place.kmLabel,
                      style: CorsoFonts.manrope(
                        size: 13,
                        color: CorsoColors.asphalt,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (route?.congested ?? false) ...[
            const SizedBox(height: 10),
            _TrafficNote(delayMin: route!.trafficDelayMin!),
          ],
          const SizedBox(height: 14),
          Text.rich(
            TextSpan(
              text: 'Repère pour le chauffeur ',
              children: [
                TextSpan(
                  text: '(facultatif)',
                  style: CorsoFonts.manrope(
                    size: 14,
                    color: CorsoColors.asphalt,
                  ),
                ),
              ],
            ),
            style: CorsoFonts.manrope(
              size: 14,
              weight: FontWeight.w600,
              color: CorsoColors.navy,
            ),
          ),
          const SizedBox(height: 6),
          TextField(
            key: const Key('landmark-input'),
            controller: landmark,
            textCapitalization: TextCapitalization.sentences,
            style: inputStyle,
            decoration: InputDecoration(
              hintText: 'Ex. portail bleu après la pharmacie',
              hintStyle: inputStyle.copyWith(color: CorsoColors.placeholder),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 14,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: CorsoColors.border, width: 2),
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
          const SizedBox(height: 14),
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
              onPressed: onConfirm,
              child: const Text('Continuer'),
            ),
          ),
        ],
      ),
    );
  }
}

/// Aperçu du trajet entre le chargement et la livraison, dans l'espace
/// laissé libre au-dessus du panneau de confirmation.
class _RoutePreview extends StatelessWidget {
  const _RoutePreview({
    required this.panelHeight,
    required this.from,
    this.to,
    this.route,
    this.googleMaps = false,
  });

  final double panelHeight;
  final LatLng from;
  final LatLng? to;
  final RouteInfo? route;
  final bool googleMaps;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final free = box.maxHeight - panelHeight - 32;
        // Trop peu de place (texte très agrandi) : rien plutôt qu'une bande.
        if (panelHeight == 0 || free < 120) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
          child: Align(
            alignment: Alignment.topCenter,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: SizedBox(
                height: free,
                width: double.infinity,
                child: googleMaps && to != null
                    ? Semantics(
                        label: route == null
                            ? 'Carte du trajet'
                            : 'Carte du trajet, ${route!.kmLabel}, '
                                  '${route!.durationLabel} avec le trafic',
                        excludeSemantics: true,
                        child: GoogleMapView(
                          center: from,
                          destination: to,
                          route: route?.points,
                          traffic: true,
                          interactive: false,
                        ),
                      )
                    : const TripMap(routeProgress: 1),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// « 12 min de bouchons en ce moment » : le trafic pèse sur la durée.
class _TrafficNote extends StatelessWidget {
  const _TrafficNote({required this.delayMin});

  final int delayMin;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('traffic-note'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: CorsoColors.orangeSoft,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(Icons.traffic_rounded, size: 20, color: CorsoColors.orangeDark),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '$delayMin min de bouchons en ce moment, déjà comptées '
              'dans la durée.',
              style: CorsoFonts.manrope(
                size: 15,
                weight: FontWeight.w600,
                color: CorsoColors.orangeDark,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
