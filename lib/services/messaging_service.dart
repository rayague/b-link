import 'dart:async';
import 'dart:io' show Platform;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import 'notification_service.dart';

/// Notifications push (Firebase Cloud Messaging) : "nouveau jumeau
/// d'anniversaire", envoyées par la Cloud Function onPublicProfileCreated.
///
/// Le jeton de l'appareil est stocké dans users/{uid}/devices/{jeton} (privé)
/// avec la langue de l'app, pour que le serveur écrive dans la bonne langue.
class MessagingService {
  static final MessagingService _instance = MessagingService._internal();
  factory MessagingService() => _instance;
  MessagingService._internal();

  static const _leaveTimeout = Duration(seconds: 4);

  static const typeNewTwin = 'new_twin';
  static const typeWish = 'wish';
  static const typeMeetup = 'meetup';

  /// Écran d'une rencontre précise : `/meetup/identifiant`.
  static const meetupRoute = '/meetup/';
  static final _eventId = RegExp(r'^[A-Za-z0-9]{1,64}$');

  /// Écran ouvert au toucher d'une notification, selon son type.
  static String? routeFor(Map<String, dynamic> data) => switch (data['type']) {
        typeNewTwin => '/same-day',
        typeWish => '/wishes',
        typeMeetup => _meetupRouteOf(data['eventId']),
        _ => null,
      };

  static String _meetupRouteOf(Object? id) =>
      id is String && _eventId.hasMatch(id) ? '$meetupRoute$id' : '/meetups';

  String? _token;

  /// Faux après la déconnexion : le jeton neuf que Firebase peut créer juste
  /// après ne doit pas être rattaché au compte qu'on quitte.
  bool _active = false;
  String _locale = 'en';
  StreamSubscription<String>? _refreshSub;
  StreamSubscription<RemoteMessage>? _foregroundSub;
  StreamSubscription<RemoteMessage>? _openedSub;

  final _openRoute = StreamController<String>.broadcast();

  /// Émis quand l'utilisateur touche une notification push : l'écran à
  /// ouvrir.
  Stream<String> get openRouteRequests => _openRoute.stream;

  String? get _uid => FirebaseAuth.instance.currentUser?.uid;

  DocumentReference<Map<String, dynamic>>? _deviceRef(String token) {
    final uid = _uid;
    if (uid == null) return null;
    return FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('devices')
        .doc(token);
  }

  Future<void> _saveToken(String token) async {
    _token = token;
    await _deviceRef(token)?.set({
      'platform': kIsWeb ? 'web' : (Platform.isIOS ? 'ios' : 'android'),
      'locale': _locale,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  /// À appeler une fois connecté. Sans risque si Firebase n'est pas
  /// disponible : l'app continue sans notifications push.
  Future<void> register(String locale) async {
    _locale = locale == 'fr' ? 'fr' : 'en';
    if (_uid == null) return;
    _active = true;
    try {
      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission(); // iOS (Android 13+ : déjà demandé)
      final token = await messaging.getToken();
      if (token != null) await _saveToken(token);

      _refreshSub ??= messaging.onTokenRefresh.listen((fresh) async {
        if (!_active) return;
        final old = _token;
        try {
          await _saveToken(fresh);
          if (old != null && old != fresh) await _deviceRef(old)?.delete();
        } catch (e) {
          debugPrint('⚠️ Nouveau jeton non enregistré: $e');
        }
      });

      // App au premier plan : FCM n'affiche rien, on passe par une
      // notification locale (le toucher ouvre "Même jour").
      _foregroundSub ??= FirebaseMessaging.onMessage.listen((message) {
        final n = message.notification;
        if (n == null) return;
        NotificationService().showPush(
          title: n.title ?? '',
          body: n.body ?? '',
          route: routeFor(message.data),
        );
      });

      _openedSub ??= FirebaseMessaging.onMessageOpenedApp.listen(_handleOpened);
      final initial = await messaging.getInitialMessage();
      if (initial != null) _handleOpened(initial);
    } catch (e) {
      debugPrint('⚠️ Notifications push indisponibles: $e');
    }
  }

  void _handleOpened(RemoteMessage message) {
    final route = routeFor(message.data);
    if (route != null) _openRoute.add(route);
  }

  /// La langue de l'app a changé : les prochaines notifications suivent.
  Future<void> updateLocale(String locale) async {
    _locale = locale == 'fr' ? 'fr' : 'en';
    final token = _token;
    if (token == null) return;
    try {
      await _saveToken(token);
    } catch (e) {
      debugPrint('⚠️ Langue des notifications non mise à jour: $e');
    }
  }

  /// Déconnexion : cet appareil ne doit plus recevoir les notifications du
  /// compte (à appeler avant la déconnexion Firebase).
  Future<void> unregister() async {
    _active = false;
    final token = _token;
    try {
      // Hors ligne, ces appels n'aboutissent pas : la déconnexion ne doit pas
      // rester bloquée pour autant.
      if (token != null) {
        await _deviceRef(token)?.delete().timeout(_leaveTimeout);
      }
    } catch (e) {
      debugPrint('⚠️ Appareil non retiré du compte: $e');
    }
    try {
      await FirebaseMessaging.instance.deleteToken().timeout(_leaveTimeout);
    } catch (e) {
      debugPrint('⚠️ Désinscription des notifications: $e');
    } finally {
      _token = null;
    }
  }
}
