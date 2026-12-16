import 'dart:async';

import 'package:corso_core/corso_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../location/location_service.dart';
import '../location/map_pick_screen.dart';
import 'destination_screen.dart';
import 'order_draft.dart';

/// « Où charger ? » : le client change le lieu de chargement (sa position,
/// une adresse enregistrée ou récente, une recherche). Ouvert par
/// « Modifier » sur l'écran Adresse ; revient en arrière une fois choisi.
class PickupScreen extends StatefulWidget {
  const PickupScreen({
    super.key,
    required this.places,
    required this.draft,
    required this.location,
  });

  final PlaceSearch places;
  final OrderDraft draft;
  final LocationService location;

  @override
  State<PickupScreen> createState() => _PickupScreenState();
}

class _PickupScreenState extends State<PickupScreen> {
  final _query = TextEditingController();
  List<Place> _results = const [];
  int _searchId = 0;
  bool _busy = false;
  bool _locating = false;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _onQuery(String value) async {
    final id = ++_searchId;
    setState(() {});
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
    if (_busy) return;
    HapticFeedback.selectionClick();
    FocusScope.of(context).unfocus();
    setState(() => _busy = true);
    try {
      final resolved = await widget.places.resolve(place);
      if (!mounted) return;
      if (resolved.position == null) {
        _say('Adresse sans position. Choisissez-en une autre.');
        return;
      }
      widget.draft.setPickup(resolved);
      context.pop();
    } on ApiException catch (e) {
      if (mounted) _say(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _useMyPosition() async {
    if (_locating) return;
    HapticFeedback.selectionClick();
    setState(() => _locating = true);
    final here = await widget.location.current();
    if (!mounted) return;
    setState(() => _locating = false);
    if (here == null) {
      _say(
        'Position introuvable. Activez la localisation, ou cherchez '
        'l\'adresse de chargement.',
      );
      return;
    }
    widget.draft.setPickupFromGps(here, chosen: true);
    context.pop();
  }

  Future<void> _pickOnMap() async {
    FocusScope.of(context).unfocus();
    final place = await context.push<Place>(
      '/carte/choisir',
      extra: (MapPickPurpose.pickup, widget.draft.pickup),
    );
    if (place == null || !mounted) return;
    widget.draft.setPickup(place);
    context.pop();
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

  @override
  Widget build(BuildContext context) {
    final query = _query.text.trim();
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: CorsoColors.isDark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      child: Scaffold(
        body: SafeArea(
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 16, 0),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: () => context.pop(),
                      tooltip: 'Retour',
                      style: IconButton.styleFrom(
                        minimumSize: const Size.square(48),
                        foregroundColor: CorsoColors.navy,
                      ),
                      icon: const Icon(Icons.arrow_back_ios_new_rounded),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(
                          'Où charger ?',
                          style: CorsoFonts.saira(
                            size: 24,
                            color: CorsoColors.navy,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
                child: _SearchField(
                  controller: _query,
                  onChanged: _onQuery,
                  onClear: () {
                    _query.clear();
                    _onQuery('');
                  },
                ),
              ),
              if (_busy) const LinearProgressIndicator(minHeight: 2),
              Expanded(child: query.isEmpty ? _suggestions() : _found()),
            ],
          ),
        ),
      ),
    );
  }

  Widget _suggestions() {
    final current = widget.draft.pickupLabel;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      children: [
        Semantics(
          liveRegion: true,
          child: Text(
            'Actuellement : $current',
            key: const Key('current-pickup'),
            style: CorsoFonts.manrope(size: 15, color: CorsoColors.asphalt),
          ),
        ),
        const SizedBox(height: 4),
        PlaceRow(
          key: const Key('pickup-my-position'),
          icon: Icons.my_location_rounded,
          iconColor: CorsoColors.orangeDark,
          iconBackground: CorsoColors.orangeSoft,
          title: _locating ? 'Recherche de votre position…' : 'Ma position',
          subtitle: 'Le camion vient là où vous êtes',
          onTap: _useMyPosition,
        ),
        PlaceRow(
          key: const Key('pickup-on-map'),
          icon: Icons.location_on_outlined,
          iconColor: CorsoColors.orangeDark,
          iconBackground: CorsoColors.orangeSoft,
          title: 'Choisir sur la carte',
          onTap: _pickOnMap,
        ),
        if (widget.places.saved.isNotEmpty) ...[
          const PlaceSectionTitle('Enregistrées'),
          for (final p in widget.places.saved)
            PlaceRow(
              icon: Icons.star_outline_rounded,
              title: p.label ?? p.name,
              subtitle: '${p.name} · ${p.area}',
              onTap: () => _choose(p),
            ),
        ],
        if (widget.places.recent.isNotEmpty) ...[
          const PlaceSectionTitle('Récentes'),
          for (final p in widget.places.recent)
            PlaceRow(
              icon: Icons.history_rounded,
              title: p.name,
              subtitle: p.area,
              onTap: () => _choose(p),
            ),
        ],
      ],
    );
  }

  Widget _found() {
    if (_results.isEmpty) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
        child: Text(
          'Aucune adresse trouvée. Essayez un quartier ou un repère connu.',
          style: CorsoFonts.manrope(
            size: 15,
            color: CorsoColors.asphalt,
            height: 1.5,
          ),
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
            onTap: () => _choose(p),
          ),
      ],
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({
    required this.controller,
    required this.onChanged,
    required this.onClear,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final style = CorsoFonts.manrope(
      size: 17,
      weight: FontWeight.w600,
      color: CorsoColors.navy,
    );
    return TextField(
      key: const Key('pickup-input'),
      controller: controller,
      autofocus: false,
      onChanged: onChanged,
      textInputAction: TextInputAction.search,
      autocorrect: false,
      style: style,
      decoration: InputDecoration(
        hintText: 'Chercher une adresse de chargement',
        hintStyle: style.copyWith(color: CorsoColors.placeholder),
        prefixIcon: Icon(Icons.search_rounded, color: CorsoColors.asphalt),
        suffixIcon: ListenableBuilder(
          listenable: controller,
          builder: (context, _) => controller.text.isEmpty
              ? const SizedBox.shrink()
              : IconButton(
                  onPressed: onClear,
                  tooltip: 'Effacer la recherche',
                  color: CorsoColors.asphalt,
                  icon: const Icon(Icons.close_rounded),
                ),
        ),
        filled: true,
        fillColor: CorsoColors.background,
        contentPadding: const EdgeInsets.symmetric(vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: CorsoColors.orange, width: 2),
        ),
      ),
    );
  }
}
