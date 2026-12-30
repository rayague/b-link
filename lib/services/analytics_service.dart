import 'package:flutter/foundation.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Service centralisé pour Firebase Analytics
class AnalyticsService {
  static final AnalyticsService _instance = AnalyticsService._internal();
  factory AnalyticsService() => _instance;
  AnalyticsService._internal();

  FirebaseAnalytics? _analyticsInstance;
  bool _initFailed = false;

  // ========== CONSENTEMENT (RGPD) ==========
  // La collecte est désactivée par défaut côté natif (AndroidManifest.xml,
  // Info.plist) et n'est activée qu'après un accord explicite.

  static const consentPrefsKey = 'analytics_consent';

  /// null = pas encore demandé, true = accepté, false = refusé.
  bool? _consent;
  bool? get consent => _consent;
  bool get needsConsentDecision => _consent == null;

  /// Lit le choix enregistré et l'applique au SDK.
  Future<void> loadConsent() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _consent = prefs.getBool(consentPrefsKey);
    } catch (_) {
      _consent = null;
    }
    await _applyConsent();
  }

  /// Enregistre le choix de l'utilisateur (réversible depuis le profil).
  Future<void> setConsent(bool granted) async {
    _consent = granted;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(consentPrefsKey, granted);
    } catch (_) {}
    await _applyConsent();
  }

  Future<void> _applyConsent() async {
    final granted = _consent == true;
    final analytics = _sdk;
    if (analytics == null) return;
    try {
      await analytics.setConsent(
        analyticsStorageConsentGranted: granted,
        // Aucune publicité dans l'app : toujours refusé.
        adStorageConsentGranted: false,
        adUserDataConsentGranted: false,
        adPersonalizationSignalsConsentGranted: false,
      );
      await analytics.setAnalyticsCollectionEnabled(granted);
      if (!granted) await analytics.resetAnalyticsData();
    } catch (e) {
      debugPrint('⚠️ Consentement analytics non appliqué: $e');
    }
  }

  /// Instance du SDK, sans tenir compte du consentement.
  FirebaseAnalytics? get _sdk {
    if (_initFailed) return null;
    try {
      return _analyticsInstance ??= FirebaseAnalytics.instance;
    } catch (_) {
      _initFailed = true;
      return null;
    }
  }

  /// Instance utilisée pour les événements : null sans consentement, donc
  /// tous les `log*` deviennent des no-op.
  FirebaseAnalytics? get _analytics => _consent == true ? _sdk : null;

  /// Observer pour navigation automatique
  FirebaseAnalyticsObserver getAnalyticsObserver() {
    return FirebaseAnalyticsObserver(
      analytics: _sdk ?? FirebaseAnalytics.instance,
      // Pas de suivi des écrans sans consentement.
      routeFilter: (route) => _consent == true && defaultRouteFilter(route),
    );
  }

  /// Envoie un événement. Une statistique perdue ne doit jamais gêner
  /// l'utilisateur : les erreurs s'arrêtent ici (les appels ne sont pas
  /// attendus). Firebase n'accepte que du texte et des nombres : un oui/non
  /// s'écrit 1 ou 0.
  Future<void> _log(String name, [Map<String, Object>? parameters]) async {
    try {
      await _analytics?.logEvent(name: name, parameters: parameters);
    } catch (e) {
      debugPrint('⚠️ Statistique « $name » non envoyée: $e');
    }
  }

  // ========== TRACKING ÉCRANS ==========

  /// Log screen view
  Future<void> logScreenView({
    required String screenName,
    String? screenClass,
  }) async {
    try {
      await _analytics?.logScreenView(
        screenName: screenName,
        screenClass: screenClass ?? screenName,
      );
    } catch (_) {}
  }

  // ========== ÉVÉNEMENTS CONTACTS ==========

  /// Contact ajouté
  Future<void> logContactAdded({
    required String relation,
    bool hasPhone = false,
  }) async {
    await _log('contact_added', {
        'relation': relation,
        'has_phone': hasPhone ? 1 : 0,
      });
  }

  /// Contacts importés depuis le carnet du téléphone
  Future<void> logContactsImported({required int count}) async {
    await _log('contacts_imported', {'count': count});
  }

  /// Carte « Mon jour » partagée
  Future<void> logMyDayShared() async {
    await _log('my_day_shared');
  }

  /// Lien « surprise » envoyé
  Future<void> logSurpriseSent() async {
    await _log('surprise_sent');
  }

  /// Vœu d'anniversaire envoyé à un membre
  Future<void> logWishSent() async {
    await _log('wish_sent');
  }

  /// Contact modifié
  Future<void> logContactUpdated({
    required String relation,
  }) async {
    await _log('contact_updated', {
        'relation': relation,
      });
  }

  /// Contact supprimé
  Future<void> logContactDeleted({
    required String relation,
  }) async {
    await _log('contact_deleted', {
        'relation': relation,
      });
  }

  // ========== ÉVÉNEMENTS PROFIL ==========

  /// Profil mis à jour
  Future<void> logProfileUpdated({
    bool hasPhoto = false,
    bool isPublic = false,
  }) async {
    await _log('profile_updated', {
        'has_photo': hasPhoto ? 1 : 0,
        'is_public': isPublic ? 1 : 0,
      });
  }

  // ========== ÉVÉNEMENTS MESSAGES ==========

  /// Message d'anniversaire généré
  Future<void> logBirthdayMessageGenerated({
    required String relation,
    int? messageLength,
  }) async {
    await _log('birthday_message_generated', {
        'relation': relation,
        'message_length': messageLength ?? 0,
      });
  }

  // ========== ÉVÉNEMENTS APPELS ==========

  /// Appel initié
  Future<void> logCallInitiated({
    required String relation,
    bool hasPhone = false,
  }) async {
    await _log('call_initiated', {
        'relation': relation,
        'has_phone': hasPhone ? 1 : 0,
      });
  }

  // ========== ÉVÉNEMENTS ADMIN ==========

  /// Admin login
  Future<void> logAdminLogin({
    required String adminRole,
  }) async {
    await _log('admin_login', {
        'admin_role': adminRole,
      });
  }
}
