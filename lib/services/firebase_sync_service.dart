import 'package:flutter/foundation.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../utils/avatar.dart';
import '../models/contact.dart';
import '../models/user_profile.dart';
import 'message_turns.dart';

/// Contacts lus sur le serveur : les fiches, et la date de suppression de
/// celles qui ont été effacées depuis un autre appareil.
class RemoteContacts {
  final List<Contact> contacts;
  final Map<String, int> deleted;
  const RemoteContacts(this.contacts, this.deleted);

  /// [docs] : identifiant du document -> données.
  factory RemoteContacts.parse(Map<String, Map<String, dynamic>> docs) {
    final contacts = <Contact>[];
    final deleted = <String, int>{};
    docs.forEach((uuid, data) {
      if (data['deleted'] == true) {
        deleted[uuid] = (data['updatedAt'] as num?)?.toInt() ?? 0;
        return;
      }
      try {
        contacts.add(Contact.fromMap({
          ...data,
          'id': null, // l'ID local est propre à chaque appareil
          // Une photo est un fichier d'un autre appareil ; un avatar, un code.
          'imageUri': Avatar.isContactImage(data['imageUri']?.toString())
              ? data['imageUri']
              : null,
          'uuid': uuid,
        }));
      } catch (e) {
        // Une fiche illisible ne doit pas bloquer toutes les autres.
        debugPrint('⚠️ Fiche ignorée ($uuid): $e');
      }
    });
    return RemoteContacts(contacts, deleted);
  }
}

/// Accès Firestore : profil (privé + projection publique), contacts,
/// statistiques. Le SDK Firestore gère lui-même le cache hors ligne et la
/// file d'écriture : aucune file de synchronisation maison n'est nécessaire.
class FirebaseSyncService implements MessageTurnsRemote {
  // Paresseux : construire le service (et les providers qui l'utilisent)
  // ne touche pas Firebase, ce qui permet de les tester sans émulateur.
  late final FirebaseFirestore _firestore =
      _givenFirestore ?? FirebaseFirestore.instance;
  late final FirebaseAuth _auth = _givenAuth ?? FirebaseAuth.instance;

  final FirebaseFirestore? _givenFirestore;
  final FirebaseAuth? _givenAuth;
  FirebaseSyncService({FirebaseFirestore? firestore, FirebaseAuth? auth})
      : _givenFirestore = firestore,
        _givenAuth = auth;

  /// Obtenir l'ID utilisateur actuel
  String? get _userId => _auth.currentUser?.uid;

  /// Vérifier si l'utilisateur est connecté
  bool get isUserAuthenticated => _userId != null;

  // ==================== PROFIL UTILISATEUR ====================

  /// Sauvegarder le profil utilisateur dans Firebase
  Future<void> saveUserProfile(UserProfile profile) async {
    final uid = _userId;
    if (uid == null) {
      debugPrint('⚠️ Impossible de sauvegarder: utilisateur non connecté');
      return;
    }

    try {
      profile.uid ??= uid;
      profile.birthDayKey = UserProfile.dayKeyOf(profile.birthDate);
      final data = profile.toJson();
      data['userId'] = uid;
      data['lastUpdated'] = FieldValue.serverTimestamp();
      data['email'] = _auth.currentUser?.email;

      final hidden = await isHiddenByModeration();
      if (_userId != uid) return; // déconnecté entre-temps
      // Profil privé + projection publique écrits ensemble (atomique).
      final batch = _firestore.batch();
      batch.set(_firestore.collection('users').doc(uid), data,
          SetOptions(merge: true));
      _writePublicProfile(batch, uid, profile, hiddenByModeration: hidden);
      await batch.commit();

      // Les statistiques globales sont maintenues côté serveur (Cloud Function
      // `onUserCreated`) ; le client n'écrit plus dans `app_stats`.

      debugPrint('✅ Profil sauvegardé dans Firebase');
    } catch (e) {
      debugPrint('❌ Erreur sauvegarde profil: $e');
      rethrow;
    }
  }

  /// Le profil a-t-il été masqué de l'annuaire par la modération
  /// (moderation/{uid}, écrit par le serveur ou un admin) ? En cas d'erreur
  /// de lecture, on considère que non : les règles refuseront de toute façon
  /// une republication interdite.
  Future<bool> isHiddenByModeration() async {
    if (_userId == null) return false;
    try {
      // Limité : l'enregistrement du profil attend cette réponse, et rien
      // n'est mis en file par Firestore tant qu'elle n'est pas arrivée.
      final doc = await _firestore
          .collection('moderation')
          .doc(_userId)
          .get()
          .timeout(const Duration(seconds: 4));
      return doc.exists && doc.data()?['hidden'] == true;
    } catch (e) {
      debugPrint('⚠️ Lecture modération: $e');
      return false;
    }
  }

  /// Seule la collection `public_profiles` est lisible par les autres
  /// utilisateurs. `set` sans merge : un champ décoché disparaît vraiment.
  /// Un profil masqué par la modération n'est jamais republié (les règles
  /// refuseraient tout le batch, y compris le profil privé).
  void _writePublicProfile(WriteBatch batch, String uid, UserProfile profile,
      {required bool hiddenByModeration}) {
    final ref = _firestore.collection('public_profiles').doc(uid);
    if (profile.shouldBePublished && !hiddenByModeration) {
      batch.set(ref, {
        ...profile.toPublicJson(),
        'uid': uid,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } else {
      batch.delete(ref);
    }
  }

  /// (Re)publie la projection publique, par ex. pour les profils créés avant
  /// l'introduction de `public_profiles`.
  Future<void> publishPublicProfile(UserProfile profile) async {
    final uid = _userId;
    if (uid == null || (profile.uid ?? uid) != uid) return;
    final hidden = await isHiddenByModeration();
    if (hidden || _userId != uid) return; // rien à republier
    final batch = _firestore.batch();
    _writePublicProfile(batch, uid, profile, hiddenByModeration: false);
    await batch.commit();
  }

  /// Récupérer le profil utilisateur depuis Firebase.
  /// Avec [rethrowErrors], une erreur réseau/permission est propagée au lieu
  /// d'être confondue avec "aucun profil".
  Future<UserProfile?> getUserProfile({bool rethrowErrors = false}) async {
    if (_userId == null) {
      debugPrint('⚠️ Impossible de récupérer: utilisateur non connecté');
      return null;
    }

    try {
      final doc = await _firestore.collection('users').doc(_userId).get();

      if (!doc.exists) {
        debugPrint('ℹ️ Aucun profil trouvé dans Firebase');
        return null;
      }

      final data = doc.data()!;
      debugPrint('✅ Profil récupéré depuis Firebase');
      return UserProfile.fromJson(data);
    } catch (e) {
      debugPrint('❌ Erreur récupération profil: $e');
      if (rethrowErrors) rethrow;
      return null;
    }
  }

  // ==================== MESSAGES DÉJÀ PROPOSÉS ====================

  @override
  String? get account => _userId;

  @override
  Future<Map<String, int>> load() async {
    if (_userId == null) return const {};
    final doc = await _firestore.collection('users').doc(_userId).get();
    final turns = doc.data()?['messageTurns'];
    return {
      if (turns is Map)
        for (final e in turns.entries)
          if (e.value is num) '${e.key}': (e.value as num).toInt(),
    };
  }

  @override
  Future<void> save(Map<String, int> turns) async {
    if (_userId == null) return;
    await _firestore
        .collection('users')
        .doc(_userId)
        .set({'messageTurns': turns}, SetOptions(merge: true));
  }

  // ==================== CONTACTS ====================

  CollectionReference<Map<String, dynamic>> get _contacts => _firestore
      .collection('users')
      .doc(_userId)
      .collection('contacts');

  /// Sauvegarder un contact dans Firebase. L'ID du document est l'UUID du
  /// contact, stable entre appareils (l'ID SQLite local ne l'est pas).
  Future<void> saveContact(Contact contact) async {
    if (_userId == null) return;
    if (contact.uuid == null) {
      debugPrint('⚠️ Contact sans UUID, non synchronisé');
      return;
    }

    try {
      final data = contact.toJson()..remove('id'); // l'ID local reste local
      // La photo est un fichier de cet appareil : son chemin n'a aucun sens
      // ailleurs (et les anciennes versions l'envoyaient : on l'efface). Un
      // avatar n'est qu'un code : il suit le compte.
      if (!Avatar.isContactImage(contact.imageUri)) {
        data['imageUri'] = FieldValue.delete();
      }
      // Modifié ici après avoir été supprimé ailleurs : il revient.
      data['deleted'] = FieldValue.delete();
      data['userId'] = _userId;
      data['lastUpdated'] = FieldValue.serverTimestamp();
      await _contacts.doc(contact.uuid).set(data, SetOptions(merge: true));
    } catch (e) {
      debugPrint('❌ Erreur sauvegarde contact: $e');
    }
  }

  /// Contacts du compte, tels que le serveur les connaît.
  ///
  /// Renvoie null si le serveur n'a pas répondu (hors ligne) : une réponse
  /// du seul cache peut être vide ou ancienne, et la fusion renverrait alors
  /// des fiches périmées ou supprimées. Les erreurs sont propagées.
  Future<RemoteContacts?> getAllContacts() async {
    if (_userId == null) return null;
    final snapshot = await _contacts.get();
    if (snapshot.metadata.isFromCache) return null;
    return RemoteContacts.parse({
      for (final doc in snapshot.docs) doc.id: doc.data(),
    });
  }

  /// Supprime un contact : le document est vidé et marqué « supprimé », pour
  /// que les autres appareils du compte le retirent aussi (un document
  /// simplement absent serait renvoyé par eux).
  Future<void> deleteContact(String uuid) async {
    if (_userId == null) return;
    try {
      await _contacts.doc(uuid).set({
        'deleted': true,
        'updatedAt': DateTime.now().millisecondsSinceEpoch,
        'lastUpdated': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      debugPrint('❌ Erreur suppression contact: $e');
    }
  }

  // ==================== STATISTIQUES GLOBALES ====================
  // L'écriture de `app_stats` est réservée au serveur (Cloud Function
  // `onUserCreated`). Le client ne fait que lire les statistiques.

  /// Récupérer les statistiques globales
  Future<Map<String, dynamic>> getGlobalStats() async {
    try {
      final doc = await _firestore.collection('app_stats').doc('global').get();

      if (!doc.exists) {
        return {'totalUsers': 0};
      }

      return doc.data()!;
    } catch (e) {
      debugPrint('❌ Erreur récupération stats: $e');
      return {'totalUsers': 0};
    }
  }

  /// Récupérer la liste de tous les utilisateurs (ADMIN ONLY)
  Future<List<Map<String, dynamic>>> getAllUsers() async {
    try {
      final snapshot = await _firestore.collection('users').get();

      return snapshot.docs.map((doc) {
        final data = doc.data();
        data['uid'] = doc.id;
        return data;
      }).toList();
    } catch (e) {
      debugPrint('❌ Erreur récupération utilisateurs: $e');
      return [];
    }
  }

  // ==================== NETTOYAGE ====================

  /// Supprimer toutes les données de l'utilisateur.
  /// Propage les erreurs : la suppression de compte ne doit pas continuer si
  /// les données n'ont pas été effacées.
  Future<void> deleteUserData() async {
    if (_userId == null) return;
    final userRef = _firestore.collection('users').doc(_userId);

    // Sous-collections privées. Un batch Firestore est limité à 500
    // opérations : on découpe.
    for (final sub in ['contacts', 'blocks', 'devices']) {
      final docs = (await userRef.collection(sub).get()).docs;
      const chunkSize = 400;
      for (var i = 0; i < docs.length; i += chunkSize) {
        final batch = _firestore.batch();
        for (final doc in docs.skip(i).take(chunkSize)) {
          batch.delete(doc.reference);
        }
        await batch.commit();
      }
    }

    await _firestore.collection('public_profiles').doc(_userId).delete();
    await userRef.delete();
    debugPrint('✅ Données utilisateur supprimées de Firebase');
  }
}
