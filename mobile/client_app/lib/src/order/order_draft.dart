import 'package:corso_core/corso_core.dart';
import 'package:flutter/foundation.dart';

/// Commande en cours de préparation, partagée entre l'adresse (destination,
/// repère), « Votre demande » (marchandise, poids, date, aide) et les offres.
class OrderDraft extends ChangeNotifier {
  LatLng _pickup = defaultPickup;
  bool _pickupFromGps = false;
  Place? _destination;
  String _landmark = '';
  GoodsType? _goods;
  VehicleCategory? _vehicle;
  int _handlers = 0;
  DateTime? _scheduledAt;

  static const maxHandlers = 4;

  /// Point de chargement : position GPS du client, sinon Zone 4, Marcory.
  LatLng get pickup => _pickup;
  bool get pickupFromGps => _pickupFromGps;

  /// Texte affiché pour le point de chargement.
  String get pickupLabel =>
      _pickupName ??
      (_pickupFromGps ? 'Ma position actuelle' : 'Zone 4, Marcory');
  String? _pickupName;

  /// Le client a choisi lui-même le lieu de chargement : la position GPS
  /// trouvée au démarrage ne le remplace plus.
  bool get pickupChosen => _pickupChosen;
  bool _pickupChosen = false;

  void setPickupFromGps(LatLng position, {bool chosen = false}) => _set(() {
    _pickup = position;
    _destination = _destination?.from(position);
    _pickupFromGps = true;
    _pickupName = null;
    _pickupChosen = _pickupChosen || chosen;
  });

  /// Lieu de chargement choisi dans la liste ou la recherche ; [place] doit
  /// avoir une position (voir [PlaceSearch.resolve]).
  void setPickup(Place place) => _set(() {
    _pickup = place.position!;
    _destination = _destination?.from(_pickup);
    _pickupFromGps = false;
    _pickupName = place.label ?? place.name;
    _pickupChosen = true;
  });

  Place? get destination => _destination;
  String get landmark => _landmark;

  void setDestination(Place place, {String landmark = ''}) => _set(() {
    _destination = place.from(_pickup);
    _landmark = landmark.trim();
  });

  GoodsType? get goods => _goods;
  set goods(GoodsType? value) => _set(() => _goods = value);

  /// Plus petit véhicule qui convient au poids choisi.
  VehicleCategory? get vehicle => _vehicle;
  set vehicle(VehicleCategory? value) => _set(() => _vehicle = value);

  int get handlers => _handlers;
  set handlers(int value) =>
      _set(() => _handlers = value.clamp(0, maxHandlers));

  /// `null` : maintenant.
  DateTime? get scheduledAt => _scheduledAt;
  set scheduledAt(DateTime? value) => _set(() => _scheduledAt = value);

  /// Photos de la marchandise (facultatives), envoyées dès leur ajout.
  List<GoodsPhoto> get photos => List.unmodifiable(_photos);
  final List<GoodsPhoto> _photos = [];
  static const maxPhotos = 4;

  void addPhoto(GoodsPhoto photo) => _set(() => _photos.add(photo));
  void removePhoto(GoodsPhoto photo) => _set(() => _photos.remove(photo));

  /// Une photo a fini (ou raté) son envoi.
  void photoChanged() => notifyListeners();

  /// Photos déjà sur le serveur, à joindre à la commande.
  List<String> get photoIds => [
    for (final p in _photos)
      if (p.id != null) p.id!,
  ];

  /// On peut demander les offres.
  bool get isReady =>
      _destination != null && _goods != null && _vehicle != null;

  /// « Meubles · 3,5 t · maintenant · 2 personnes ».
  String get summary => [
    ?_goods?.shortLabel,
    ?_vehicle?.weightLabel,
    _scheduledAt == null ? 'maintenant' : formatWhen(_scheduledAt!),
    if (_handlers > 0) '$_handlers personne${_handlers > 1 ? 's' : ''} en aide',
  ].join(' · ');

  /// Nouvelle commande : on oublie l'adresse, la marchandise, le poids, la
  /// date et l'aide de la commande précédente. Seul le point de chargement
  /// (position GPS) est gardé. Sans notification : appelé pendant
  /// l'ouverture de l'écran Adresse, alors que l'Accueil est encore affiché.
  void startNew() {
    _destination = null;
    _landmark = '';
    _goods = null;
    _vehicle = null;
    _handlers = 0;
    _scheduledAt = null;
    _photos.clear();
  }

  void _set(VoidCallback change) {
    change();
    notifyListeners();
  }
}

/// Photo de la marchandise : gardée sur le téléphone (aperçu, suivi) et
/// envoyée au serveur ; [id] est connu une fois l'envoi réussi.
class GoodsPhoto {
  GoodsPhoto(this.bytes, {this.contentType = 'image/jpeg'});

  final Uint8List bytes;
  final String contentType;
  String? id;
  bool failed = false;

  bool get uploading => id == null && !failed;
}

/// Type d'image d'après son contenu ; `null` si le serveur la refuserait
/// (HEIC, par exemple).
String? photoContentType(Uint8List b) {
  if (b.length > 3 && b[0] == 0xff && b[1] == 0xd8 && b[2] == 0xff) {
    return 'image/jpeg';
  }
  if (b.length > 8 && b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4e) {
    return 'image/png';
  }
  if (b.length > 12 &&
      String.fromCharCodes(b.sublist(0, 4)) == 'RIFF' &&
      String.fromCharCodes(b.sublist(8, 12)) == 'WEBP') {
    return 'image/webp';
  }
  return null;
}

extension VehicleWeight on VehicleCategory {
  /// Poids maximal : « 3,5 t » (insécable).
  String get weightLabel => switch (this) {
    VehicleCategory.tricycle => '500 kg',
    VehicleCategory.pickup => '1 t',
    VehicleCategory.van => '1,5 t',
    VehicleCategory.truck3_5t => '3,5 t',
    VehicleCategory.truck5t => '5 t',
    VehicleCategory.truck10t => '10 t',
  };
}

/// « Demain · 08:00 », « jeu. 4/12 · 08:00 ».
String formatWhen(DateTime at) {
  const days = ['lun.', 'mar.', 'mer.', 'jeu.', 'ven.', 'sam.', 'dim.'];
  final now = DateTime.now();
  final diff = DateTime(
    at.year,
    at.month,
    at.day,
  ).difference(DateTime(now.year, now.month, now.day)).inDays;
  final day = switch (diff) {
    0 => 'Aujourd\'hui',
    1 => 'Demain',
    _ =>
      '${days[at.weekday - 1]} ${at.day}/${at.month.toString().padLeft(2, '0')}',
  };
  return '$day · ${at.hour.toString().padLeft(2, '0')}:'
      '${at.minute.toString().padLeft(2, '0')}';
}

/// « demain à 08:00 », « vendredi 18/12 à 08:00 » (dans une phrase).
String formatWhenLong(DateTime at) {
  const days = [
    'lundi',
    'mardi',
    'mercredi',
    'jeudi',
    'vendredi',
    'samedi',
    'dimanche',
  ];
  final now = DateTime.now();
  final diff = DateTime(
    at.year,
    at.month,
    at.day,
  ).difference(DateTime(now.year, now.month, now.day)).inDays;
  final day = switch (diff) {
    0 => 'aujourd\'hui',
    1 => 'demain',
    _ =>
      '${days[at.weekday - 1]} ${at.day}/${at.month.toString().padLeft(2, '0')}',
  };
  return '$day à ${at.hour.toString().padLeft(2, '0')}:'
      '${at.minute.toString().padLeft(2, '0')}';
}
