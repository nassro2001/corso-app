import 'dart:typed_data';

import 'dart:async';
import 'dart:math' as math;

import 'package:corso_core/corso_core.dart';
import 'package:flutter/material.dart';

import 'order_draft.dart';

/// Étapes d'une course côté client. Le paiement a lieu AU CHARGEMENT :
/// CORSO garde l'argent en séquestre et le verse au chauffeur quand le
/// destinataire donne le code de livraison.
enum TripPhase {
  searching,
  booked, // course programmée confirmée : rien ne bouge avant le jour prévu
  enRoute, // le chauffeur vient au chargement
  loading, // arrivé : le client paie une fois la marchandise chargée
  paying, // confirmation Mobile Money en attente
  delivering,
  delivered,
}

enum MobileMoney {
  orange(
    'Orange',
    'OM',
    Color(0xFFFF7900),
    CorsoColors.navy,
    'Composez #144*82# si le message ne s\'affiche pas.',
  ),
  mtn(
    'MTN',
    'MoMo',
    Color(0xFFFFCC00),
    CorsoColors.navy,
    'Validez la demande MTN MoMo reçue par notification.',
  ),
  moov(
    'Moov',
    'Flooz',
    Color(0xFF0066B3),
    Colors.white,
    'Validez la demande Moov Money avec votre code secret.',
  ),
  wave(
    'Wave',
    'W',
    Color(0xFF1DC8F2),
    CorsoColors.navy,
    'Ouvrez Wave et validez le paiement en attente.',
  );

  const MobileMoney(
    this.label,
    this.short,
    this.color,
    this.onColor,
    this.hint,
  );

  final String label;
  final String short;
  final Color color;
  final Color onColor;

  /// Ce que le client doit faire sur son téléphone.
  final String hint;
}

/// Le transporteur choisi dans les offres.
class CarrierInfo {
  const CarrierInfo({
    required this.name,
    required this.shortName,
    required this.rating,
    required this.trips,
    required this.vehicle,
    this.plate,
  });

  final String name;
  final String shortName;
  final double? rating;
  final int trips;
  final String vehicle;

  /// Plaque : viendra de l'appli transporteur.
  final String? plate;

  /// « KY » pour Koffi Yao, « TL » pour Trans Lagune.
  String get initials => name
      .split(' ')
      .where((w) => w.isNotEmpty)
      .take(2)
      .map((w) => w[0])
      .join()
      .toUpperCase();

  /// « 4,8 · 312 courses », ou « Nouveau sur CORSO ».
  String get record => rating == null
      ? 'Nouveau sur CORSO'
      : '${rating!.toStringAsFixed(1).replaceAll('.', ',')} · $trips courses';
}

/// Course en cours, SIMULÉE en attendant le serveur (matching, suivi GPS et
/// paiement Mobile Money). Les délais sont courts pour la démonstration.
class TripController extends ChangeNotifier {
  TripController({
    this.searchDuration = const Duration(seconds: 4),
    this.paymentDuration = const Duration(milliseconds: 2600),
    this.legDuration = const Duration(seconds: 10),
    math.Random? random,
  }) : _random = random ?? math.Random();

  final Duration searchDuration;
  final Duration paymentDuration;

  /// Temps de chaque trajet simulé (vers le chargement, puis la livraison).
  final Duration legDuration;
  final math.Random _random;

  TripPhase _phase = TripPhase.searching;
  double _searchProgress = 0;
  CarrierInfo? _carrier;
  CarrierInfo? _chosen;
  String _deliveryCode = '';
  MobileMoney _operator = MobileMoney.orange;
  DateTime? _deliveredAt;
  bool _cancelled = false;
  Timer? _timer;

  /// Commande enregistrée sur le serveur (`null` : démonstration).
  String? courseId;

  // Résumé figé au moment de « Commander ».
  /// « Ma position actuelle » ou « Zone 4, Marcory ».
  String pickupLabel = 'Zone 4, Marcory';
  late Place destination;
  late VehicleCategory vehicle;
  late int price;

  /// Photos de la marchandise, gardées sur le téléphone pour le suivi.
  List<Uint8List> photos = const [];

  /// Temps estimé pour arriver au chargement.
  int pickupMinutes = 0;
  DateTime? scheduledAt;

  TripPhase get phase => _phase;
  double get searchProgress => _searchProgress;

  /// Transporteur qui a confirmé.
  CarrierInfo? get carrier => _carrier;

  /// Transporteur choisi, confirmé ou pas encore.
  CarrierInfo? get chosen => _chosen;
  String get deliveryCode => _deliveryCode;
  MobileMoney get operator => _operator;
  DateTime? get deliveredAt => _deliveredAt;

  /// Course programmée pour plus tard (pas « maintenant »).
  bool get isLater =>
      scheduledAt != null && scheduledAt!.isAfter(DateTime.now());

  /// Une course est en cours : commandée, ni annulée ni livrée.
  bool get isLive =>
      _chosen != null && !_cancelled && _phase != TripPhase.delivered;

  /// Le client peut encore annuler : tant qu'il n'a pas payé.
  bool get canCancel => isLive && _phase.index < TripPhase.paying.index;

  bool get isCancelled => _cancelled;

  /// Cette course (du serveur) est celle que l'appli simule ici.
  bool follows(String id) => _chosen != null && !_cancelled && courseId == id;

  /// Étape vue par le client, pour la liste et l'Accueil.
  String get stateLabel => switch (_phase) {
    TripPhase.searching => 'En attente du transporteur',
    TripPhase.booked => 'Confirmée',
    TripPhase.enRoute => 'En route vers le chargement',
    TripPhase.loading => 'Arrivé au chargement',
    TripPhase.paying => 'Paiement en cours',
    TripPhase.delivering => 'En livraison',
    TripPhase.delivered => 'Livrée',
  };

  set operator(MobileMoney value) {
    _operator = value;
    notifyListeners();
  }

  /// Demande au transporteur choisi de confirmer (aucun paiement à ce stade).
  void start(
    OrderDraft draft,
    CarrierOffer offer, {
    String? courseId,
    String? deliveryCode,
  }) {
    this.courseId = courseId;
    pickupLabel = draft.pickupLabel;
    destination = draft.destination!;
    vehicle = offer.vehicle;
    pickupMinutes = offer.pickupMinutes;
    _chosen = CarrierInfo(
      name: offer.name,
      shortName: offer.shortName,
      rating: offer.rating,
      trips: offer.trips,
      vehicle: offer.vehicle.label,
    );
    scheduledAt = draft.scheduledAt;
    price = offer.price;
    photos = [for (final p in draft.photos) p.bytes];
    _carrier = null;
    _deliveredAt = null;
    _cancelled = false;
    _deliveryCode =
        deliveryCode ?? List.generate(4, (_) => _random.nextInt(10)).join();
    _goTo(TripPhase.searching);
    _searchProgress = 0;
    const tick = Duration(milliseconds: 200);
    final steps = searchDuration.inMilliseconds / tick.inMilliseconds;
    _timer = Timer.periodic(tick, (t) {
      _searchProgress = math.min(1, _searchProgress + 1 / steps);
      if (_searchProgress >= 1) {
        t.cancel();
        _found();
        return;
      }
      notifyListeners();
    });
  }

  /// Le transporteur choisi a accepté : il vient au chargement.
  void _found() {
    _searchProgress = 1;
    _carrier = _chosen;
    // Course programmée : le transporteur viendra le jour prévu, pas tout de
    // suite. La suite ne démarre qu'avec « Démo » (version de développement).
    if (isLater) {
      _goTo(TripPhase.booked);
      return;
    }
    _setOff();
  }

  /// Le transporteur part vers le chargement.
  void _setOff() {
    _goTo(TripPhase.enRoute);
    _timer = Timer(legDuration, () => _goTo(TripPhase.loading));
  }

  /// Paiement simulé : toujours accepté après [paymentDuration].
  void pay() {
    if (_phase != TripPhase.loading) return;
    _goTo(TripPhase.paying);
    _timer = Timer(paymentDuration, () {
      _goTo(TripPhase.delivering);
      _timer = Timer(legDuration, _deliver);
    });
  }

  void _deliver() {
    _deliveredAt = DateTime.now();
    _goTo(TripPhase.delivered);
  }

  /// Bouton « Démo » : passe à l'étape suivante sans attendre.
  void skip() {
    switch (_phase) {
      case TripPhase.searching:
        _found();
      case TripPhase.booked:
        _setOff();
      case TripPhase.enRoute:
        _goTo(TripPhase.loading);
      case TripPhase.loading:
        pay();
      case TripPhase.paying:
        _goTo(TripPhase.delivering);
        _timer = Timer(legDuration, _deliver);
      case TripPhase.delivering:
        _deliver();
      case TripPhase.delivered:
        break;
    }
  }

  /// Annulation par le client avant de payer. Sans effet une fois payé :
  /// l'argent est en séquestre et la course va jusqu'à la livraison.
  void cancel() {
    if (!canCancel) return;
    _cancelled = true;
    _timer?.cancel();
    _goTo(TripPhase.searching);
    _searchProgress = 0;
    _carrier = null;
  }

  void _goTo(TripPhase phase) {
    _timer?.cancel();
    _phase = phase;
    notifyListeners();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
