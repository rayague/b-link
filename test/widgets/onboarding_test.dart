import 'package:b_link/l10n/app_localizations.dart';
import 'package:b_link/screens/onboarding_screen.dart';
import 'package:b_link/theme/app_theme.dart';
import 'package:b_link/widgets/onboarding/cloud.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Les scènes tournent en boucle : pas de pumpAndSettle.
  Future<void> frames(WidgetTester tester) async {
    for (var i = 0; i < 16; i++) {
      await tester.pump(const Duration(milliseconds: 80));
    }
  }

  testWidgets('the five pages lead to sign-in', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      locale: const Locale('fr'),
      supportedLocales: const [Locale('en'), Locale('fr')],
      localizationsDelegates: const [
        AppLocalizationsDelegate(),
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: const OnboardingScreen(),
      routes: {'/auth': (_) => const Scaffold(body: Text('auth'))},
    ));
    await frames(tester);
    for (final title in [
      "N'oubliez plus aucun anniversaire",
      "Rencontrez vos jumeaux d'anniversaire",
      'Des mots qui touchent',
      'Partout dans votre téléphone',
    ]) {
      expect(find.text(title), findsOneWidget);
      await tester.tap(find.text('Suivant'));
      await frames(tester);
    }
    expect(find.text('Votre jour, votre ciel'), findsOneWidget);
    await tester.tap(find.text('Commencer'));
    await frames(tester);
    expect(find.text('auth'), findsOneWidget);
  });

  testWidgets('animations stop when the device asks for less motion',
      (tester) async {
    await tester.pumpWidget(MediaQuery(
      data: const MediaQueryData(disableAnimations: true),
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
        home: const OnboardingScreen(),
      ),
    ));
    await tester.pumpAndSettle(); // ne bloque pas : rien ne tourne
    expect(find.text("N'oubliez plus aucun anniversaire"), findsOneWidget);
  });

  testWidgets('no page about the phone where it is not available',
      (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    await tester.pumpWidget(_app());
    await frames(tester);
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.text('Suivant'));
      await frames(tester);
    }
    expect(find.text('Votre jour, votre ciel'), findsOneWidget);
    expect(find.text('Commencer'), findsOneWidget);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('small screen and large text never overflow', (tester) async {
    tester.view.physicalSize = const Size(320, 520);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MediaQuery(
        data: const MediaQueryData(
            size: Size(320, 520), textScaler: TextScaler.linear(1.8)),
        child: _app(keepMedia: true)));
    await frames(tester);
    for (var i = 0; i < 4; i++) {
      expect(tester.takeException(), isNull);
      await tester.tap(find.byType(FilledButton));
      await frames(tester);
    }
    expect(tester.takeException(), isNull);
  });

  test('the light cloud keeps finite positions while it changes shape', () {
    final cloud = LightCloud(CloudShape.values);
    for (var p = 0.0; p <= 4; p += 0.23) {
      cloud.update(p, p * 7);
      expect(cloud.x.every((v) => v.isFinite && v.abs() < 6), isTrue);
      expect(cloud.y.every((v) => v.isFinite && v.abs() < 6), isTrue);
    }
    // Rien ne passe devant les textes du cœur final.
    cloud.update(4, 3);
    expect(cloud.front.any((f) => f), isFalse);
  });
}

Widget _app({bool keepMedia = false}) => MaterialApp(
      // ignore: deprecated_member_use
      useInheritedMediaQuery: keepMedia,
      theme: AppTheme.light(),
      locale: const Locale('fr'),
      supportedLocales: const [Locale('en'), Locale('fr')],
      localizationsDelegates: const [
        AppLocalizationsDelegate(),
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: const OnboardingScreen(),
      routes: {'/auth': (_) => const Scaffold(body: Text('auth'))},
    );
