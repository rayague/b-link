import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/user_profile.dart';
import '../utils/birth_circle.dart';
import '../widgets/meetups/circle_orbit.dart' show CirclePerson;
import 'directory_service.dart';
import 'meetup_service.dart';
import 'safety_service.dart';

/// Personnes de mon cercle à un endroit donné. [more] : il y en a encore
/// d'autres (l'annuaire se lit par pages de 50).
typedef CirclePeople = ({List<CirclePerson> people, bool more});

/// Qui fête son anniversaire autour du mien, d'après l'annuaire public.
class CircleService {
  final FirebaseFirestore? firestore;
  final FirebaseAuth? auth;
  final SafetyService? safety;
  CircleService({this.firestore, this.auth, this.safety});

  Future<CirclePeople> people(
    MeetupPlace place, {
    required DateTime birthDate,
    String? cityKey,
    String? countryCode,
  }) async {
    if ((place == MeetupPlace.city && cityKey == null) ||
        (place == MeetupPlace.country && countryCode == null)) {
      return (people: const <CirclePerson>[], more: false);
    }
    final directory = DirectoryService(firestore: firestore);
    // La semaine d'abord : dans un mois très rempli, la page du mois
    // pourrait ne pas contenir les plus proches.
    final pages = await Future.wait([
      for (final period in const [DirectoryPeriod.week, DirectoryPeriod.month])
        directory
            .query(birthDate, period,
                cityKey: place == MeetupPlace.city ? cityKey : null,
                countryCode: place == MeetupPlace.country ? countryCode : null)
            .get(),
    ]);
    final me = (auth ?? FirebaseAuth.instance).currentUser?.uid;
    final blocked = await (safety ?? SafetyService()).blockedUids();
    final mine = UserProfile.dayKeyOf(birthDate);
    final found = <String, CirclePerson>{};
    for (final d in pages.expand((p) => p.docs)) {
      final data = d.data();
      final close =
          BirthCircle.between(mine, data['birthDayKey'] as String? ?? '');
      if (d.id == me || blocked.contains(d.id) || close == null) continue;
      found[d.id] = CirclePerson(
        d.id,
        name: data['publicName'] == true ? data['name'] as String? ?? '' : '',
        showPhoto: data['publicPhoto'] == true,
        avatar: data['avatar'] as String?,
        closeness: close,
      );
    }
    return (
      people: found.values.toList()
        ..sort((a, b) => a.closeness.index.compareTo(b.closeness.index)),
      more: pages.any((p) => p.docs.length >= DirectoryService.pageSize),
    );
  }
}
