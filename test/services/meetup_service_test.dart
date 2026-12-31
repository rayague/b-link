import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:b_link/services/meetup_service.dart';
import 'package:b_link/services/messaging_service.dart';
import 'package:b_link/utils/birth_circle.dart';
import 'package:b_link/utils/meetup_idea.dart';

void main() {
  late FakeFirebaseFirestore db;
  MeetupService serviceFor(String uid) => MeetupService(
        firestore: db,
        auth: MockFirebaseAuth(signedIn: true, mockUser: MockUser(uid: uid)),
      );
  final now = DateTime(2026, 10, 16, 12);

  setUp(() => db = FakeFirebaseFirestore());

  Future<String> create(String uid,
          {String city = 'FR:lyon',
          DateTime? birth,
          DateTime? at,
          String? link,
          int max = 3}) =>
      serviceFor(uid).create(
        title: 'Apéro des jumeaux',
        description: '',
        placeHint: link == null ? 'Café de la Gare' : 'Google Meet',
        birthDate: birth ?? DateTime(1996, 10, 14),
        cityKey: link == null ? city : null,
        countryCode: link == null ? city.substring(0, 2) : null,
        callLink: link,
        theme: 'cake',
        startsAt: at ?? now.add(const Duration(days: 3)),
        maxAttendees: max,
      );

  Future<List<String>> seen(MeetupPlace place, {String day = '10-14'}) async => [
        for (final m in await serviceFor('x').upcoming(place,
            birthDayKey: day,
            cityKey: 'FR:lyon',
            countryCode: 'FR',
            now: now))
          m.id,
      ];

  test('upcoming: my circle and city, future only, soonest first', () async {
    final later = await create('a', at: now.add(const Duration(days: 9)));
    final sooner = await create('b', at: now.add(const Duration(days: 2)));
    await create('c', at: now.subtract(const Duration(days: 1))); // passée
    final paris = await create('d', city: 'FR:paris');
    await create('e', birth: DateTime(1990, 3, 2)); // autre cercle
    final sameMonth = await create('f',
        birth: DateTime(1990, 10, 30), at: now.add(const Duration(days: 5)));
    final online = await create('g', link: 'https://meet.google.com/abc-defg-hij');

    expect(await seen(MeetupPlace.city), [sooner, sameMonth, later]);
    expect(await seen(MeetupPlace.country),
        unorderedEquals([sooner, paris, sameMonth, later]));
    expect(await seen(MeetupPlace.online), [online]);
    expect(await seen(MeetupPlace.city, day: '03-02'), hasLength(1));
  });

  test('without a known city or country, those places are simply empty', () async {
    await create('a');
    final s = serviceFor('x');
    expect(await s.upcoming(MeetupPlace.city, birthDayKey: '10-14', now: now), isEmpty);
    expect(await s.upcoming(MeetupPlace.country, birthDayKey: '10-14', now: now), isEmpty);
  });

  test('cancelled meetups are hidden', () async {
    final id = await create('a');
    await serviceFor('a').cancel(id);
    expect(await seen(MeetupPlace.city), isEmpty);
  });

  test('join and leave keep the counter consistent', () async {
    final id = await create('a', max: 2);
    await serviceFor('b').join(id, publicName: 'Bob');
    await serviceFor('c').join(id);

    var m = (await serviceFor('x').get(id))!;
    expect(m.attendeeCount, 2);
    expect(m.isFull, isTrue);
    expect(await serviceFor('b').isAttending(id), isTrue);
    final names = (await serviceFor('x').attendees(id)).map((a) => a.name);
    expect(names, containsAll(['Bob', null]));

    await serviceFor('b').leave(id);
    m = (await serviceFor('x').get(id))!;
    expect(m.attendeeCount, 1);
    expect(await serviceFor('b').isAttending(id), isFalse);
  });

  test('a meetup stores exactly the fields allowed by the rules', () async {
    final id = await create('a');
    final data = (await db.collection('events').doc(id).get()).data()!;
    expect(data.keys.toSet(), {
      'creatorUid', 'creatorName', 'title', 'description', 'placeHint',
      'birthDayKey', 'audience', 'online', 'cityKey', 'cityName',
      'countryCode', 'adultsOnly', 'theme', 'startsAt', 'maxAttendees',
      'attendeeCount', 'cancelled', 'createdAt',
    });
    expect(data['startsAt'], isA<Timestamp>());
    expect(data['audience'], contains('10-14'));
  });

  test('online: the call link is never on the public document', () async {
    const link = 'https://meet.google.com/abc-defg-hij';
    final id = await create('a', link: link);
    final data = (await db.collection('events').doc(id).get()).data()!;
    expect(data['online'], isTrue);
    expect(data.containsKey('cityKey'), isFalse);
    expect(data.values.join(' '), isNot(contains(link)));
    expect(await serviceFor('a').callLink(id), link);
  });

  test('call links: known services only', () {
    expect(CallLink.clean(' meet.google.com/abc-defg-hij '),
        'https://meet.google.com/abc-defg-hij');
    expect(CallLink.clean('https://us05web.zoom.us/j/123?pwd=aB.1'), isNotNull);
    expect(CallLink.serviceOf('https://us05web.zoom.us/j/123'), 'Zoom');
    for (final bad in [
      '', 'bonjour', 'http://meet.google.com/abc-defg', 'https://evil.com/abcd',
      'https://meet.google.com.evil.com/abcd', 'https://meet.google.com@evil.com/abcd',
      'https://meet.google.com/', 'https://call.whatsapp.com/video/abcd',
      'javascript://meet.google.com/abcd', //
    ]) {
      expect(CallLink.clean(bad), isNull, reason: bad);
    }
  });

  group('birthday circle', () {
    test('closeness is symmetric, across months and years', () {
      expect(BirthCircle.between('10-14', '10-14'), Closeness.day);
      expect(BirthCircle.between('12-31', '01-02'), Closeness.week);
      expect(BirthCircle.between('02-28', '03-01'), Closeness.week);
      expect(BirthCircle.between('10-01', '10-31'), Closeness.month);
      expect(BirthCircle.between('10-14', '11-14'), isNull);
      expect(BirthCircle.between('10-14', ''), isNull);
      for (var d = DateTime(2000); d.year == 2000; d = DateTime(2000, d.month, d.day + 1)) {
        final key = '${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
        final keys = BirthCircle.keys(d);
        expect(keys.length, inInclusiveRange(29, 34)); // <= 40 dans les règles
        for (final other in keys) {
          expect(BirthCircle.between(key, other), isNotNull);
          expect(BirthCircle.between(key, other), BirthCircle.between(other, key));
        }
      }
    });
  });

  group('ideas', () {
    test('no drinks before 18; online and in person kept apart', () {
      expect(MeetupIdea.suggestions(online: false, adult: false).map((i) => i.id),
          isNot(contains('drink')));
      expect(MeetupIdea.suggestions(online: false, adult: true).map((i) => i.id),
          contains('drink'));
      expect(MeetupIdea.suggestions(online: true, adult: true).every((i) => i.online), isTrue);
    });

    test('suggested date: always ahead, always a weekend', () {
      for (var m = 1; m <= 12; m++) {
        for (final now in [DateTime(2026, 10, 16, 12), DateTime(2026, 12, 31, 23), DateTime(2027, 2, 27, 18)]) {
          final d = MeetupIdea.suggestedDate(DateTime(1996, m, 20), 16, now);
          expect(d.isAfter(now), isTrue, reason: '$m $now');
          expect(d.weekday, greaterThanOrEqualTo(DateTime.friday));
          expect(d.hour, 16);
        }
      }
      // Anniversaire un mercredi : le samedi qui suit.
      expect(MeetupIdea.suggestedDate(DateTime(1996, 10, 21), 16, now), DateTime(2026, 10, 24, 16));
    });
  });

  test('a push opens the right meetup, never an arbitrary route', () {
    String? r(Object? id) => MessagingService.routeFor({'type': 'meetup', 'eventId': id});
    expect(r('AbC123'), '/meetup/AbC123');
    expect(r('../settings'), '/meetups');
    expect(r(null), '/meetups');
  });
}
