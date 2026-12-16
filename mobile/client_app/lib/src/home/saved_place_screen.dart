import 'dart:async';

import 'package:corso_core/corso_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../location/map_pick_screen.dart';
import '../order/destination_screen.dart';

/// « Nouvelle adresse » (Compte) : on trouve le lieu (recherche ou carte),
/// puis on lui donne un nom. Revient avec l'adresse enregistrée.
class SavedPlaceScreen extends StatefulWidget {
  const SavedPlaceScreen({
    super.key,
    required this.places,
    required this.start,
  });

  final PlaceSearch places;

  /// Où ouvrir la carte (point de chargement actuel).
  final LatLng start;

  @override
  State<SavedPlaceScreen> createState() => _SavedPlaceScreenState();
}

/// Noms proposés : un appui suffit (Apple, Entering data : « offer choices
/// instead of requiring text entry »).
const _suggestedNames = [
  'Maison',
  'Bureau',
  'Boutique',
  'Entrepôt',
  'Chantier',
];

class _SavedPlaceScreenState extends State<SavedPlaceScreen> {
  final _query = TextEditingController();
  final _name = TextEditingController();
  final _nameFocus = FocusNode();
  List<Place> _results = const [];
  int _searchId = 0;
  bool _busy = false;
  String? _error;

  /// Lieu trouvé ; `null` tant qu'on cherche.
  Place? _place;

  @override
  void initState() {
    super.initState();
    _name.addListener(() => setState(() => _error = null));
  }

  @override
  void dispose() {
    _query.dispose();
    _name.dispose();
    _nameFocus.dispose();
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
      _found(resolved);
    } on ApiException catch (e) {
      if (mounted) _say(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickOnMap() async {
    FocusScope.of(context).unfocus();
    final place = await context.push<Place>(
      '/carte/choisir',
      extra: (MapPickPurpose.saved, widget.start),
    );
    if (place != null && mounted) _found(place);
  }

  void _found(Place place) {
    setState(() => _place = place);
    _nameFocus.requestFocus();
  }

  bool get _canSave => !_busy && _name.text.trim().isNotEmpty;

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final saved = await widget.places.savePlace(_place!, _name.text);
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      context.pop(saved);
    } on ApiException catch (e) {
      if (mounted) {
        setState(
          () => _error = switch (e.code) {
            'HORS_ZONE' => "CORSO livre uniquement en Côte d'Ivoire.",
            'RESEAU' => 'Pas de connexion. Vérifiez le réseau et réessayez.',
            _ => e.message,
          },
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _say(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
          backgroundColor: CorsoColors.navy,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final place = _place;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          foregroundColor: CorsoColors.navy,
          centerTitle: false,
          leading: IconButton(
            // Étape « nom » : retour à la recherche, pas au Compte.
            onPressed: place == null
                ? () => context.pop()
                : () => setState(() => _place = null),
            tooltip: place == null ? 'Retour au compte' : 'Changer de lieu',
            icon: const Icon(Icons.arrow_back_ios_new_rounded),
          ),
          title: Text(
            place == null ? 'Nouvelle adresse' : 'Nommer l\'adresse',
            style: CorsoFonts.saira(size: 22, color: CorsoColors.navy),
          ),
        ),
        body: place == null ? _search() : _naming(place),
        bottomNavigationBar: place == null ? null : _saveBar(),
      ),
    );
  }

  Widget _search() {
    final query = _query.text.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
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
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            children: [
              if (query.isEmpty)
                PlaceRow(
                  key: const Key('saved-on-map'),
                  icon: Icons.location_on_outlined,
                  iconColor: CorsoColors.orangeDark,
                  iconBackground: CorsoColors.orangeSoft,
                  title: 'Choisir sur la carte',
                  subtitle: 'Pratique pour un lieu sans adresse',
                  onTap: _pickOnMap,
                )
              else if (_results.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: Text(
                    'Aucune adresse trouvée. Essayez un quartier ou un '
                    'repère connu, ou choisissez sur la carte.',
                    style: CorsoFonts.manrope(
                      size: 15,
                      color: CorsoColors.asphalt,
                      height: 1.5,
                    ),
                  ),
                )
              else
                for (final p in _results)
                  PlaceRow(
                    key: Key('saved-result-${p.id}'),
                    icon: Icons.location_on_outlined,
                    title: p.name,
                    subtitle: p.area,
                    onTap: () => _choose(p),
                  ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _naming(Place place) {
    final style = CorsoFonts.manrope(
      size: 17,
      weight: FontWeight.w600,
      color: CorsoColors.navy,
    );
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: CorsoColors.background,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.location_on_rounded,
                color: CorsoColors.orangeDark,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      place.name,
                      key: const Key('saved-place-name'),
                      style: CorsoFonts.manrope(
                        size: 17,
                        weight: FontWeight.w700,
                        color: CorsoColors.navy,
                      ),
                    ),
                    if (place.area.isNotEmpty)
                      Text(
                        place.area,
                        style: CorsoFonts.manrope(
                          size: 15,
                          color: CorsoColors.asphalt,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        Semantics(
          header: true,
          child: Text(
            'Comment l\'appeler ?',
            style: CorsoFonts.manrope(
              size: 18,
              weight: FontWeight.w800,
              color: CorsoColors.navy,
            ),
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          key: const Key('saved-label'),
          controller: _name,
          focusNode: _nameFocus,
          maxLength: 40,
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) {
            if (_canSave) _save();
          },
          style: style,
          decoration: InputDecoration(
            hintText: 'Ex. : Entrepôt Yopougon',
            hintStyle: style.copyWith(color: CorsoColors.placeholder),
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final n in _suggestedNames)
              ActionChip(
                key: Key('saved-name-$n'),
                label: Text(n),
                labelStyle: CorsoFonts.manrope(
                  size: 16,
                  weight: FontWeight.w600,
                  color: CorsoColors.navy,
                ),
                materialTapTargetSize: MaterialTapTargetSize.padded,
                onPressed: () {
                  HapticFeedback.selectionClick();
                  _name.text = n;
                  _name.selection = TextSelection.collapsed(offset: n.length);
                },
              ),
          ],
        ),
      ],
    );
  }

  Widget _saveBar() => DecoratedBox(
    decoration: const BoxDecoration(
      color: Colors.white,
      border: Border(top: BorderSide(color: CorsoColors.border)),
    ),
    child: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_error != null) ...[
              Semantics(
                liveRegion: true,
                child: Text(
                  _error!,
                  key: const Key('saved-error'),
                  style: CorsoFonts.manrope(
                    size: 15,
                    weight: FontWeight.w600,
                    color: CorsoColors.error,
                  ),
                ),
              ),
              const SizedBox(height: 10),
            ],
            FilledButton(
              key: const Key('saved-save'),
              onPressed: _canSave ? _save : null,
              child: _busy
                  ? const SizedBox.square(
                      dimension: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: Colors.white,
                      ),
                    )
                  : const Text('Enregistrer l\'adresse'),
            ),
          ],
        ),
      ),
    ),
  );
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
      key: const Key('saved-search'),
      controller: controller,
      autofocus: true,
      onChanged: onChanged,
      textInputAction: TextInputAction.search,
      autocorrect: false,
      style: style,
      decoration: InputDecoration(
        hintText: 'Chercher l\'adresse',
        hintStyle: style.copyWith(color: CorsoColors.placeholder),
        prefixIcon: const Icon(
          Icons.search_rounded,
          color: CorsoColors.asphalt,
        ),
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
