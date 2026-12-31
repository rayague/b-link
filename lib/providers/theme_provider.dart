import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Thème de l'app : clair par défaut, mémorisé entre les lancements.
class ThemeProvider extends ChangeNotifier {
  static const prefsKey = 'theme_mode';

  static const _channel = MethodChannel('b_link/theme');

  ThemeMode _mode;

  /// [initial] : choix déjà lu au démarrage ([savedMode]). Sans lui, l'app
  /// s'afficherait en clair un instant avant de passer en sombre.
  ThemeProvider({ThemeMode? initial}) : _mode = initial ?? ThemeMode.light {
    if (initial == null) {
      _restore();
    } else {
      _tellSystem();
    }
  }

  /// Thème enregistré, clair par défaut.
  static Future<ThemeMode> savedMode() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return ThemeMode.values.asNameMap()[prefs.getString(prefsKey)] ??
          ThemeMode.light;
    } catch (_) {
      return ThemeMode.light;
    }
  }

  ThemeMode get mode => _mode;

  Future<void> _restore() async {
    final saved = await savedMode();
    if (saved == _mode) return;
    _mode = saved;
    notifyListeners();
  }

  /// L'écran de lancement d'Android prend la même teinte que l'app
  /// (MainActivity.kt, Android 12+).
  Future<void> _tellSystem() async {
    try {
      await _channel.invokeMethod<void>('set', _mode.name);
    } catch (_) {}
  }

  void setMode(ThemeMode m) {
    _mode = m;
    notifyListeners();
    _tellSystem();
    SharedPreferences.getInstance()
        .then((p) => p.setString(prefsKey, m.name))
        .catchError((_) => false);
  }

  /// Bascule entre clair et sombre.
  void toggleTheme() =>
      setMode(_mode == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark);
}
