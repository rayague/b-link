import 'package:b_link/l10n/app_localizations.dart';
import 'package:b_link/models/user_profile.dart';
import 'package:b_link/theme/app_theme.dart';
import 'package:b_link/utils/regions.dart';
import 'package:b_link/widgets/globe/country_points.dart';
import 'package:b_link/widgets/globe/globe_math.dart';
import 'package:b_link/widgets/globe/live_globe.dart';
import 'package:b_link/widgets/globe/twins_globe.dart';
import 'package:country_picker/country_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

Twin twin(String uid, String name, String? country, {bool public = true}) => {
      'uid': uid,
      'name': name,
      'publicName': public,
      'birthDayKey': '03-21',
      'countryCode': ?country,
    };

final people = [
  twin('a', 'Kofi Mensah', 'GH'),
  twin('b', 'Ama Boateng', 'GH'),
  twin('c', 'Yuki Tanaka', 'JP'),
  twin('d', 'Secret Name', 'KE', public: false),
  twin('e', 'Sans Pays', null),
];

Future<void> show(WidgetTester tester,
    {List<Twin>? twins,
    ValueChanged<Twin>? onOpen,
    bool calm = false,
    ScrollController? scroll}) async {
  tester.view.physicalSize = const Size(780, 1688);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.light(),
    locale: const Locale('fr'),
    supportedLocales: const [Locale('en'), Locale('fr')],
    localizationsDelegates: const [
      AppLocalizationsDelegate(),
      CountryLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: calm),
        child: child!),
    home: Scaffold(
      body: ListView(controller: scroll, children: [
        TwinsGlobe(
          me: UserProfile(
              uid: 'me',
              name: 'Moi',
              birthDate: DateTime(1996, 3, 21),
              countryCode: 'BJ'),
          twins: twins ?? people,
          loading: false,
          onOpen: onOpen ?? (_) {},
          now: DateTime.utc(2026, 3, 21, 12),
        ),
        const SizedBox(height: 3000),
      ]),
    ),
  ));
  for (var i = 0; i < 80; i++) {
    await tester.pump(const Duration(milliseconds: 40));
  }
}

void main() {
  group('calculs', () {
    test('chaque pays proposé dans l\'app a une place sur le globe', () {
      final missing = [
        for (final c in CountryService().getAll())
          if (countryPoint(c.countryCode) == null) c.countryCode
      ];
      expect(missing, isEmpty);
      for (final r in kRegions) {
        expect(regionPoint(r), isNotNull, reason: r);
      }
    });

    test('les pays sont au bon endroit', () {
      for (final (code, lat, lon) in const [
        ('BJ', 9.5, 2.3), ('FR', 46.5, 2.5), ('JP', 36.5, 138.0), //
        ('US', 39.5, -99.0), ('BR', -10.7, -53.0), ('AU', -25.5, 134.0),
      ]) {
        final p = countryPoints[code]!;
        expect(p.$1, closeTo(lat, 6), reason: code);
        expect(p.$2, closeTo(lon, 6), reason: code);
      }
    });

    test('le soleil : midi à Greenwich, solstice, minuit', () {
      final noon = sunPoint(DateTime.utc(2026, 3, 21, 12));
      expect(noon.lon, closeTo(0, 0.1));
      expect(noon.lat, closeTo(0, 1.5));
      expect(sunPoint(DateTime.utc(2026, 6, 21, 12)).lat, closeTo(23.4, 0.3));
      expect(sunPoint(DateTime.utc(2026, 3, 21)).lon.abs(), closeTo(180, 0.1));
    });

    test('projection : au centre, à droite, au nord, derrière', () {
      const v = GlobeView(0, 0);
      expect(v.project((lat: 0, lon: 0)).$3, closeTo(1, 1e-9));
      expect(v.project((lat: 0, lon: 90)).$1, closeTo(1, 1e-9));
      expect(v.project((lat: 90, lon: 0)).$2, closeTo(1, 1e-9));
      expect(v.project((lat: 0, lon: 180)).$3, closeTo(-1, 1e-9));
      final p = const GlobeView(35, 50).project((lat: 35, lon: 50));
      expect(p.$3, closeTo(1, 1e-9));
    });

    test('le chemin relie les deux points et s\'élève au milieu', () {
      const a = (lat: 9.0, lon: 2.0), b = (lat: 36.0, lon: 138.0);
      final path = flightPath(a, b);
      expect(path.first.$1.lat, closeTo(a.lat, 1e-6));
      expect(path.last.$1.lon, closeTo(b.lon, 1e-6));
      expect(path[path.length ~/ 2].$2, greaterThan(1.1));
      expect(flightPath(a, a), isEmpty);
    });

    test('sans pays partagé, personne n\'est placé', () {
      final by = twinsByCountry(people);
      expect(by.keys, unorderedEquals(['GH', 'JP', 'KE']));
      expect(by['GH'], hasLength(2));
      expect(twinsByCountry([twin('x', 'X', '??')]), isEmpty);
    });
  });

  testWidgets('toucher un visage montre le pays, puis ouvre le profil',
      (tester) async {
    Twin? opened;
    await show(tester, onOpen: (t) => opened = t);
    expect(find.textContaining('1 personne garde son pays secret'),
        findsOneWidget);

    // Le Bénin est au centre : le Ghana est juste à côté.
    final box = tester.getRect(find.byType(LiveGlobe));
    await tester.tapAt(box.center + const Offset(-22, 0));
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 40));
    }
    expect(find.text('Ghana'), findsOneWidget);
    expect(find.text('2 personnes à fêter avec vous'), findsOneWidget);
    await tester.tap(find.text('Ama'));
    expect(opened?['uid'], 'b');

    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Ghana'), findsNothing);
  });

  testWidgets('un nom masqué n\'apparaît jamais', (tester) async {
    await show(tester);
    tester.widget<LiveGlobe>(find.byType(LiveGlobe)).onSelect('KE');
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Kenya'), findsOneWidget);
    expect(find.text('Anonyme'), findsOneWidget);
    expect(find.textContaining('Secret'), findsNothing);
  });

  testWidgets('glisser de côté tourne la Terre, de haut en bas fait défiler',
      (tester) async {
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    await show(tester, scroll: scroll);
    await tester.drag(find.byType(LiveGlobe), const Offset(-150, 0));
    await tester.pump();
    expect(scroll.offset, 0);
    await tester.drag(find.byType(LiveGlobe), const Offset(0, -150));
    await tester.pump();
    expect(scroll.offset, greaterThan(50));
  });

  testWidgets('hors de l\'écran ou sans animations, plus rien ne tourne',
      (tester) async {
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    await show(tester, scroll: scroll);
    expect(tester.binding.hasScheduledFrame, isTrue);
    scroll.jumpTo(1500);
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);

    await show(tester, calm: true);
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('personne pour l\'instant : le globe tourne avec soi dessus',
      (tester) async {
    await show(tester, twins: const []);
    expect(find.text('Faites tourner la Terre du doigt.'), findsOneWidget);
    expect(find.bySemanticsLabel('Vous'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
