import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

/// Un choix parmi les notifications de rencontres : autour de quel
/// anniversaire, et où. Les noms sont lus par le serveur
/// (functions/meetups.js) : ne pas les changer.
enum MeetupAlert {
  day,
  week,
  month,
  city,
  online;

  static const who = [day, week, month];
  static const where = [city, online];
  List<MeetupAlert> get group => who.contains(this) ? who : where;
}

/// Notifications de la communauté choisies par la personne. Tout est activé
/// tant qu'elle n'a rien changé.
class CommunityAlerts {
  final bool newTwins;
  final bool meetups;
  final Set<MeetupAlert> off;
  const CommunityAlerts(
      {this.newTwins = true, this.meetups = true, this.off = const {}});

  bool wants(MeetupAlert a) => meetups && !off.contains(a);

  factory CommunityAlerts.fromMap(Map<String, dynamic>? data) {
    final off = data?[CommunityAlertsService.offField];
    return CommunityAlerts(
      newTwins: data?[CommunityAlertsService.twinsField] != false,
      meetups: data?[CommunityAlertsService.meetupsField] != false,
      off: {
        if (off is List)
          for (final a in MeetupAlert.values)
            if (off.contains(a.name)) a,
      },
    );
  }
}

/// Préférences du compte (document privé users/{uid}), lues par les Cloud
/// Functions au moment d'envoyer. L'écran suit le document en direct : il
/// montre ce qui est vraiment enregistré, y compris depuis un autre
/// téléphone, et revient en arrière si l'enregistrement est refusé.
class CommunityAlertsService {
  static const twinsField = 'notifyNewTwins';
  static const meetupsField = 'notifyMeetups';
  static const offField = 'meetupAlertsOff';

  final FirebaseFirestore? _firestore;
  final FirebaseAuth? _auth;
  CommunityAlertsService({FirebaseFirestore? firestore, FirebaseAuth? auth})
      : _firestore = firestore,
        _auth = auth;

  DocumentReference<Map<String, dynamic>>? get _doc {
    final uid = (_auth ?? FirebaseAuth.instance).currentUser?.uid;
    if (uid == null) return null;
    return (_firestore ?? FirebaseFirestore.instance)
        .collection('users')
        .doc(uid);
  }

  /// null : personne n'est connecté, rien ne peut être enregistré.
  Stream<CommunityAlerts>? watch() => _doc
      ?.snapshots()
      .map((s) => s.exists || !s.metadata.isFromCache
          ? CommunityAlerts.fromMap(s.data())
          // Hors ligne sans copie locale, Firestore annonce un document
          // « absent » : l'état est inconnu, ce n'est pas « tout activé ».
          : throw StateError('Réglages indisponibles hors ligne'));

  Future<void> _write(Map<String, Object> data) async {
    final doc = _doc;
    if (doc == null) throw StateError('Utilisateur non connecté');
    await doc.set(data, SetOptions(merge: true));
  }

  Future<void> setNewTwins(bool on) => _write({twinsField: on});
  Future<void> setMeetups(bool on) => _write({meetupsField: on});

  /// Active ou coupe un choix. Couper le dernier d'un groupe (plus aucun
  /// anniversaire, ou plus aucun lieu) revient à couper toutes ces
  /// notifications : l'interrupteur général le montre, et le groupe est prêt
  /// à resservir.
  Future<void> setAlert(MeetupAlert a, bool on, CommunityAlerts now) {
    if (on) {
      return _write({
        meetupsField: true,
        offField: FieldValue.arrayRemove([a.name]),
      });
    }
    final last = a.group.every((o) => o == a || now.off.contains(o));
    if (last) {
      return _write({
        meetupsField: false,
        offField: FieldValue.arrayRemove([for (final o in a.group) o.name]),
      });
    }
    return _write({
      offField: FieldValue.arrayUnion([a.name])
    });
  }
}
