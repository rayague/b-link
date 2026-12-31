import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:b_link/l10n/app_localizations.dart';
import 'package:b_link/models/user_profile.dart';
import 'package:b_link/providers/profile_provider.dart';
import 'package:b_link/screens/meetup_detail_screen.dart';
import 'package:b_link/screens/meetup_form_screen.dart';
import 'package:b_link/screens/meetups_screen.dart';
import 'package:b_link/services/circle_service.dart';
import 'package:b_link/services/meetup_service.dart';
import 'package:b_link/services/safety_service.dart';
import 'package:b_link/theme/app_theme.dart';
import 'package:b_link/widgets/meetups/birthday_meetup_card.dart';
import 'package:b_link/widgets/meetups/meetup_card.dart';

class _Profile extends ProfileProvider {
  final UserProfile me;
  _Profile(this.me);
  @override
  UserProfile? get profile => me;
}

void main() {
  late FakeFirebaseFirestore db;
  final auth = MockFirebaseAuth(signedIn: true, mockUser: MockUser(uid: 'me'));
  MeetupService service([String uid = 'me']) => MeetupService(
      firestore: db,
      auth: uid == 'me'
          ? auth
          : MockFirebaseAuth(signedIn: true, mockUser: MockUser(uid: uid)));
  SafetyService safety() => SafetyService(firestore: db, auth: auth);
  CircleService circle() =>
      CircleService(firestore: db, auth: auth, safety: safety());
  final l10n = AppLocalizations(const Locale('fr'));

  final now = DateTime.now();
  // Anniversaire dans neuf jours.
  final soon = DateTime(now.year, now.month, now.day + 9);
  UserProfile me({int age = 30, bool city = true, DateTime? birthday}) {
    final d = birthday ?? soon;
    return UserProfile(
      uid: 'me',
      name: 'Awa Diop',
      birthDate: DateTime(d.year - age, d.month, d.day),
      countryCode: city ? 'BJ' : null,
      birthCity: city ? 'Cotonou' : null,
      isPublic: true,
      publicName: true,
    );
  }

  setUp(() {
    db = FakeFirebaseFirestore();
    SharedPreferences.setMockInitialValues({});
  });

  Future<String> meetup(String uid, String title,
          {String? link, bool adults = false, DateTime? birthday}) =>
      service(uid).create(
        title: title,
        description: 'Venez !',
        placeHint: link == null ? 'Café du Port' : 'Google Meet',
        birthDate: birthday ?? soon,
        cityKey: link == null ? 'BJ:cotonou' : null,
        cityName: link == null ? 'Cotonou' : null,
        countryCode: link == null ? 'BJ' : null,
        callLink: link,
        adultsOnly: adults,
        startsAt: now.add(const Duration(days: 4)),
        maxAttendees: 5,
        creatorName: 'Koffi',
      );
  Future<void> neighbour(String uid, DateTime d, {String city = 'BJ:cotonou'}) =>
      db.collection('public_profiles').doc(uid).set({
        'uid': uid, 'name': 'Voisin $uid', 'publicName': true,
        'birthDayKey': UserProfile.dayKeyOf(d), 'cityKey': city,
        'countryCode': city.substring(0, 2), //
      });

  Future<void> open(WidgetTester t, Widget screen, UserProfile profile,
      {double text = 1, Size size = const Size(390, 844)}) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(ChangeNotifierProvider<ProfileProvider>(
      create: (_) => _Profile(profile),
      child: MaterialApp(
        theme: AppTheme.light(),
        locale: const Locale('fr'),
        supportedLocales: const [Locale('en'), Locale('fr')],
        localizationsDelegates: const [
          AppLocalizationsDelegate(),
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        // Sans animation : les écrans bougent en continu.
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
                disableAnimations: true, textScaler: TextScaler.linear(text)),
            child: child!),
        home: screen,
      ),
    ));
    await t.pumpAndSettle();
  }

  MeetupsScreen list() =>
      MeetupsScreen(service: service(), circle: circle(), safety: safety());

  testWidgets('opens on the closest place where something happens', (t) async {
    await meetup('koffi', 'Visio monde', link: 'https://meet.google.com/abc-defg-hij');
    await open(t, list(), me());
    expect(find.text('Visio monde'), findsOneWidget);
    expect(find.text('${l10n.translate('meetupOnline')} · 1'), findsOneWidget);

    await meetup('koffi', 'Gâteau en ville');
    await t.pumpWidget(const SizedBox());
    await open(t, list(), me());
    expect(find.text('Gâteau en ville'), findsOneWidget);
    expect(find.text('Visio monde'), findsNothing);
  });

  testWidgets('counts the people around my birthday, without me', (t) async {
    await neighbour('me', soon);
    await neighbour('a', soon);
    await neighbour('b', soon.add(const Duration(days: 2)));
    await neighbour('far', soon.add(const Duration(days: 120)));
    await neighbour('paris', soon, city: 'FR:paris');
    await open(t, list(), me());
    expect(find.text('2'), findsOneWidget);
    expect(find.text('${l10n.plural('circleCount', 2)} à Cotonou'), findsOneWidget);
  });

  testWidgets('hides blocked organisers, and adult meetups before 18', (t) async {
    await meetup('koffi', 'Pour tous');
    await meetup('koffi', 'Entre adultes', adults: true);
    await meetup('relou', 'Bloquée');
    await safety().block('relou');
    await open(t, list(), me(age: 16));
    expect(find.text('Pour tous', skipOffstage: false), findsOneWidget);
    expect(find.text('Entre adultes', skipOffstage: false), findsNothing);
    expect(find.text('Bloquée', skipOffstage: false), findsNothing);
  });

  testWidgets('joining always goes through the safety reminder', (t) async {
    final id = await meetup('koffi', 'Gâteau');
    await open(t, MeetupDetailScreen(meetupId: id, service: service()), me());
    await t.tap(find.text(l10n.translate('joinMeetup')));
    await t.pumpAndSettle();
    expect(find.text(l10n.translate('joinSheetTitle')), findsOneWidget);
    await t.tap(find.text(l10n.translate('notNow')));
    await t.pumpAndSettle();
    expect((await service().get(id))!.attendeeCount, 0);

    await t.tap(find.text(l10n.translate('joinMeetup')));
    await t.pumpAndSettle();
    await t.tap(find.text(l10n.translate('joinConfirm')));
    await t.pumpAndSettle();
    expect((await service().get(id))!.attendeeCount, 1);
    expect(find.text(l10n.translate('youAreComing')), findsOneWidget);
  });

  testWidgets('online: the call opens only once signed up', (t) async {
    final id = await meetup('koffi', 'Visio', link: 'https://meet.google.com/abc-defg-hij');
    await open(t, MeetupDetailScreen(meetupId: id, service: service()), me());
    expect(find.text(l10n.translate('openCall')), findsNothing);
    expect(find.text(l10n.translate('callLinkAfterJoin')), findsOneWidget);
    await service().join(id);
    await t.pumpWidget(const SizedBox());
    await open(t, MeetupDetailScreen(meetupId: id, service: service()), me());
    expect(find.text(l10n.translate('openCall')), findsOneWidget);
  });

  testWidgets('under 18, an adult meetup cannot be joined', (t) async {
    final id = await meetup('koffi', 'Entre adultes', adults: true);
    await open(t, MeetupDetailScreen(meetupId: id, service: service()), me(age: 17));
    expect(find.text(l10n.translate('joinMeetup')), findsNothing);
    await t.tap(find.widgetWithText(FilledButton, l10n.translate('adultsOnly')));
    await t.pumpAndSettle();
    expect(find.text(l10n.translate('joinSheetTitle')), findsNothing);
  });

  testWidgets('form: prefilled, refuses an unknown link, then creates', (t) async {
    await open(t, MeetupFormScreen(online: true, service: service()), me());
    expect(find.text(l10n.translate('idea_hello')), findsWidgets);
    final submit = find.text(l10n.translate('publishMeetup'));
    await t.enterText(find.byKey(const ValueKey('link')), 'https://evil.com/abcd');
    await t.tap(submit);
    await t.pumpAndSettle();
    expect(find.text(l10n.translate('meetupLinkInvalid')), findsOneWidget);
    expect((await db.collection('events').get()).docs, isEmpty);

    await t.enterText(find.byKey(const ValueKey('link')), 'meet.google.com/abc-defg-hij');
    await t.tap(submit);
    await t.pumpAndSettle();
    final event = (await db.collection('events').get()).docs.single.data();
    expect(event['placeHint'], 'Google Meet');
    expect((event['startsAt'] as Timestamp).toDate().isAfter(now), isTrue);
    expect(find.text(l10n.translate('youOrganize')), findsOneWidget);
  });

  testWidgets('form: under 18, neither drinks nor the audience choice', (t) async {
    await open(t, MeetupFormScreen(service: service()), me(age: 17),
        size: const Size(390, 3000));
    expect(find.bySemanticsLabel(l10n.translate('idea_drink')), findsNothing);
    expect(find.text(l10n.translate('meetupAudience')), findsNothing);
  });

  group('home card', () {
    Widget card() => Scaffold(
        body: BirthdayMeetupCard(
            service: service(), circle: circle(), safety: safety()));

    testWidgets('nobody around: nothing is shown', (t) async {
      await open(t, card(), me());
      expect(find.byType(FilledButton), findsNothing);
    });

    testWidgets('people around: real number, and it can be dismissed', (t) async {
      await neighbour('a', soon);
      await neighbour('b', soon.subtract(const Duration(days: 1)));
      await open(t, card(), me());
      expect(find.textContaining('2 personnes'), findsOneWidget);
      await t.tap(find.text(l10n.translate('offerHide')));
      await t.pumpAndSettle();
      expect(find.byType(FilledButton), findsNothing);
      await t.pumpWidget(const SizedBox());
      await open(t, card(), me());
      expect(find.byType(FilledButton), findsNothing);
    });

    testWidgets('an open meetup comes first; far birthdays see nothing', (t) async {
      await meetup('koffi', 'Gâteau en ville');
      await open(t, card(), me());
      expect(find.text(l10n.translate('offerSee')), findsOneWidget);
      await t.pumpWidget(const SizedBox());
      await open(t, card(), me(birthday: soon.add(const Duration(days: 60))));
      expect(find.byType(FilledButton), findsNothing);
    });
  });

  // Petit téléphone et très grande police : rien ne déborde.
  for (final name in ['list', 'form', 'detail', 'join', 'card']) {
    testWidgets('small phone, large text: $name', (t) async {
      final id = await meetup('koffi', 'Un très grand gâteau pour nous tous');
      await neighbour('a', soon);
      final screen = switch (name) {
        'list' => list(),
        'form' => MeetupFormScreen(service: service()),
        'card' => Scaffold(
            body: SingleChildScrollView(
                child: BirthdayMeetupCard(
                    service: service(), circle: circle(), safety: safety()))),
        _ => MeetupDetailScreen(meetupId: id, service: service()),
      };
      await open(t, screen, me(), text: 1.6, size: const Size(320, 568));
      if (name == 'join') {
        await t.tap(find.text(l10n.translate('joinMeetup')));
        await t.pumpAndSettle();
      } else if (name != 'card') {
        for (var i = 0; i < 6; i++) {
          await t.drag(find.byType(ListView).first, const Offset(0, -420));
          await t.pumpAndSettle();
        }
      }
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('a full meetup says so', (t) async {
    await open(
        t,
        Scaffold(
          body: MeetupCard(
              meetup: Meetup(
                  id: 'x', creatorUid: 'k', creatorName: null, title: 'Complet !',
                  description: '', placeHint: 'Parc', birthDayKey: '01-01',
                  startsAt: now, maxAttendees: 2, attendeeCount: 2)),
        ),
        me());
    expect(find.text(l10n.translate('meetupFull')), findsOneWidget);
  });
}
