import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'firebase_sync_service.dart';
import 'message_composer.dart';
import 'message_turns.dart';

/// Messages d'anniversaire vivants et jamais répétés (voir
/// [MessageComposer]).
class MessageRepository {
  static const _prefsKey = 'message_turns';
  static const _seedKey = 'message_seed';
  static const _total = 'n';
  static const _assets = {
    'en': 'assets/messages_en.txt',
    'fr': 'assets/messages_fr.txt',
  };

  static final Map<String, Future<MessageComposer>> _composers = {};

  /// Un message à la fois : deux demandes rapprochées ne doivent pas
  /// recevoir le même numéro.
  static Future<void> _queue = Future.value();

  /// Compte dont l'avancée a déjà été relue sur le serveur.
  static String? _pulled;

  final MessageTurnsRemote? _remote;

  MessageRepository({MessageTurnsRemote? remote})
      : _remote = remote ?? _defaultRemote();

  static MessageTurnsRemote? _defaultRemote() {
    try {
      return Firebase.apps.isEmpty ? null : FirebaseSyncService();
    } catch (_) {
      return null;
    }
  }

  @visibleForTesting
  static void forget() => _pulled = null;

  /// Message pour la [relation], dans la langue [lang].
  Future<String> getRandomForRelation(String relation, String name,
      {String lang = 'en'}) {
    final run = _queue.then((_) => _next(relation, name, lang));
    _queue = run.then((_) {}, onError: (_) {});
    return run;
  }

  Future<String> _next(String relation, String name, String lang) async {
    final code = lang == 'fr' ? 'fr' : 'en';
    try {
      final composer = await (_composers[code] ??= rootBundle
          .loadString(_assets[code]!)
          .then(MessageComposer.parse));
      final prefs = await SharedPreferences.getInstance();
      final turns = await _turns(prefs);
      // Une phrase du cœur par relation : son propre compteur.
      final rel = relation.toLowerCase().replaceAll(RegExp('[^a-z-]'), '');
      final turn = turns[_total] ?? 0, heart = turns[rel] ?? 0;
      final text = composer.compose(
        relation: relation,
        name: name,
        seed: await _seed(prefs),
        turn: turn,
        heartTurn: heart,
      );
      turns[_total] = turn + 1;
      if (rel.isNotEmpty) turns[rel] = heart + 1;
      await prefs.setString(_prefsKey, jsonEncode(turns));
      unawaited(_remote?.save(turns).catchError((_) {}) ?? Future.value());
      return text;
    } catch (e) {
      debugPrint('⚠️ Message non composé: $e');
      _composers.remove(code);
      return code == 'fr'
          ? 'Joyeux anniversaire {name} ! 🎂💛'.replaceAll('{name}', name)
          : 'Happy birthday {name}! 🎂💛'.replaceAll('{name}', name);
    }
  }

  /// Avancée connue : la plus grande entre l'appareil et le compte.
  Future<Map<String, int>> _turns(SharedPreferences prefs) async {
    final turns = _decode(prefs.getString(_prefsKey));
    final account = _remote?.account;
    if (account != null && _pulled != account) {
      try {
        final remote =
            await _remote!.load().timeout(const Duration(seconds: 3));
        remote.forEach((k, v) => turns[k] = max(v, turns[k] ?? 0));
        _pulled = account;
      } catch (_) {
        // Hors ligne : on réessaiera au prochain message.
      }
    }
    return turns;
  }

  static Map<String, int> _decode(String? raw) {
    try {
      return {
        for (final e in (jsonDecode(raw ?? '{}') as Map).entries)
          if (e.value is int) '${e.key}': e.value as int,
      };
    } catch (_) {
      return {};
    }
  }

  /// Deux personnes n'ont pas les messages dans le même ordre ; une même
  /// personne garde le sien sur tous ses appareils.
  Future<int> _seed(SharedPreferences prefs) async {
    final account = _remote?.account;
    if (account != null) return MessageComposer.hash(account);
    final saved = prefs.getInt(_seedKey);
    if (saved != null) return saved;
    final seed = Random().nextInt(0x7fffffff);
    await prefs.setInt(_seedKey, seed);
    return seed;
  }
}
