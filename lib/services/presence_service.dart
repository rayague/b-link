import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show StringCharacters;

import '../utils/birthday.dart';

/// Où en est la présence de B-Link dans le téléphone (Presence.kt).
@immutable
class PresenceStatus {
  /// Repérer les anniversaires dans les messages : activé dans B-Link.
  final bool messages;

  /// Proposer quand un contact est ajouté au carnet : activé dans B-Link.
  final bool contacts;

  /// Autorisations accordées dans le téléphone.
  final bool canReadNotifications;
  final bool canReadContacts;

  final bool canAddTile;
  final bool canPinWidget;

  /// Android 13 et plus : une app installée hors du Play Store doit d'abord
  /// être autorisée à modifier les « paramètres restreints ».
  final bool restricted;

  const PresenceStatus({
    this.messages = false,
    this.contacts = false,
    this.canReadNotifications = false,
    this.canReadContacts = false,
    this.canAddTile = false,
    this.canPinWidget = false,
    this.restricted = false,
  });

  /// Vraiment actif : voulu ici et permis par le téléphone.
  bool get messagesOn => messages && canReadNotifications;
  bool get contactsOn => contacts && canReadContacts;

  factory PresenceStatus.fromMap(Map<Object?, Object?> m) {
    bool b(String k) => m[k] == true;
    return PresenceStatus(
      messages: b('messages'),
      contacts: b('contacts'),
      canReadNotifications: b('canReadNotifications'),
      canReadContacts: b('canReadContacts'),
      canAddTile: b('canAddTile'),
      canPinWidget: b('canPinWidget'),
      restricted: b('restricted'),
    );
  }
}

/// B-Link partout dans le téléphone (Android) : suggestions depuis les
/// messages et le carnet, tuile, widget.
class PresenceService {
  static const channel = MethodChannel('b_link/presence');
  static const _routes = MethodChannel('b_link/route');

  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<T?> _call<T>(String method, [Object? args]) async {
    if (!supported) return null;
    try {
      return await channel.invokeMethod<T>(method, args);
    } on MissingPluginException {
      return null; // tests, tâche d'arrière-plan
    } on PlatformException catch (e) {
      debugPrint('⚠️ Présence ($method): $e');
      return null;
    }
  }

  Future<PresenceStatus> status() async => PresenceStatus.fromMap(
      await _call<Map<Object?, Object?>>('status') ?? const {});

  Future<void> setMessages(bool on) =>
      _call<void>('set', {'what': 'messages', 'on': on});

  Future<void> setContacts(bool on) =>
      _call<void>('set', {'what': 'contacts', 'on': on});

  /// Déconnexion : tout est coupé et oublié.
  Future<void> reset() => _call<void>('reset');

  Future<bool> openNotificationAccess() async =>
      await _call<bool>('openNotificationAccess') ?? false;

  Future<bool> openAppInfo() async =>
      await _call<bool>('openAppInfo') ?? false;

  Future<bool> addTile() async => await _call<bool>('addTile') ?? false;

  Future<bool> pinWidget() async => await _call<bool>('pinWidget') ?? false;

  /// Écrans qu'un raccourci ou une notification native peut ouvrir.
  static const allowedRoutes = {'/list', '/import', '/everywhere'};

  /// Écran demandé au lancement, puis pendant que l'app tourne.
  Future<void> listenRoutes(void Function(String) open) async {
    if (!supported) return;
    void go(Object? route) {
      if (allowedRoutes.contains(route)) open(route! as String);
    }

    _routes.setMethodCallHandler((call) async {
      if (call.method == 'open') go(call.arguments);
    });
    try {
      go(await _routes.invokeMethod<String>('take'));
    } on MissingPluginException {
      // Tests.
    }
  }
}

/// Ce qui a déclenché l'ajout rapide (QuickAddActivity.kt).
@immutable
class QuickAddRequest {
  final String? name;

  /// Sans année connue : [unknownBirthYear].
  final DateTime? birth;
  final String? phone;
  final String text;
  final String source;

  const QuickAddRequest(
      {this.name, this.birth, this.phone, this.text = '', this.source = 'shortcut'});

  static const channel = MethodChannel('b_link/quick_add');

  static Future<QuickAddRequest> read() async {
    try {
      return QuickAddRequest.fromMap(
          await channel.invokeMethod<Map<Object?, Object?>>('read') ??
              const {});
    } catch (_) {
      return const QuickAddRequest();
    }
  }

  /// Vient d'une autre app : rien n'est pris pour argent comptant.
  factory QuickAddRequest.fromMap(Map<Object?, Object?> m) {
    String? text(String key, int max) {
      final v = m[key];
      if (v is! String || v.trim().isEmpty) return null;
      final t = v.trim();
      return t.characters.take(max).toString();
    }

    final month = m['month'], day = m['day'], year = m['year'];
    DateTime? birth;
    if (month is int && day is int) {
      final now = DateTime.now();
      final y = year is int && year >= 1900 && year <= now.year
          ? year
          : unknownBirthYear;
      final d = DateTime(y, month, day);
      // DateTime reporte les dates impossibles (31/02) : on les refuse.
      if (d.month == month && d.day == day && !d.isAfter(now)) birth = d;
    }
    return QuickAddRequest(
      name: text('name', 60),
      birth: birth,
      phone: text('phone', 25),
      text: text('text', 300) ?? '',
      source: text('source', 20) ?? 'shortcut',
    );
  }
}
