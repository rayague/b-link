import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../utils/birth_circle.dart';

/// Où chercher une rencontre : de la plus proche à la plus large.
enum MeetupPlace { city, country, online }

/// Rencontre entre personnes au même cercle d'anniversaire (events/{id}).
class Meetup {
  final String id;
  final String creatorUid;
  final String? creatorName;
  final String title;
  final String description;

  /// Lieu public, ou nom du service d'appel pour une rencontre en ligne.
  final String placeHint;
  final String birthDayKey;
  final String cityKey;
  final String? cityName;
  final String? countryCode;
  final bool online;
  final bool adultsOnly;

  /// Ambiance choisie (voir utils/meetup_idea.dart).
  final String? theme;
  final DateTime startsAt;
  final int maxAttendees;
  final int attendeeCount;
  final bool cancelled;

  const Meetup({
    required this.id,
    required this.creatorUid,
    required this.creatorName,
    required this.title,
    required this.description,
    required this.placeHint,
    required this.birthDayKey,
    this.cityKey = '',
    this.cityName,
    this.countryCode,
    this.online = false,
    this.adultsOnly = false,
    this.theme,
    required this.startsAt,
    required this.maxAttendees,
    required this.attendeeCount,
    this.cancelled = false,
  });

  bool get isFull => attendeeCount >= maxAttendees;

  factory Meetup.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const {};
    final at = d['startsAt'];
    return Meetup(
      id: doc.id,
      creatorUid: d['creatorUid'] as String? ?? '',
      creatorName: d['creatorName'] as String?,
      title: d['title'] as String? ?? '',
      description: d['description'] as String? ?? '',
      placeHint: d['placeHint'] as String? ?? '',
      birthDayKey: d['birthDayKey'] as String? ?? '',
      cityKey: d['cityKey'] as String? ?? '',
      cityName: d['cityName'] as String?,
      countryCode: d['countryCode'] as String?,
      online: d['online'] == true,
      adultsOnly: d['adultsOnly'] == true,
      theme: d['theme'] as String?,
      startsAt: at is Timestamp ? at.toDate() : DateTime.fromMillisecondsSinceEpoch(0),
      maxAttendees: (d['maxAttendees'] as num?)?.toInt() ?? 0,
      attendeeCount: (d['attendeeCount'] as num?)?.toInt() ?? 0,
      cancelled: d['cancelled'] == true,
    );
  }
}

/// Participant affiché (nom seulement s'il est public).
class MeetupAttendee {
  final String uid;
  final String? name;

  /// Avatar et photo, s'ils sont dans l'annuaire public.
  final String? avatar;
  final bool showPhoto;
  const MeetupAttendee(this.uid, this.name,
      {this.avatar, this.showPhoto = false});
}

/// Liens d'appel acceptés : des services connus, où l'on entre sans montrer
/// son numéro de téléphone (pas de WhatsApp). Même liste dans firestore.rules.
abstract final class CallLink {
  static const _services = {
    'meet.google.com': 'Google Meet',
    'zoom.us': 'Zoom',
    'teams.microsoft.com': 'Microsoft Teams',
    'teams.live.com': 'Microsoft Teams',
    'meet.jit.si': 'Jitsi Meet',
  };

  /// Lien propre, ou null s'il n'est pas accepté. « https:// » est ajouté
  /// s'il manque.
  static String? clean(String input) {
    var s = input.trim();
    if (s.isEmpty) return null;
    if (!s.contains('://')) s = 'https://$s';
    final uri = Uri.tryParse(s);
    if (uri == null || uri.scheme != 'https' || serviceOf(s) == null) {
      return null;
    }
    // Ni identifiants ni port, un chemin réel, caractères simples.
    if (uri.userInfo.isNotEmpty || uri.hasPort) return null;
    final url = s.replaceFirst(RegExp('^https://[^/]+', caseSensitive: false),
        'https://${uri.host}');
    return RegExp(r'^https://[a-z0-9.-]+/[!-~]{3,400}$').hasMatch(url)
        ? url
        : null;
  }

  static String? serviceOf(String url) {
    final host = Uri.tryParse(url)?.host ?? '';
    if (RegExp(r'^[a-z0-9-]+\.zoom\.us$').hasMatch(host)) return 'Zoom';
    return _services[host];
  }
}

/// Accès aux rencontres (voir firestore.rules, section RENCONTRES) : seules
/// les personnes du même cercle d'anniversaire les voient ; organiser ou
/// participer exige d'être dans l'annuaire public.
class MeetupService {
  static const int pageSize = 50; // <= limite des règles

  final FirebaseFirestore? _firestore;
  final FirebaseAuth? _auth;
  MeetupService({FirebaseFirestore? firestore, FirebaseAuth? auth})
      : _firestore = firestore,
        _auth = auth;

  FirebaseFirestore get _db => _firestore ?? FirebaseFirestore.instance;
  String? get _me => (_auth ?? FirebaseAuth.instance).currentUser?.uid;

  CollectionReference<Map<String, dynamic>> get _events =>
      _db.collection('events');
  DocumentReference<Map<String, dynamic>> _access(String id) =>
      _events.doc(id).collection('private').doc('access');

  /// Rencontres à venir ouvertes à mon jour d'anniversaire, les plus proches
  /// dans le temps d'abord. [place] : la ville [cityKey], le pays
  /// [countryCode], ou en ligne.
  Future<List<Meetup>> upcoming(
    MeetupPlace place, {
    required String birthDayKey,
    String? cityKey,
    String? countryCode,
    DateTime? now,
  }) async {
    var q = _events.where('audience', arrayContains: birthDayKey);
    switch (place) {
      case MeetupPlace.city:
        if (cityKey == null) return const [];
        q = q.where('cityKey', isEqualTo: cityKey);
      case MeetupPlace.country:
        if (countryCode == null) return const [];
        q = q.where('countryCode', isEqualTo: countryCode);
      case MeetupPlace.online:
        q = q.where('online', isEqualTo: true);
    }
    final snap = await q
        .where('startsAt',
            isGreaterThanOrEqualTo: Timestamp.fromDate(now ?? DateTime.now()))
        .orderBy('startsAt')
        .limit(pageSize)
        .get();
    return snap.docs.map(Meetup.fromDoc).where((m) => !m.cancelled).toList();
  }

  Future<Meetup?> get(String id) async {
    final doc = await _events.doc(id).get();
    return doc.exists ? Meetup.fromDoc(doc) : null;
  }

  /// Crée une rencontre. En ligne ([callLink] fourni, déjà nettoyé par
  /// [CallLink.clean]) : le lien est rangé à part, lisible seulement par les
  /// inscrits. Sur place : [cityKey] et [countryCode] sont obligatoires.
  Future<String> create({
    required String title,
    required String description,
    required String placeHint,
    required DateTime birthDate,
    required DateTime startsAt,
    required int maxAttendees,
    String? cityKey,
    String? cityName,
    String? countryCode,
    String? callLink,
    bool adultsOnly = false,
    String? theme,
    String? creatorName,
  }) async {
    final me = _me;
    if (me == null) throw StateError('Utilisateur non connecté');
    final online = callLink != null;
    final ref = _events.doc();
    final data = {
      'creatorUid': me,
      'creatorName': creatorName,
      'title': title.trim(),
      'description': description.trim(),
      'placeHint': placeHint.trim(),
      'birthDayKey': _dayKey(birthDate),
      'audience': BirthCircle.keys(birthDate),
      'online': online,
      if (!online) ...{
        'cityKey': cityKey,
        'countryCode': countryCode,
        'cityName': cityName?.trim(),
      },
      'adultsOnly': adultsOnly,
      'theme': ?theme,
      'startsAt': Timestamp.fromDate(startsAt),
      'maxAttendees': maxAttendees,
      'attendeeCount': 0,
      'cancelled': false,
      'createdAt': FieldValue.serverTimestamp(),
    };
    await _now((tx) {
      tx.set(ref, data);
      if (online) tx.set(_access(ref.id), {'link': callLink});
    });
    return ref.id;
  }

  /// Écritures d'un seul bloc, refusées tout de suite sans réseau. (Un lot
  /// Firestore attendrait la connexion sans fin, puis partirait plus tard :
  /// une inscription ou une annulation doit être sûre au moment du geste.)
  Future<void> _now(void Function(Transaction tx) write) =>
      _db.runTransaction((tx) async => write(tx),
          timeout: const Duration(seconds: 15));

  static String _dayKey(DateTime d) =>
      '${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// Lien d'appel : seulement pour l'organisateur et les inscrits (les
  /// règles refusent les autres).
  Future<String?> callLink(String eventId) async {
    final doc = await _access(eventId).get();
    final link = doc.data()?['link'];
    return link is String ? CallLink.clean(link) : null;
  }

  Future<bool> isAttending(String eventId) async {
    final me = _me;
    if (me == null) return false;
    final doc = await _events.doc(eventId).collection('attendees').doc(me).get();
    return doc.exists;
  }

  /// Participants, avec le visage qu'ils montrent dans l'annuaire.
  Future<List<MeetupAttendee>> attendees(String eventId) async {
    final snap = await _events.doc(eventId).collection('attendees').get();
    return Future.wait([
      for (final d in snap.docs) face(d.id, d.data()['name'] as String?),
    ]);
  }

  /// Visage public d'une personne ; l'initiale suffit si sa fiche n'est plus
  /// lisible.
  Future<MeetupAttendee> face(String uid, String? name) async {
    try {
      final p = (await _db.collection('public_profiles').doc(uid).get()).data();
      return MeetupAttendee(uid, name,
          avatar: p?['avatar'] as String?,
          showPhoto: p?['publicPhoto'] == true);
    } catch (_) {
      return MeetupAttendee(uid, name);
    }
  }

  /// Inscription : participation + compteur d'un seul bloc (exigé par
  /// les règles, qui vérifient aussi la capacité et l'âge).
  Future<void> join(String eventId, {String? publicName}) async {
    final me = _me;
    if (me == null) throw StateError('Utilisateur non connecté');
    await _now((tx) => tx
      ..set(_events.doc(eventId).collection('attendees').doc(me), {
        'uid': me,
        'name': publicName,
        'joinedAt': FieldValue.serverTimestamp(),
      })
      ..update(
          _events.doc(eventId), {'attendeeCount': FieldValue.increment(1)}));
  }

  Future<void> leave(String eventId) async {
    final me = _me;
    if (me == null) return;
    await _now((tx) => tx
      ..delete(_events.doc(eventId).collection('attendees').doc(me))
      ..update(
          _events.doc(eventId), {'attendeeCount': FieldValue.increment(-1)}));
  }

  Future<void> cancel(String eventId) =>
      _now((tx) => tx.update(_events.doc(eventId), {'cancelled': true}));
}
