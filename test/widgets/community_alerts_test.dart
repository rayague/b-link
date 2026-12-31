import 'dart:io';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:b_link/l10n/app_localizations.dart';
import 'package:b_link/models/user_profile.dart';
import 'package:b_link/providers/profile_provider.dart';
import 'package:b_link/services/community_alerts.dart';
import 'package:b_link/services/firebase_sync_service.dart';
import 'package:b_link/theme/app_theme.dart';
import 'package:b_link/widgets/community_alerts_section.dart';

class _Profile extends ProfileProvider {
  final UserProfile me;
  _Profile(this.me);
  @override
  UserProfile? get profile => me;
}

/// Lecture ou écriture refusée par le serveur.
class _Broken extends CommunityAlertsService {
  final bool read;
  _Broken({required this.read});
  @override
  Stream<CommunityAlerts>? watch() => read
      ? Stream.error(StateError('hors ligne'))
      : Stream.value(const CommunityAlerts());
  @override
  Future<void> setMeetups(bool on) async => throw StateError('refusé');
}

void main() {
  late FakeFirebaseFirestore db;
  final auth = MockFirebaseAuth(signedIn: true, mockUser: MockUser(uid: 'me'));
  final l10n = AppLocalizations(const Locale('fr'));
  CommunityAlertsService service() =>
      CommunityAlertsService(firestore: db, auth: auth);
  Future<Map<String, dynamic>> saved() async =>
      (await db.collection('users').doc('me').get()).data() ?? {};

  UserProfile profile({bool public = true, bool city = true}) => UserProfile(
        uid: 'me',
        name: 'Awa',
        birthDate: DateTime(1995, 1, 9),
        countryCode: 'BJ',
        birthCity: 'Cotonou',
        isPublic: public,
        publicBirthCity: city,
      );

  setUp(() => db = FakeFirebaseFirestore());

  Future<void> open(WidgetTester t,
      {CommunityAlertsService? using, UserProfile? me}) async {
    t.view.physicalSize = const Size(400, 1400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(ChangeNotifierProvider<ProfileProvider>(
      create: (_) => _Profile(me ?? profile()),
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
        home: Scaffold(
            body: SingleChildScrollView(
                child: CommunityAlertsSection(service: using ?? service()))),
      ),
    ));
    await t.pumpAndSettle();
  }

  SwitchListTile master(WidgetTester t) => t.widget(
      find.widgetWithText(SwitchListTile, l10n.translate('meetupsSetting')));
  Finder chip(MeetupAlert a) =>
      find.widgetWithText(FilterChip, l10n.translate('alert_${a.name}'));
  bool on(WidgetTester t, MeetupAlert a) =>
      t.widget<FilterChip>(chip(a)).selected;
  Future<void> tap(WidgetTester t, Finder f) async {
    await t.tap(f);
    await t.pumpAndSettle();
  }

  testWidgets('everything is on until something is changed', (t) async {
    await open(t);
    expect(master(t).value, isTrue);
    for (final a in MeetupAlert.values) {
      expect(on(t, a), isTrue, reason: a.name);
    }
  });

  testWidgets('each choice: saved on the account, shown again, reversible', (t) async {
    await open(t);
    for (final a in MeetupAlert.values) {
      await tap(t, chip(a));
      expect((await saved())['meetupAlertsOff'], [a.name]);
      expect(on(t, a), isFalse);
      // Écran rouvert : le choix est bien relu.
      await t.pumpWidget(const SizedBox());
      await open(t);
      expect(on(t, a), isFalse, reason: a.name);
      for (final o in MeetupAlert.values.where((o) => o != a)) {
        expect(on(t, o), isTrue, reason: '${a.name} ne touche pas ${o.name}');
      }
      await tap(t, chip(a));
      expect((await saved())['meetupAlertsOff'], isEmpty);
    }
  });

  testWidgets('main switch off then on: the precise choices are kept', (t) async {
    await open(t);
    await tap(t, chip(MeetupAlert.month));
    await tap(t, find.text(l10n.translate('meetupsSetting')));
    expect((await saved())['notifyMeetups'], isFalse);
    expect(find.byType(FilterChip), findsNothing);
    await tap(t, find.text(l10n.translate('meetupsSetting')));
    expect((await saved())['notifyMeetups'], isTrue);
    expect(on(t, MeetupAlert.month), isFalse);
    expect(on(t, MeetupAlert.day), isTrue);
  });

  for (final group in [MeetupAlert.who, MeetupAlert.where]) {
    testWidgets('switching off the last of ${group.map((a) => a.name)} turns everything off',
        (t) async {
      await open(t);
      for (final a in group) {
        await tap(t, chip(a));
      }
      expect(master(t).value, isFalse);
      expect((await saved())['notifyMeetups'], isFalse);
      await tap(t, find.text(l10n.translate('meetupsSetting')));
      for (final a in group) {
        expect(on(t, a), isTrue, reason: a.name);
      }
    });
  }

  testWidgets('the sentence says exactly what will arrive', (t) async {
    await open(t);
    await tap(t, chip(MeetupAlert.day));
    await tap(t, chip(MeetupAlert.week));
    await tap(t, chip(MeetupAlert.city));
    expect(
        find.text(l10n
            .translate('alertsSummary')
            .replaceAll('{who}', l10n.translate('alertWord_month'))
            .replaceAll('{where}', l10n.translate('alertWord_online'))),
        findsOneWidget);
  });

  testWidgets('a change made on another phone shows up by itself', (t) async {
    await open(t);
    await CommunityAlertsService(firestore: db, auth: auth)
        .setAlert(MeetupAlert.online, false, const CommunityAlerts());
    await t.pumpAndSettle();
    expect(on(t, MeetupAlert.online), isFalse);
  });

  testWidgets('new twins: independent from meetups', (t) async {
    await open(t);
    await tap(t, find.text(l10n.translate('newTwinsSetting')));
    expect((await saved())['notifyNewTwins'], isFalse);
    expect(master(t).value, isTrue);
  });

  testWidgets('saving the profile never erases the choices', (t) async {
    await open(t);
    await tap(t, chip(MeetupAlert.week));
    await FirebaseSyncService(firestore: db, auth: auth)
        .saveUserProfile(profile());
    await t.pumpAndSettle();
    expect((await saved())['meetupAlertsOff'], ['week']);
    expect(on(t, MeetupAlert.week), isFalse);
  });

  testWidgets('unknown state: nothing is claimed, nothing can be changed', (t) async {
    await open(t, using: _Broken(read: true));
    expect(master(t).onChanged, isNull);
    expect(find.text(l10n.translate('alertsUnavailable')), findsOneWidget);
  });

  testWidgets('signed out: says so instead of pretending to save', (t) async {
    await open(t,
        using: CommunityAlertsService(
            firestore: db, auth: MockFirebaseAuth(signedIn: false)));
    expect(master(t).onChanged, isNull);
    expect(find.text(l10n.translate('alertsSignedOut')), findsOneWidget);
  });

  testWidgets('refused by the server: goes back and says it', (t) async {
    await open(t, using: _Broken(read: false));
    await tap(t, find.text(l10n.translate('meetupsSetting')));
    expect(master(t).value, isTrue);
    expect(find.text(l10n.translate('actionFailed')), findsOneWidget);
  });

  testWidgets('warns when the profile prevents these notifications', (t) async {
    await open(t, me: profile(public: false));
    expect(find.text(l10n.translate('alertsNeedPublic')), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await open(t, me: profile(city: false));
    expect(find.text(l10n.translate('alertsNeedCity')), findsOneWidget);
    // Sans les rencontres de sa ville, la ville masquée ne gêne plus.
    await tap(t, chip(MeetupAlert.city));
    expect(find.text(l10n.translate('alertsNeedCity')), findsNothing);
  });

  test('the server reads the same names', () {
    final js = File('functions/meetups.js').readAsStringSync();
    expect(js, contains('recipient.${CommunityAlertsService.offField}'));
    expect(js, contains('recipient.${CommunityAlertsService.meetupsField} === false'));
    for (final a in MeetupAlert.values) {
      expect(js, contains("'${a.name}'"));
    }
    expect(File('functions/twins.js').readAsStringSync(),
        contains('recipient.${CommunityAlertsService.twinsField} === false'));
  });
}
