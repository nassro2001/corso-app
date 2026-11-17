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

class CarrierInfo {
  const CarrierInfo({
    required this.firstName,
    required this.lastName,
    required this.rating,
    required this.trips,
    required this.vehicle,
    required this.plate,
  });

  final String firstName;
  final String lastName;
  final double rating;
  final int trips;
  final String vehicle;
  final String plate;

  String get fullName => '$firstName $lastName';
  String get initials => '${firstName[0]}${lastName[0]}'.toUpperCase();
  String get ratingLabel => rating.toStringAsFixed(1).replaceAll('.', ',');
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
  String _deliveryCode = '';
  MobileMoney _operator = MobileMoney.orange;
  DateTime? _deliveredAt;
  Timer? _timer;

  /// Commande enregistrée sur le serveur (`null` : démonstration).
  String? courseId;

  // Résumé figé au moment de « Commander ».
  /// « Ma position actuelle » ou « Zone 4, Marcory ».
  String pickupLabel = 'Zone 4, Marcory';
  late Place destination;
  late VehicleCategory vehicle;
  late int price;
  DateTime? scheduledAt;

  TripPhase get phase => _phase;
  double get searchProgress => _searchProgress;
  CarrierInfo? get carrier => _carrier;
  String get deliveryCode => _deliveryCode;
  MobileMoney get operator => _operator;
  DateTime? get deliveredAt => _deliveredAt;

  set operator(MobileMoney value) {
    _operator = value;
    notifyListeners();
  }

  /// Lance la recherche d'un transporteur (aucun paiement à ce stade).
  void start(
    OrderDraft draft,
    int quotedPrice, {
    String? courseId,
    String? deliveryCode,
  }) {
    this.courseId = courseId;
    pickupLabel = draft.pickupLabel;
    destination = draft.destination!;
    vehicle = draft.vehicle;
    scheduledAt = draft.scheduledAt;
    price = quotedPrice;
    _carrier = null;
    _deliveredAt = null;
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

  /// Un transporteur a accepté : il vient au chargement.
  void _found() {
    _searchProgress = 1;
    _carrier = const CarrierInfo(
      firstName: 'Koffi',
      lastName: 'Yao',
      rating: 4.8,
      trips: 312,
      vehicle: 'Camion 3,5 t bâché · blanc',
      plate: 'AB 4521 CI',
    );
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

  /// Annulation par le client avant le chargement : rien n'a été payé.
  void cancel() {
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
