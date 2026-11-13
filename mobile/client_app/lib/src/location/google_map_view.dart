import 'package:corso_core/corso_core.dart';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as gm;

/// Vraie carte Google aux couleurs CORSO, centrée sur [center], avec un
/// repère orange (chargement) et, si donné, un repère bleu nuit (livraison).
class GoogleMapView extends StatefulWidget {
  const GoogleMapView({
    super.key,
    required this.center,
    this.destination,
    this.zoom = 15,
    this.interactive = true,
    this.bottomPadding = 0,
  });

  final LatLng center;
  final LatLng? destination;
  final double zoom;

  /// Accueil : la carte se déplace au doigt ; ailleurs elle peut rester fixe.
  final bool interactive;

  /// Place cachée par un panneau en bas : la caméra s'en tient compte.
  final double bottomPadding;

  @override
  State<GoogleMapView> createState() => _GoogleMapViewState();
}

class _GoogleMapViewState extends State<GoogleMapView> {
  gm.GoogleMapController? _controller;
  gm.BitmapDescriptor? _pickupIcon;
  gm.BitmapDescriptor? _dropIcon;

  static gm.LatLng _g(LatLng p) => gm.LatLng(p.lat, p.lng);

  @override
  void initState() {
    super.initState();
    _loadIcons();
  }

  Future<void> _loadIcons() async {
    final pickup = await _dot(CorsoColors.orange);
    final drop = await _dot(CorsoColors.navy, square: true);
    if (mounted) {
      setState(() {
        _pickupIcon = pickup;
        _dropIcon = drop;
      });
    }
  }

  @override
  void didUpdateWidget(GoogleMapView old) {
    super.didUpdateWidget(old);
    if (old.center.lat != widget.center.lat ||
        old.center.lng != widget.center.lng ||
        old.destination != widget.destination) {
      _frame();
    }
  }

  void _frame() {
    final c = _controller;
    if (c == null) return;
    final d = widget.destination;
    if (d == null) {
      c.animateCamera(
        gm.CameraUpdate.newLatLngZoom(_g(widget.center), widget.zoom),
      );
      return;
    }
    final a = widget.center;
    c.animateCamera(
      gm.CameraUpdate.newLatLngBounds(
        gm.LatLngBounds(
          southwest: gm.LatLng(
            a.lat < d.lat ? a.lat : d.lat,
            a.lng < d.lng ? a.lng : d.lng,
          ),
          northeast: gm.LatLng(
            a.lat > d.lat ? a.lat : d.lat,
            a.lng > d.lng ? a.lng : d.lng,
          ),
        ),
        64,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final destination = widget.destination;
    return gm.GoogleMap(
      initialCameraPosition: gm.CameraPosition(
        target: _g(widget.center),
        zoom: widget.zoom,
      ),
      style: corsoMapStyle,
      padding: EdgeInsets.only(bottom: widget.bottomPadding),
      onMapCreated: (c) {
        _controller = c;
        if (destination != null) _frame();
      },
      markers: {
        gm.Marker(
          markerId: const gm.MarkerId('chargement'),
          position: _g(widget.center),
          icon: _pickupIcon ?? gm.BitmapDescriptor.defaultMarker,
          anchor: const Offset(0.5, 0.5),
        ),
        if (destination != null)
          gm.Marker(
            markerId: const gm.MarkerId('livraison'),
            position: _g(destination),
            icon: _dropIcon ?? gm.BitmapDescriptor.defaultMarker,
            anchor: const Offset(0.5, 0.5),
          ),
      },
      myLocationButtonEnabled: false,
      zoomControlsEnabled: false,
      mapToolbarEnabled: false,
      compassEnabled: false,
      buildingsEnabled: false,
      scrollGesturesEnabled: widget.interactive,
      zoomGesturesEnabled: widget.interactive,
      rotateGesturesEnabled: false,
      tiltGesturesEnabled: false,
      // Dans une page qui défile, la carte garde les gestes pour elle.
      gestureRecognizers: widget.interactive
          ? {Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new)}
          : const {},
    );
  }
}

/// Repère rond (chargement) ou carré (livraison) aux couleurs CORSO, avec un
/// halo, dessiné en code (pas d'image à embarquer).
Future<gm.BitmapDescriptor> _dot(Color color, {bool square = false}) async {
  const logical = 28.0;
  const ratio = 3.0;
  const px = logical * ratio;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  const c = Offset(px / 2, px / 2);
  canvas.drawCircle(c, px / 2, Paint()..color = color.withValues(alpha: 0.22));
  final white = Paint()..color = Colors.white;
  final fill = Paint()..color = color;
  if (square) {
    final r = RRect.fromRectAndRadius(
      Rect.fromCenter(center: c, width: px * 0.5, height: px * 0.5),
      const Radius.circular(8),
    );
    canvas.drawRRect(r.inflate(6), white);
    canvas.drawRRect(r, fill);
  } else {
    canvas.drawCircle(c, px * 0.27, white);
    canvas.drawCircle(c, px * 0.2, fill);
  }
  final image = await recorder.endRecording().toImage(px.toInt(), px.toInt());
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  return gm.BitmapDescriptor.bytes(
    bytes!.buffer.asUint8List(),
    width: logical,
    height: logical,
  );
}

/// Style de carte CORSO : fond clair, eau bleu pâle, routes blanches,
/// étiquettes grises, points d'intérêt masqués (moins de distractions).
const corsoMapStyle = '''
[
  {"elementType":"geometry","stylers":[{"color":"#F1EFEA"}]},
  {"elementType":"labels.text.fill","stylers":[{"color":"#6B6A68"}]},
  {"elementType":"labels.text.stroke","stylers":[{"color":"#F6F5F2"}]},
  {"featureType":"poi","stylers":[{"visibility":"off"}]},
  {"featureType":"poi.park","elementType":"geometry","stylers":[{"visibility":"on"},{"color":"#E2EAD8"}]},
  {"featureType":"transit","stylers":[{"visibility":"off"}]},
  {"featureType":"road","elementType":"geometry","stylers":[{"color":"#FFFFFF"}]},
  {"featureType":"road","elementType":"labels.icon","stylers":[{"visibility":"off"}]},
  {"featureType":"road.highway","elementType":"geometry","stylers":[{"color":"#FFE3CC"}]},
  {"featureType":"road.highway","elementType":"geometry.stroke","stylers":[{"color":"#F7C9A3"}]},
  {"featureType":"water","elementType":"geometry","stylers":[{"color":"#CFE3EE"}]},
  {"featureType":"administrative","elementType":"geometry.stroke","stylers":[{"color":"#D9D6CF"}]}
]
''';
