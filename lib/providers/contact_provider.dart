import 'dart:async';

import 'package:flutter/material.dart';
import '../models/contact.dart';
import '../services/db_helper.dart';
import '../services/home_widget_service.dart';
import '../services/notification_service.dart';
import '../services/firebase_sync_service.dart';
import '../services/analytics_service.dart';
import '../services/contact_photo_store.dart';
import '../utils/avatar.dart';
import '../utils/birthday.dart';

class ContactProvider extends ChangeNotifier {
  final dynamic _db;
  final FirebaseSyncService? _firebaseSync;
  List<Contact> _contacts = [];
  bool _loading = false;
  bool _syncing = false;
  DateTime? _lastSync;

  /// Change à chaque déconnexion : une lecture commencée avant ne doit plus
  /// rien écrire (les fiches d'un compte reviendraient dans le suivant).
  int _session = 0;
  DateTime _lastDay = _today();

  /// Langue des rappels, mémorisée pour les reprogrammations suivantes.
  String _locale = 'fr';

  List<Contact> get contacts => _contacts;
  bool get loading => _loading;
  bool get syncing => _syncing;

  final dynamic _notif;

  // Normal constructor
  ContactProvider(
      {DBHelper? db,
      NotificationService? notif,
      FirebaseSyncService? firebaseSync})
      : _db = db ?? DBHelper(),
        _notif = notif ?? NotificationService(),
        _firebaseSync = firebaseSync ?? FirebaseSyncService();

  // Test-friendly constructor that accepts dynamic (fake) dependencies to avoid type issues in tests
  ContactProvider.test({dynamic db, dynamic notif})
      : _db = db ?? DBHelper(),
        _notif = notif ?? NotificationService(),
        _firebaseSync = null;

  static DateTime _today() => DateUtils.dateOnly(DateTime.now());
  static int _now() => DateTime.now().millisecondsSinceEpoch;

  bool get _online => _firebaseSync?.isUserAuthenticated ?? false;

  Future<void> loadContacts(
      {String locale = 'fr',
      bool syncWithFirebase = true,
      bool schedule = true}) async {
    _locale = locale;
    final session = _session;
    _loading = true;
    notifyListeners();
    // try/finally : une erreur ne doit jamais laisser l'indicateur de
    // chargement affiché indéfiniment.
    try {
      // Les contacts de l'appareil d'abord, affichés sans attendre le réseau.
      final List<Contact> found = await _db.getContacts();
      if (session == _session) _contacts = found;
    } catch (e) {
      debugPrint('❌ Erreur chargement contacts: $e');
    } finally {
      _loading = false;
      notifyListeners();
    }
    if (syncWithFirebase) await _syncWithFirebase();

    // Les rappels sont programmés après l'affichage : ils ne bloquent pas l'UI.
    if (schedule && session == _session) await _scheduleAll();
  }

  /// La suite de [loadContacts] quand les fiches de l'appareil sont déjà
  /// affichées : le compte, puis les rappels.
  Future<void> syncAndSchedule() async {
    final session = _session;
    // Les rappels d'abord : le réseau peut ne jamais répondre.
    await _scheduleAll();
    if (session == _session) await _syncWithFirebase();
  }

  /// L'app revient au premier plan : le jour a pu changer (« Demain » devient
  /// « Aujourd'hui ») et un autre appareil a pu modifier les contacts.
  Future<void> onResume({DateTime? now}) async {
    final at = now ?? DateTime.now();
    final day = DateUtils.dateOnly(at);
    await _reloadIfChanged();
    if (day != _lastDay) {
      _lastDay = day;
      notifyListeners();
      await _scheduleAll();
    }
    final last = _lastSync;
    if (_online && (last == null || at.difference(last).inMinutes >= 15)) {
      await _syncWithFirebase();
    }
  }

  /// Une fiche a pu être ajoutée par la feuille d'ajout rapide, qui tourne à
  /// part (quick_add_sheet.dart).
  Future<void> _reloadIfChanged() async {
    final session = _session;
    try {
      final now = List<Contact>.from(await _db.getContacts());
      String mark(List<Contact> l) =>
          [for (final c in l) '${c.id}:${c.updatedAt}'].join(',');
      if (session != _session || mark(now) == mark(_contacts)) return;
      _contacts = now;
      notifyListeners();
    } catch (_) {
      // Base occupée : la prochaine lecture suffira.
    }
  }

  Future<void> _scheduleAll() async {
    unawaited(HomeWidgetService().update(_contacts, _locale));
    try {
      await _notif.rescheduleAllReminders(List<Contact>.of(_contacts), _locale);
    } catch (e) {
      debugPrint('❌ Programmation des rappels impossible: $e');
    }
  }

  /// Programme les rappels d'un contact sans jamais faire échouer l'appelant.
  Future<void> _scheduleFor(Contact c, String locale) async {
    try {
      await _notif.scheduleBirthdayReminders(c, locale);
    } catch (e) {
      debugPrint('❌ Rappels non programmés: $e');
    }
  }

  static String _dedupKey(Contact c) =>
      '${c.name.trim().toLowerCase()}|${c.date.split('T').first}';

  /// Deux fiches locales strictement identiques (nom, date, relation,
  /// téléphone) : la seconde est un doublon (double import, ancien bug).
  static String _exactKey(Contact c) => [
        _dedupKey(c),
        c.relation.toUpperCase(),
        (c.phone ?? '').replaceAll(RegExp(r'[^0-9+]'), ''),
      ].join('|');

  /// Synchronisation avec Firebase : fusion par UUID (voir [planMerge]).
  Future<void> _syncWithFirebase() async {
    if (!_online || _syncing) return;

    final session = _session;
    bool left() => session != _session;
    _syncing = true;
    notifyListeners();

    try {
      final remote = await _firebaseSync!.getAllContacts();
      if (remote == null) return; // hors ligne : rien de fiable à fusionner
      if (left()) return;
      // Relu après l'attente réseau : une fiche a pu être ajoutée entre-temps.
      final local = List<Contact>.from(await _db.getContacts());
      final plan =
          planMerge(local, remote.contacts, deletedRemotely: remote.deleted);

      if (left()) return;

      for (final gone in plan.deleteLocal) {
        if (left()) return;
        await _db.deleteContact(gone.id!);
        await _notif.cancelBirthdayReminders(gone.id!);
        // Un doublon peut partager la photo de la fiche conservée.
        if (!local.any((l) =>
            l.id != gone.id &&
            l.imageUri == gone.imageUri &&
            !plan.deleteLocal.contains(l))) {
          unawaited(ContactPhotoStore().delete(gone.imageUri));
        }
      }
      for (final entry in plan.adoptUuid.entries) {
        if (left()) return;
        await _db.setContactUuid(entry.key, entry.value);
      }
      for (final contact in plan.updateLocally) {
        if (left()) return;
        await _db.updateContact(contact);
      }
      for (final contact in plan.insertLocally) {
        if (left()) return;
        await _db.insertContact(contact);
      }
      if (left()) return;
      for (final uuid in plan.deleteRemote) {
        unawaited(_firebaseSync.deleteContact(uuid));
      }
      for (final contact in plan.upload) {
        unawaited(_firebaseSync.saveContact(contact));
      }
      _lastSync = DateTime.now();
      if (plan.changesLocal) {
        final List<Contact> merged = await _db.getContacts();
        if (left()) return;
        _contacts = merged;
        notifyListeners();
        await _scheduleAll();
      }
    } catch (e) {
      debugPrint('❌ Erreur synchronisation Firebase: $e');
    } finally {
      // Après une déconnexion, l'indicateur appartient au compte suivant.
      if (!left()) {
        _syncing = false;
        notifyListeners();
      }
    }
  }

  /// Décide comment fusionner les contacts locaux et ceux de Firebase.
  ///
  /// - Même UUID : la version modifiée le plus récemment l'emporte
  ///   ([Contact.updatedAt]). À égalité, rien à faire.
  /// - Supprimé sur un autre appareil ([deletedRemotely] : UUID -> date) :
  ///   retiré ici aussi, sauf s'il a été modifié ici après la suppression.
  /// - Contact distant inconnu localement mais identique (nom + date) à un
  ///   contact local dont l'UUID n'est pas encore sur Firebase : le contact
  ///   local adopte l'UUID distant. (Supprimer le distant ferait boucler deux
  ///   appareils qui ont chacun créé le même contact.)
  /// - Identique à un contact local déjà associé : vrai doublon, supprimé.
  /// - Sinon : nouveau contact, inséré localement.
  /// - Les contacts locaux inconnus de Firebase y sont envoyés.
  /// - Les doublons exacts sont fusionnés : fiches locales identiques (voir
  ///   [_exactKey]) et contacts distants identiques entre eux.
  static ContactMergePlan planMerge(
      List<Contact> allLocal, List<Contact> remote,
      {Map<String, int> deletedRemotely = const {}}) {
    final remoteByUuid = {
      for (final r in remote)
        if (r.uuid != null) r.uuid!: r,
    };
    final plan = ContactMergePlan();

    // Doublons locaux : on garde la fiche la plus ancienne.
    final local = <Contact>[];
    final seen = <String>{};
    final sorted = [...allLocal]
      ..sort((a, b) => (a.id ?? 0).compareTo(b.id ?? 0));
    for (final l in sorted) {
      final gone = deletedRemotely[l.uuid];
      if (l.id != null && gone != null && gone >= l.updatedAt) {
        plan.deleteLocal.add(l);
      } else if (l.id != null && !seen.add(_exactKey(l))) {
        plan.deleteLocal.add(l);
        if (remoteByUuid.containsKey(l.uuid)) plan.deleteRemote.add(l.uuid!);
      } else {
        local.add(l);
      }
    }
    final deletedUuids = {for (final d in plan.deleteLocal) d.uuid};
    final localUuids = {for (final l in local) l.uuid};
    // Contacts locaux déjà associés à un document distant (par UUID ou
    // adoption).
    final claimed = <int?>{
      for (final l in local)
        if (remoteByUuid.containsKey(l.uuid)) l.id,
    };
    final byKey = <String, Contact>{};
    for (final l in local) {
      byKey.putIfAbsent(_dedupKey(l), () => l);
    }

    // Fiches connues des deux côtés : la plus récente gagne.
    for (final l in local) {
      final r = remoteByUuid[l.uuid];
      if (r == null) continue;
      if (r.updatedAt > l.updatedAt) {
        // L'ID et la photo appartiennent à cet appareil ; l'avatar, au compte.
        final photo = Avatar.isContactImage(l.imageUri) ? null : l.imageUri;
        plan.updateLocally.add(r.copyWith(
            id: l.id, uuid: l.uuid, imageUri: r.imageUri ?? photo));
      } else if (l.updatedAt > r.updatedAt) {
        plan.upload.add(l);
      }
    }

    final inserted = <String>{};
    for (final r in remote) {
      if (r.uuid == null ||
          localUuids.contains(r.uuid) ||
          deletedUuids.contains(r.uuid)) {
        continue;
      }
      final twin = byKey[_dedupKey(r)];
      if (twin == null) {
        // Plusieurs documents distants identiques : un seul est gardé.
        if (inserted.add(_dedupKey(r))) {
          plan.insertLocally.add(r);
        } else {
          plan.deleteRemote.add(r.uuid!);
        }
      } else if (claimed.contains(twin.id)) {
        plan.deleteRemote.add(r.uuid!);
      } else {
        plan.adoptUuid[twin.id!] = r.uuid!;
        claimed.add(twin.id);
      }
    }

    for (final l in local) {
      if (!claimed.contains(l.id) && l.uuid != null) plan.upload.add(l);
    }
    return plan;
  }

  Future<void> addContact(Contact contact, {String? locale}) async {
    final c = await _insert(contact);
    await _scheduleFor(c, locale ?? _locale);

    // Analytics: Track contact added
    AnalyticsService().logContactAdded(
      relation: c.relation,
      hasPhone: c.phone != null && c.phone!.isNotEmpty,
    );

    await _refresh();
  }

  /// L'UUID (ID Firestore, stable entre appareils) est attribué avant
  /// l'insertion ; l'ID local (rappels) est attribué par SQLite.
  Future<Contact> _insert(Contact contact) async {
    final fresh = contact.copyWith(
        uuid: contact.uuid ?? Contact.newUuid(), updatedAt: _now());
    final id = await _db.insertContact(fresh) as int;
    final c = fresh.copyWith(id: id);
    _saveRemote(c);
    return c;
  }

  /// Ajoute plusieurs contacts (import du carnet) : une seule relecture et
  /// une seule programmation des rappels, qui respecte ainsi le nombre
  /// maximal d'alarmes du téléphone même pour un très gros carnet.
  Future<int> addContacts(List<Contact> contacts, {String? locale}) async {
    for (final contact in contacts) {
      await _insert(contact);
    }
    if (contacts.isNotEmpty) {
      AnalyticsService().logContactsImported(count: contacts.length);
      await _refresh();
      await _scheduleAll();
    }
    return contacts.length;
  }

  Future<void> updateContact(Contact contact, {String? locale}) async {
    final previous = contact.id == null ? null : byId(contact.id!);
    final c = contact.copyWith(
        uuid: contact.uuid ?? previous?.uuid, updatedAt: _now());
    await _db.updateContact(c);
    if (previous?.imageUri != c.imageUri) {
      unawaited(ContactPhotoStore().delete(previous?.imageUri));
    }
    await _scheduleFor(c, locale ?? _locale); // annule puis reprogramme
    _saveRemote(c);

    // Analytics: Track contact updated
    AnalyticsService().logContactUpdated(
      relation: c.relation,
    );

    await _refresh();
  }

  /// Note que l'anniversaire de cette année a été souhaité (ou annule).
  /// Le rappel du soir est retiré.
  Future<void> setWished(int id, bool wished, {DateTime? now}) async {
    final contact = byId(id);
    final birth = contact == null ? null : parseBirthDate(contact.date);
    if (contact == null || birth == null) return;
    final year = lastBirthday(birth, now ?? DateTime.now()).year;
    await updateContact(contact.copyWith(wishedYear: wished ? year : null));
  }

  Future<void> deleteContact(int id) async {
    await _deleteOne(id);
    await _refresh();
  }

  /// Supprime plusieurs contacts (sélection multiple) : une seule relecture.
  Future<void> deleteContacts(Iterable<int> ids) async {
    for (final id in ids.toList()) {
      await _deleteOne(id);
    }
    await _refresh();
  }

  Future<void> _deleteOne(int id) async {
    final contact = byId(id);
    await _db.deleteContact(id);
    unawaited(ContactPhotoStore().delete(contact?.imageUri));
    await _notif.cancelBirthdayReminders(id);
    AnalyticsService().logContactDeleted(relation: contact?.relation ?? '');

    // Supprimer de Firebase (sans attendre : voir _saveRemote).
    final uuid = contact?.uuid;
    if (uuid != null && _online) {
      unawaited(_firebaseSync!.deleteContact(uuid));
    }
  }

  /// Relit les contacts locaux après une modification, sans l'écran de
  /// chargement ni la reprogrammation de tous les rappels (chaque
  /// modification programme déjà les siens).
  Future<void> _refresh() async {
    _contacts = await _db.getContacts();
    notifyListeners();
    unawaited(HomeWidgetService().update(_contacts, _locale));
  }

  /// Envoie le contact à Firestore sans l'attendre : hors ligne, la future
  /// ne se termine qu'au retour du réseau (le SDK a déjà mis l'écriture en
  /// file d'attente), ce qui bloquait la feuille d'ajout.
  void _saveRemote(Contact c) {
    if (_online) unawaited(_firebaseSync!.saveContact(c));
  }

  /// Efface les contacts locaux et annule tous les rappels (déconnexion), pour
  /// que le compte suivant sur cet appareil ne récupère rien du précédent.
  Future<void> reset() async {
    _session++;
    _syncing = false;
    _contacts = [];
    try {
      await _notif.cancelAll();
    } catch (e) {
      debugPrint('❌ Annulation des rappels impossible: $e');
    }
    await _db.clearUserData();
    await ContactPhotoStore().clear();
    _lastSync = null;
    unawaited(HomeWidgetService().update(const [], _locale));
    notifyListeners();
  }

  /// Reschedule all birthday reminders when language changes
  Future<void> rescheduleAllReminders(String locale) {
    _locale = locale;
    return _scheduleAll();
  }

  /// Contacts dont l'anniversaire tombe dans les [days] prochains jours
  /// (aujourd'hui inclus), du plus proche au plus lointain. Gère le passage
  /// d'année et le 29 février.
  List<Contact> upcoming(int days, {DateTime? now}) {
    final today = now ?? DateTime.now();
    final withDays = <(Contact, int)>[];
    for (final c in _contacts) {
      final birth = parseBirthDate(c.date);
      if (birth == null) continue;
      final d = daysUntilBirthday(birth, today);
      if (d <= days) withDays.add((c, d));
    }
    withDays.sort((a, b) => a.$2.compareTo(b.$2));
    return [for (final (c, _) in withDays) c];
  }

  /// Anniversaires passés depuis 1 à [days] jours et pas encore souhaités :
  /// il n'est pas trop tard.
  List<(Contact, int)> belated(int days, {DateTime? now}) {
    final today = now ?? DateTime.now();
    final out = <(Contact, int)>[];
    for (final c in _contacts) {
      final birth = parseBirthDate(c.date);
      if (birth == null || isWished(c, now: today)) continue;
      final since = daysSinceBirthday(birth, today);
      if (since >= 1 && since <= days) out.add((c, since));
    }
    out.sort((a, b) => a.$2.compareTo(b.$2));
    return out;
  }

  /// Le dernier anniversaire de [c] a-t-il été souhaité ?
  static bool isWished(Contact c, {DateTime? now}) {
    final birth = parseBirthDate(c.date);
    return birth != null &&
        c.wishedYear == lastBirthday(birth, now ?? DateTime.now()).year;
  }

  /// Contact par ID (ouverture depuis une notification).
  Contact? byId(int id) {
    for (final c in _contacts) {
      if (c.id == id) return c;
    }
    return null;
  }
}

/// Résultat de [ContactProvider.planMerge].
class ContactMergePlan {
  /// ID local -> UUID distant à adopter.
  final Map<int, String> adoptUuid = {};
  /// UUID de doublons distants à supprimer.
  final List<String> deleteRemote = [];
  /// Contacts distants à insérer localement.
  final List<Contact> insertLocally = [];
  /// Contacts modifiés plus récemment sur un autre appareil.
  final List<Contact> updateLocally = [];
  /// Contacts locaux à envoyer à Firebase.
  final List<Contact> upload = [];
  /// Doublons locaux et contacts supprimés sur un autre appareil.
  final List<Contact> deleteLocal = [];

  bool get changesLocal =>
      adoptUuid.isNotEmpty ||
      insertLocally.isNotEmpty ||
      updateLocally.isNotEmpty ||
      deleteLocal.isNotEmpty;
}
