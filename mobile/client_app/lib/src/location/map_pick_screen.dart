import 'dart:async';
import 'dart:math' as math;

import 'package:corso_core/corso_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as gm;

import '../home/city_map.dart';
import 'google_map_view.dart';
import 'location_service.dart';

/// Lieu que l'on place sur la carte.
enum MapPickPurpose {
  pickup(
    'Chargement',
    'Charger ici',
    'Placez le repère sur le lieu de chargement',
  ),
  destination(
    'Livraison',
    'Livrer ici',
    'Placez le repère sur le lieu de livraison',
  ),
  saved(
    'Adresse',
    'Choisir ce lieu',
    'Placez le repère sur l\'adresse à enregistrer',
  );

  const MapPickPurpose(this.label, this.action, this.hint);

  final String label;
  final String action;
  final String hint;
}

/// « Choisir sur la carte » : la carte glisse sous un repère fixe ; l'adresse
/// du point s'affiche dès que la carte s'arrête. Renvoie le [Place] choisi
/// (avec sa position) par `context.pop`.
class MapPickScreen extends StatefulWidget {
  const MapPickScreen({
    super.key,
    required this.places,
    required this.location,
    required this.start,
    required this.purpose,
    this.googleMaps = false,
  });

  final PlaceSearch places;
  final LocationService location;
  final LatLng start;
  final MapPickPurpose purpose;
  final bool googleMaps;

  @override
  State<MapPickScreen> createState() => _MapPickScreenState();
}

class _MapPickScreenState extends State<MapPickScreen> {
  late LatLng _center = widget.start;
  Place? _place;
  bool _moving = false;
  bool _looking = false;
  bool _locating = false;
  String? _problem;
  int _lookupId = 0;
  Timer? _settle;

  /// Carte de démonstration (sans Google) : décalage du dessin en pixels.
  Offset _drag = Offset.zero;

  gm.GoogleMapController? _controller;

  @override
  void initState() {
    super.initState();
    _lookup();
  }

  @override
  void dispose() {
    _settle?.cancel();
    super.dispose();
  }

  void _onMove(LatLng center) {
    _settle?.cancel();
    setState(() {
      _center = center;
      _moving = true;
    });
  }

  void _onIdle() {
    if (!_moving) return;
    setState(() => _moving = false);
    _lookup();
  }

  Future<void> _lookup() async {
    final id = ++_lookupId;
    final at = _center;
    if (!inIvoryCoast(at)) {
      setState(() {
        _place = null;
        _looking = false;
        _problem = 'CORSO livre uniquement en Côte d\'Ivoire.';
      });
      return;
    }
    setState(() {
      _looking = true;
      _problem = null;
    });
    Place place;
    try {
      place = await widget.places.reverse(at);
    } on ApiException catch (e) {
      if (e.code == 'HORS_ZONE') {
        if (mounted && id == _lookupId) {
          setState(() {
            _place = null;
            _looking = false;
            _problem = e.message;
          });
        }
        return;
      }
      // Sans adresse connue (ou sans réseau), le point reste utilisable :
      // le chauffeur suit la position GPS.
      place = Place.at(
        id: mapPointId(at),
        name: 'Point choisi sur la carte',
        area: '',
        position: at,
      );
    }
    if (!mounted || id != _lookupId) return;
    setState(() {
      _place = place;
      _looking = false;
    });
  }

  Future<void> _locate() async {
    setState(() => _locating = true);
    final here = await widget.location.current();
    if (!mounted) return;
    setState(() => _locating = false);
    if (here == null) {
      _say(
        'Position introuvable. Activez la localisation du téléphone et '
        'autorisez CORSO à l\'utiliser.',
      );
      return;
    }
    final c = _controller;
    if (c != null) {
      // La carte bouge, puis _onIdle cherche l'adresse.
      await c.animateCamera(gm.CameraUpdate.newLatLng(_g(here)));
    } else {
      setState(() {
        _center = here;
        _drag = Offset.zero;
      });
      _lookup();
    }
  }

  void _confirm() {
    final place = _place;
    if (place == null || _moving || _looking) return;
    HapticFeedback.selectionClick();
    context.pop(place);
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

  static gm.LatLng _g(LatLng p) => gm.LatLng(p.lat, p.lng);

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    final pickup = widget.purpose == MapPickPurpose.pickup;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        body: Stack(
          children: [
            Positioned.fill(
              child: widget.googleMaps ? _googleMap() : _demoMap(),
            ),
            // Repère fixe au centre ; il se soulève pendant le déplacement.
            Positioned.fill(
              child: IgnorePointer(
                child: Center(
                  child: _Pin(
                    color: pickup ? CorsoColors.orange : CorsoColors.ink,
                    lifted: _moving,
                  ),
                ),
              ),
            ),
            Positioned(
              top: padding.top + 12,
              left: 16,
              right: 16,
              child: Row(
                children: [
                  _RoundButton(
                    icon: Icons.arrow_back_ios_new_rounded,
                    label: 'Retour',
                    onTap: () => context.pop(),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: CorsoColors.surface,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: _shadow,
                      ),
                      child: Text(
                        widget.purpose.hint,
                        style: CorsoFonts.manrope(
                          size: 15,
                          weight: FontWeight.w700,
                          color: CorsoColors.navy,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Positioned(
              left: 16,
              right: 16,
              bottom: padding.bottom + 16,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  _RoundButton(
                    key: const Key('map-pick-locate'),
                    icon: _locating
                        ? Icons.more_horiz_rounded
                        : Icons.my_location_rounded,
                    label: 'Ma position',
                    onTap: _locating ? null : _locate,
                  ),
                  const SizedBox(height: 12),
                  _AddressCard(
                    purpose: widget.purpose,
                    place: _place,
                    busy: _moving || _looking,
                    problem: _problem,
                    onConfirm: _confirm,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _googleMap() {
    return gm.GoogleMap(
      initialCameraPosition: gm.CameraPosition(
        target: _g(widget.start),
        zoom: 17,
      ),
      style: corsoMapStyle,
      // Le repère reste au centre de la partie visible de la carte.
      onMapCreated: (c) => _controller = c,
      onCameraMoveStarted: () => setState(() => _moving = true),
      onCameraMove: (p) =>
          _onMove(LatLng(p.target.latitude, p.target.longitude)),
      onCameraIdle: _onIdle,
      myLocationButtonEnabled: false,
      zoomControlsEnabled: false,
      mapToolbarEnabled: false,
      compassEnabled: false,
      rotateGesturesEnabled: false,
      tiltGesturesEnabled: false,
      gestureRecognizers: {
        Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new),
      },
    );
  }

  /// Sans Google (démonstration, tests) : le dessin du quartier glisse ;
  /// environ 4 m par pixel, comme une carte au zoom 15.
  Widget _demoMap() {
    const degreesPerPixel = 0.00004;
    return GestureDetector(
      key: const Key('map-pick-surface'),
      behavior: HitTestBehavior.opaque,
      onPanUpdate: (d) {
        _drag += d.delta;
        final lat = widget.start.lat + _drag.dy * degreesPerPixel;
        final lng =
            widget.start.lng -
            _drag.dx *
                degreesPerPixel /
                math.cos(widget.start.lat * math.pi / 180);
        _onMove(LatLng(lat, lng));
      },
      onPanEnd: (_) =>
          _settle = Timer(const Duration(milliseconds: 150), _onIdle),
      child: ClipRect(
        child: Transform.translate(
          offset: Offset(_drag.dx.remainder(390), _drag.dy.remainder(360)),
          child: const OverflowBox(
            maxWidth: double.infinity,
            maxHeight: double.infinity,
            child: SizedBox(width: 1200, height: 1400, child: CityMap()),
          ),
        ),
      ),
    );
  }
}

final _shadow = [
  BoxShadow(
    color: CorsoColors.ink.withValues(alpha: 0.15),
    blurRadius: 20,
    offset: const Offset(0, 6),
  ),
];

class _Pin extends StatelessWidget {
  const _Pin({required this.color, required this.lifted});

  final Color color;
  final bool lifted;

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    // La pointe du repère est sur le centre de la carte.
    return Transform.translate(
      offset: const Offset(0, -26),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedSlide(
            offset: lifted && !still ? const Offset(0, -0.25) : Offset.zero,
            duration: const Duration(milliseconds: 160),
            child: Icon(Icons.location_on_rounded, size: 52, color: color),
          ),
          Container(
            width: 8,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.25),
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        ],
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: CorsoColors.surface,
      shape: const CircleBorder(),
      elevation: 3,
      shadowColor: CorsoColors.ink.withValues(alpha: 0.3),
      child: IconButton(
        onPressed: onTap,
        tooltip: label,
        style: IconButton.styleFrom(
          minimumSize: const Size.square(48),
          foregroundColor: CorsoColors.navy,
        ),
        icon: Icon(icon),
      ),
    );
  }
}

class _AddressCard extends StatelessWidget {
  const _AddressCard({
    required this.purpose,
    required this.place,
    required this.busy,
    required this.problem,
    required this.onConfirm,
  });

  final MapPickPurpose purpose;
  final Place? place;
  final bool busy;
  final String? problem;
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) {
    final title = problem != null
        ? 'Hors zone'
        : busy || place == null
        ? 'Recherche de l\'adresse…'
        : place!.name;
    final subtitle = problem ?? (busy ? null : place?.area);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: CorsoColors.surface,
        borderRadius: BorderRadius.circular(22),
        boxShadow: _shadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            purpose.label,
            style: CorsoFonts.manrope(size: 13, color: CorsoColors.asphalt),
          ),
          const SizedBox(height: 2),
          Semantics(
            liveRegion: true,
            child: Text(
              title,
              key: const Key('map-pick-address'),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: CorsoFonts.manrope(
                size: 17,
                weight: FontWeight.w800,
                color: CorsoColors.navy,
              ),
            ),
          ),
          if (subtitle != null && subtitle.isNotEmpty)
            Text(
              subtitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: CorsoFonts.manrope(
                size: 15,
                color: problem != null
                    ? CorsoColors.error
                    : CorsoColors.asphalt,
              ),
            ),
          const SizedBox(height: 14),
          FilledButton(
            key: const Key('map-pick-confirm'),
            onPressed: busy || place == null || problem != null
                ? null
                : onConfirm,
            child: Text(purpose.action),
          ),
        ],
      ),
    );
  }
}
