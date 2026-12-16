import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../order/order_draft.dart';
import '../order/trip.dart';

/// Affiche une notification du téléphone.
abstract interface class Notifier {
  /// Demande l'autorisation (iOS, Android 13+) ; `true` si accordée.
  Future<bool> requestPermission();
  Future<void> show(TripAlert alert);
}

/// Contenu d'une alerte de course. Jamais le code de livraison : une
/// notification se lit sur l'écran verrouillé.
@immutable
class TripAlert {
  const TripAlert(this.title, this.body, {this.urgent = false});

  final String title;
  final String body;

  /// Concerne l'instant présent (le transporteur est là) : peut passer
  /// un mode Concentration (« Time Sensitive » sur iOS).
  final bool urgent;

  @override
  String toString() => '$title — $body';
}

/// Alertes aux étapes de la course, quand l'appli n'est pas à l'écran (à
/// l'écran, le suivi montre déjà l'étape). Le client peut les couper dans
/// Compte ; l'autorisation du système est demandée à la première commande,
/// au moment où elle sert.
class TripAlerts extends ChangeNotifier with WidgetsBindingObserver {
  TripAlerts({required this.trip, required this.notifier, this.prefs});

  final TripController trip;
  final Notifier notifier;

  /// `null` : réglage non gardé (tests).
  final SharedPreferencesAsync? prefs;

  static const _enabledKey = 'alertes_course';
  static const _askedKey = 'alertes_course_demandees';

  bool _enabled = true;
  bool _asked = false;
  bool _foreground = true;
  TripPhase? _last;
  bool _wasLive = false;

  bool get enabled => _enabled;

  /// L'autorisation du système a déjà été demandée.
  bool get asked => _asked;

  Future<void> attach() async {
    final p = prefs;
    if (p != null) {
      _enabled = await p.getBool(_enabledKey) ?? true;
      _asked = await p.getBool(_askedKey) ?? false;
    }
    WidgetsBinding.instance.addObserver(this);
    _last = trip.phase;
    _wasLive = trip.isLive;
    trip.addListener(_onTrip);
    notifyListeners();
  }

  Future<void> setEnabled(bool value) async {
    _enabled = value;
    notifyListeners();
    await prefs?.setBool(_enabledKey, value);
    if (value) await _askOnce();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
  }

  /// Tests : l'appli passe en arrière-plan.
  @visibleForTesting
  set foreground(bool value) => _foreground = value;

  void _onTrip() {
    final phase = trip.phase;
    final live = trip.isLive;
    // Nouvelle commande : c'est le moment de demander l'autorisation.
    if (live && !_wasLive && _enabled) _askOnce();
    final changed = phase != _last;
    _last = phase;
    _wasLive = live;
    if (!changed || !_enabled || _foreground || trip.isCancelled) return;
    final alert = alertFor(trip);
    if (alert != null) notifier.show(alert);
  }

  Future<void> _askOnce() async {
    if (_asked) return;
    _asked = true;
    await prefs?.setBool(_askedKey, true);
    await notifier.requestPermission();
  }

  @override
  void dispose() {
    trip.removeListener(_onTrip);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}

/// Alerte de l'étape où en est [trip] ; `null` pour les étapes sans
/// nouvelle à donner (recherche, paiement en cours).
TripAlert? alertFor(TripController trip) {
  final name = trip.carrier?.shortName ?? 'Le transporteur';
  return switch (trip.phase) {
    TripPhase.searching || TripPhase.paying => null,
    TripPhase.booked => TripAlert(
      'Course confirmée',
      '$name viendra ${formatWhenLong(trip.scheduledAt!)}.',
    ),
    TripPhase.enRoute => TripAlert(
      'Transporteur en route',
      '$name arrive au chargement dans environ ${trip.pickupMinutes} min.',
    ),
    TripPhase.loading => TripAlert(
      'Transporteur arrivé',
      '$name est au point de chargement.',
      urgent: true,
    ),
    TripPhase.delivering => TripAlert(
      'Livraison en cours',
      'Paiement reçu. En route vers ${trip.destination.name}.',
    ),
    TripPhase.delivered => TripAlert(
      'Marchandise livrée',
      'Livrée à ${trip.destination.name}.',
    ),
  };
}

/// Notifications du téléphone (flutter_local_notifications).
class LocalNotifier implements Notifier {
  final _plugin = FlutterLocalNotificationsPlugin();
  Future<void>? _ready;

  static const _channel = AndroidNotificationDetails(
    'course',
    'Suivi de course',
    channelDescription:
        'Étapes de votre course : transporteur en route, '
        'arrivé, livraison.',
    importance: Importance.high,
    priority: Priority.high,
  );

  Future<void> _init() => _ready ??= _plugin.initialize(
    settings: const InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      // L'autorisation est demandée plus tard, à la première commande.
      iOS: DarwinInitializationSettings(
        requestAlertPermission: false,
        requestSoundPermission: false,
        requestBadgePermission: false,
      ),
    ),
  );

  @override
  Future<bool> requestPermission() async {
    try {
      await _init();
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      final ios = _plugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >();
      return await android?.requestNotificationsPermission() ??
          await ios?.requestPermissions(alert: true, sound: true) ??
          false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> show(TripAlert alert) async {
    try {
      await _init();
      await _plugin.show(
        // Une seule alerte de course à la fois : la nouvelle remplace
        // l'ancienne (pas de pile dans le centre de notifications).
        id: 1,
        title: alert.title,
        body: alert.body,
        notificationDetails: NotificationDetails(
          android: _channel,
          iOS: DarwinNotificationDetails(
            threadIdentifier: 'course',
            interruptionLevel: alert.urgent
                ? InterruptionLevel.timeSensitive
                : InterruptionLevel.active,
          ),
        ),
      );
    } catch (_) {
      // Pas de notification : le suivi dans l'appli reste à jour.
    }
  }
}

/// Tests et démonstration : garde les alertes au lieu de les afficher.
class FakeNotifier implements Notifier {
  FakeNotifier({this.granted = true});

  final bool granted;
  final List<TripAlert> shown = [];
  int permissionRequests = 0;

  @override
  Future<bool> requestPermission() async {
    permissionRequests++;
    return granted;
  }

  @override
  Future<void> show(TripAlert alert) async => shown.add(alert);
}
