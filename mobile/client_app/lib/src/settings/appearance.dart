import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Apparence choisie dans Compte : automatique (suit le téléphone), claire
/// ou sombre. Gardée sur le téléphone.
class AppearanceSettings extends ChangeNotifier {
  AppearanceSettings({this.prefs});

  /// `null` : réglage non gardé (tests).
  final SharedPreferencesAsync? prefs;

  static const _key = 'apparence';

  ThemeMode _mode = ThemeMode.system;
  ThemeMode get mode => _mode;

  Future<void> load() async {
    final saved = await prefs?.getString(_key);
    final mode = ThemeMode.values.where((m) => m.name == saved).firstOrNull;
    if (mode != null && mode != _mode) {
      _mode = mode;
      notifyListeners();
    }
  }

  Future<void> setMode(ThemeMode mode) async {
    if (mode == _mode) return;
    _mode = mode;
    notifyListeners();
    await prefs?.setString(_key, mode.name);
  }
}

/// Donne le réglage d'apparence aux écrans (Compte).
class AppearanceScope extends InheritedNotifier<AppearanceSettings> {
  const AppearanceScope({
    super.key,
    required AppearanceSettings settings,
    required super.child,
  }) : super(notifier: settings);

  static AppearanceSettings? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppearanceScope>()?.notifier;
}
