import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/contact.dart';
import '../utils/birthday.dart';

/// Widget Android « Prochains anniversaires » (écran d'accueil).
///
/// L'app dépose ici les prénoms et les dates ; le widget calcule lui-même
/// les jours restants (BirthdayWidget.kt). Il reste donc juste chaque matin,
/// même si l'app n'est pas ouverte.
class HomeWidgetService {
  static const _channel = MethodChannel('b_link/home_widget');

  /// Lu par BirthdayWidget.kt (préfixé « flutter. » par le plugin).
  static const prefsKey = 'home_widget_data';
  static const _max = 500;

  Future<void> update(List<Contact> contacts, String locale) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      final data = encode(contacts, locale);
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getString(prefsKey) == data) return;
      await prefs.setString(prefsKey, data);
      await _channel.invokeMethod<void>('refresh');
    } on MissingPluginException {
      // Tâche d'arrière-plan ou tests : le widget se mettra à jour seul.
    } catch (e) {
      debugPrint('⚠️ Widget non mis à jour: $e');
    }
  }

  @visibleForTesting
  static String encode(List<Contact> contacts, String locale) {
    final people = <Map<String, Object>>[];
    for (final c in contacts.take(_max)) {
      final birth = parseBirthDate(c.date);
      if (birth == null || c.name.trim().isEmpty) continue;
      people.add({
        'n': c.name.trim(),
        'm': birth.month,
        'd': birth.day,
        if (hasBirthYear(birth)) 'y': birth.year,
      });
    }
    return jsonEncode({'lang': locale == 'fr' ? 'fr' : 'en', 'people': people});
  }
}
